/**
 * Webhook Handlers
 * 
 * Handles external webhooks from RevenueCat for subscription management.
 * Validates webhook signatures and updates user subscription status.
 */

import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import * as crypto from "crypto";

const db = admin.firestore();

// RevenueCat webhook event types
type RevenueCatEventType =
  | "INITIAL_PURCHASE"
  | "RENEWAL"
  | "CANCELLATION"
  | "UNCANCELLATION"
  | "NON_RENEWING_PURCHASE"
  | "SUBSCRIPTION_PAUSED"
  | "SUBSCRIPTION_EXTENDED"
  | "BILLING_ISSUE"
  | "PRODUCT_CHANGE"
  | "EXPIRATION"
  | "TRANSFER";

interface RevenueCatWebhookEvent {
  api_version: string;
  event: {
    type: RevenueCatEventType;
    id: string;
    app_id: string;
    app_user_id: string;
    original_app_user_id: string;
    product_id: string;
    entitlement_id: string | null;
    entitlement_ids: string[];
    period_type: "TRIAL" | "INTRO" | "NORMAL";
    purchased_at_ms: number;
    expiration_at_ms: number | null;
    store: "APP_STORE" | "PLAY_STORE" | "STRIPE" | "MAC_APP_STORE";
    environment: "SANDBOX" | "PRODUCTION";
    is_family_share: boolean;
    presented_offering_id: string | null;
    transaction_id: string;
    original_transaction_id: string;
    price: number;
    currency: string;
    price_in_purchased_currency: number;
    takehome_percentage: number;
    subscriber_attributes: { [key: string]: { value: string; updated_at_ms: number } };
    commission_percentage: number;
  };
}

// Map RevenueCat product IDs to subscription tiers
const PRODUCT_TO_TIER: { [key: string]: "free" | "pro" | "team" } = {
  "com.aura.pro.monthly": "pro",
  "com.aura.pro.yearly": "pro",
  "com.aura.team.monthly": "team",
  "com.aura.team.yearly": "team"
};

/**
 * Get RevenueCat webhook secret from environment config.
 */
function getWebhookSecret(): string {
  const secret = functions.config().revenuecat?.webhook_secret;
  if (!secret) {
    functions.logger.warn("RevenueCat webhook secret not configured");
    return "";
  }
  return secret;
}

/**
 * Verify RevenueCat webhook signature.
 */
function verifyWebhookSignature(
  payload: string,
  signature: string,
  secret: string
): boolean {
  if (!secret) return false;
  
  const expectedSignature = crypto
    .createHmac("sha256", secret)
    .update(payload)
    .digest("hex");

  return crypto.timingSafeEqual(
    Buffer.from(signature),
    Buffer.from(expectedSignature)
  );
}

/**
 * RevenueCat webhook handler.
 * Receives subscription events and updates user subscription status.
 */
export const revenueCatWebhook = functions.https.onRequest(
  async (req, res) => {
    // Only accept POST requests
    if (req.method !== "POST") {
      res.status(405).send("Method not allowed");
      return;
    }

    const signature = req.headers["x-revenuecat-signature"] as string;
    const secret = getWebhookSecret();

    // Verify signature in production
    if (process.env.NODE_ENV === "production" && secret) {
      const rawBody = JSON.stringify(req.body);
      if (!signature || !verifyWebhookSignature(rawBody, signature, secret)) {
        functions.logger.warn("Invalid webhook signature");
        res.status(401).send("Invalid signature");
        return;
      }
    }

    try {
      const event = req.body as RevenueCatWebhookEvent;
      const eventData = event.event;

      functions.logger.info("RevenueCat webhook received", {
        type: eventData.type,
        appUserId: eventData.app_user_id,
        productId: eventData.product_id,
        environment: eventData.environment
      });

      // Get Firebase user ID from RevenueCat app_user_id
      // RevenueCat uses Firebase UID as app_user_id when configured
      const userId = eventData.app_user_id;

      if (!userId || userId.startsWith("$RCAnonymous")) {
        // Anonymous user, skip processing
        functions.logger.info("Skipping anonymous user", { userId });
        res.status(200).json({ success: true, skipped: true });
        return;
      }

      // Check if user exists
      const userDoc = await db.collection("users").doc(userId).get();
      if (!userDoc.exists) {
        functions.logger.warn("User not found for webhook", { userId });
        res.status(200).json({ success: true, userNotFound: true });
        return;
      }

      // Process event based on type
      switch (eventData.type) {
        case "INITIAL_PURCHASE":
        case "RENEWAL":
        case "UNCANCELLATION":
        case "SUBSCRIPTION_EXTENDED":
          await handleSubscriptionActive(userId, eventData);
          break;

        case "CANCELLATION":
        case "EXPIRATION":
          await handleSubscriptionExpired(userId, eventData);
          break;

        case "BILLING_ISSUE":
          await handleBillingIssue(userId, eventData);
          break;

        case "PRODUCT_CHANGE":
          await handleProductChange(userId, eventData);
          break;

        case "TRANSFER":
          await handleTransfer(userId, eventData);
          break;

        case "SUBSCRIPTION_PAUSED":
          await handleSubscriptionPaused(userId, eventData);
          break;

        default:
          functions.logger.info("Unhandled event type", {
            type: eventData.type
          });
      }

      // Log webhook event for auditing
      await db.collection("webhookEvents").add({
        source: "revenuecat",
        eventId: eventData.id,
        eventType: eventData.type,
        userId,
        productId: eventData.product_id,
        store: eventData.store,
        environment: eventData.environment,
        receivedAt: admin.firestore.Timestamp.now(),
        rawEvent: eventData
      });

      res.status(200).json({ success: true });

    } catch (error) {
      functions.logger.error("Webhook processing failed", { error });
      res.status(500).json({ success: false, error: "Processing failed" });
    }
  }
);

/**
 * Handle active subscription events.
 */
async function handleSubscriptionActive(
  userId: string,
  event: RevenueCatWebhookEvent["event"]
): Promise<void> {
  const tier = PRODUCT_TO_TIER[event.product_id] || "pro";
  const expiresAt = event.expiration_at_ms
    ? admin.firestore.Timestamp.fromMillis(event.expiration_at_ms)
    : null;

  await db.collection("users").doc(userId).update({
    "subscription.tier": tier,
    "subscription.isActive": true,
    "subscription.expiresAt": expiresAt,
    "subscription.revenueCatId": event.original_transaction_id,
    "subscription.store": event.store,
    "subscription.productId": event.product_id,
    "subscription.lastEventType": event.type,
    "subscription.lastUpdatedAt": admin.firestore.Timestamp.now(),
    updatedAt: admin.firestore.Timestamp.now()
  });

  functions.logger.info("Subscription activated", {
    userId,
    tier,
    productId: event.product_id,
    expiresAt: expiresAt?.toDate()
  });

  // Send push notification to user
  await notifyUser(userId, {
    title: "Subscription Activated",
    body: `Your ${tier === "pro" ? "Pro" : "Team"} subscription is now active!`,
    data: { type: "subscription_update", tier }
  });
}

/**
 * Handle expired subscription events.
 */
async function handleSubscriptionExpired(
  userId: string,
  event: RevenueCatWebhookEvent["event"]
): Promise<void> {
  await db.collection("users").doc(userId).update({
    "subscription.tier": "free",
    "subscription.isActive": false,
    "subscription.lastEventType": event.type,
    "subscription.lastUpdatedAt": admin.firestore.Timestamp.now(),
    updatedAt: admin.firestore.Timestamp.now()
  });

  functions.logger.info("Subscription expired", {
    userId,
    productId: event.product_id,
    eventType: event.type
  });

  // Send notification about expiration
  await notifyUser(userId, {
    title: "Subscription Expired",
    body: "Your subscription has expired. Renew to keep Pro features.",
    data: { type: "subscription_update", tier: "free" }
  });
}

/**
 * Handle billing issues.
 */
async function handleBillingIssue(
  userId: string,
  event: RevenueCatWebhookEvent["event"]
): Promise<void> {
  await db.collection("users").doc(userId).update({
    "subscription.hasBillingIssue": true,
    "subscription.lastEventType": event.type,
    "subscription.lastUpdatedAt": admin.firestore.Timestamp.now(),
    updatedAt: admin.firestore.Timestamp.now()
  });

  functions.logger.warn("Billing issue detected", {
    userId,
    productId: event.product_id
  });

  // Notify user about billing issue
  await notifyUser(userId, {
    title: "Billing Issue",
    body: "There's an issue with your subscription payment. Please update your payment method.",
    data: { type: "billing_issue" }
  });
}

/**
 * Handle product changes (upgrades/downgrades).
 */
async function handleProductChange(
  userId: string,
  event: RevenueCatWebhookEvent["event"]
): Promise<void> {
  const newTier = PRODUCT_TO_TIER[event.product_id] || "pro";
  const expiresAt = event.expiration_at_ms
    ? admin.firestore.Timestamp.fromMillis(event.expiration_at_ms)
    : null;

  await db.collection("users").doc(userId).update({
    "subscription.tier": newTier,
    "subscription.isActive": true,
    "subscription.expiresAt": expiresAt,
    "subscription.productId": event.product_id,
    "subscription.lastEventType": event.type,
    "subscription.lastUpdatedAt": admin.firestore.Timestamp.now(),
    updatedAt: admin.firestore.Timestamp.now()
  });

  functions.logger.info("Product changed", {
    userId,
    newTier,
    productId: event.product_id
  });

  await notifyUser(userId, {
    title: "Subscription Updated",
    body: `Your subscription has been changed to ${newTier === "pro" ? "Pro" : "Team"}.`,
    data: { type: "subscription_update", tier: newTier }
  });
}

/**
 * Handle subscription transfers between users.
 */
async function handleTransfer(
  userId: string,
  event: RevenueCatWebhookEvent["event"]
): Promise<void> {
  // The original user loses access
  if (event.original_app_user_id !== event.app_user_id) {
    await db.collection("users").doc(event.original_app_user_id).update({
      "subscription.tier": "free",
      "subscription.isActive": false,
      "subscription.lastEventType": "TRANSFER_OUT",
      "subscription.lastUpdatedAt": admin.firestore.Timestamp.now(),
      updatedAt: admin.firestore.Timestamp.now()
    });
  }

  // New user gets access
  const tier = PRODUCT_TO_TIER[event.product_id] || "pro";
  await db.collection("users").doc(userId).update({
    "subscription.tier": tier,
    "subscription.isActive": true,
    "subscription.revenueCatId": event.original_transaction_id,
    "subscription.lastEventType": event.type,
    "subscription.lastUpdatedAt": admin.firestore.Timestamp.now(),
    updatedAt: admin.firestore.Timestamp.now()
  });

  functions.logger.info("Subscription transferred", {
    from: event.original_app_user_id,
    to: userId,
    productId: event.product_id
  });
}

/**
 * Handle paused subscriptions (Play Store feature).
 */
async function handleSubscriptionPaused(
  userId: string,
  event: RevenueCatWebhookEvent["event"]
): Promise<void> {
  await db.collection("users").doc(userId).update({
    "subscription.isPaused": true,
    "subscription.lastEventType": event.type,
    "subscription.lastUpdatedAt": admin.firestore.Timestamp.now(),
    updatedAt: admin.firestore.Timestamp.now()
  });

  functions.logger.info("Subscription paused", {
    userId,
    productId: event.product_id
  });

  await notifyUser(userId, {
    title: "Subscription Paused",
    body: "Your subscription is paused. Features will remain active until expiration.",
    data: { type: "subscription_update" }
  });
}

/**
 * Send a push notification to all user devices.
 */
async function notifyUser(
  userId: string,
  notification: { title: string; body: string; data: { [key: string]: string } }
): Promise<void> {
  try {
    const devicesSnapshot = await db
      .collection("users")
      .doc(userId)
      .collection("devices")
      .where("isActive", "==", true)
      .get();

    const tokens = devicesSnapshot.docs
      .map((doc) => doc.data().fcmToken)
      .filter((token) => token);

    if (tokens.length === 0) return;

    await admin.messaging().sendEachForMulticast({
      tokens,
      notification: {
        title: notification.title,
        body: notification.body
      },
      data: notification.data,
      android: {
        priority: "high"
      },
      apns: {
        headers: {
          "apns-priority": "10"
        }
      }
    });

  } catch (error) {
    functions.logger.error("Failed to send notification", { error, userId });
  }
}

/**
 * Verify subscription status (called from client to validate).
 */
export const verifySubscription = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;

    try {
      const userDoc = await db.collection("users").doc(userId).get();

      if (!userDoc.exists) {
        throw new functions.https.HttpsError(
          "not-found",
          "User not found"
        );
      }

      const subscription = userDoc.data()?.subscription || {
        tier: "free",
        isActive: false
      };

      // Check if subscription has expired
      if (subscription.expiresAt) {
        const expiresAt = subscription.expiresAt.toDate();
        if (expiresAt < new Date()) {
          // Subscription expired, downgrade to free
          await db.collection("users").doc(userId).update({
            "subscription.tier": "free",
            "subscription.isActive": false,
            updatedAt: admin.firestore.Timestamp.now()
          });

          return {
            success: true,
            subscription: {
              tier: "free",
              isActive: false,
              expired: true
            }
          };
        }
      }

      return {
        success: true,
        subscription: {
          tier: subscription.tier,
          isActive: subscription.isActive,
          expiresAt: subscription.expiresAt?.toDate(),
          hasBillingIssue: subscription.hasBillingIssue || false
        }
      };

    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      functions.logger.error("Failed to verify subscription", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to verify subscription"
      );
    }
  }
);

/**
 * Get subscription features for current tier.
 */
export const getSubscriptionFeatures = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;

    try {
      const userDoc = await db.collection("users").doc(userId).get();
      const tier = userDoc.data()?.subscription?.tier || "free";

      const features = {
        free: {
          maxReminders: 50,
          maxCategories: 5,
          syncDevices: 2,
          features: ["Basic reminders", "Standard notifications", "2 device sync"]
        },
        pro: {
          maxReminders: 1000,
          maxCategories: 50,
          syncDevices: 10,
          features: [
            "Unlimited reminders",
            "Location-based reminders",
            "Recurring reminders (RRULE)",
            "Custom snooze durations",
            "Priority support",
            "10 device sync"
          ]
        },
        team: {
          maxReminders: 10000,
          maxCategories: 500,
          syncDevices: 50,
          features: [
            "Everything in Pro",
            "Team collaboration",
            "Shared reminders",
            "Admin controls",
            "API access",
            "50 device sync"
          ]
        }
      };

      return {
        success: true,
        currentTier: tier,
        features: features[tier as keyof typeof features]
      };

    } catch (error) {
      functions.logger.error("Failed to get features", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to get subscription features"
      );
    }
  }
);