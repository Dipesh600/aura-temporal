/**
 * Authentication Handlers
 * 
 * Manages user authentication lifecycle and profile management.
 * Integrates with Firebase Auth and creates/maintains user documents.
 */

import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const db = admin.firestore();

// User profile interface
interface UserProfile {
  id: string;
  email: string | null;
  displayName: string | null;
  photoURL: string | null;
  createdAt: admin.firestore.Timestamp;
  updatedAt: admin.firestore.Timestamp;
  lastLoginAt: admin.firestore.Timestamp;
  settings: UserSettings;
  subscription: SubscriptionStatus;
}

interface UserSettings {
  timezone: string;
  defaultReminderPriority: "low" | "normal" | "urgent";
  defaultSnoozeDuration: number; // minutes
  notificationsEnabled: boolean;
  quietHoursEnabled: boolean;
  quietHoursStart: string; // HH:mm format
  quietHoursEnd: string;
  weekStartDay: number; // 0 = Sunday, 1 = Monday, etc.
}

interface SubscriptionStatus {
  tier: "free" | "pro" | "team";
  isActive: boolean;
  expiresAt: admin.firestore.Timestamp | null;
  revenueCatId: string | null;
}

/**
 * Triggered when a new Firebase Auth user is created.
 * Creates the user profile document in Firestore.
 */
export const onUserCreated = functions.auth.user().onCreate(async (user) => {
  const now = admin.firestore.Timestamp.now();

  const defaultSettings: UserSettings = {
    timezone: "UTC",
    defaultReminderPriority: "normal",
    defaultSnoozeDuration: 15,
    notificationsEnabled: true,
    quietHoursEnabled: false,
    quietHoursStart: "22:00",
    quietHoursEnd: "07:00",
    weekStartDay: 1 // Monday
  };

  const defaultSubscription: SubscriptionStatus = {
    tier: "free",
    isActive: true,
    expiresAt: null,
    revenueCatId: null
  };

  const userProfile: UserProfile = {
    id: user.uid,
    email: user.email || null,
    displayName: user.displayName || null,
    photoURL: user.photoURL || null,
    createdAt: now,
    updatedAt: now,
    lastLoginAt: now,
    settings: defaultSettings,
    subscription: defaultSubscription
  };

  try {
    await db.collection("users").doc(user.uid).set(userProfile);

    functions.logger.info("User profile created", {
      userId: user.uid,
      email: user.email
    });

  } catch (error) {
    functions.logger.error("Failed to create user profile", {
      error,
      userId: user.uid
    });
    throw error;
  }
});

/**
 * Triggered when a Firebase Auth user is deleted.
 * Cleans up all user data from Firestore.
 */
export const onUserDeleted = functions.auth.user().onDelete(async (user) => {
  const userId = user.uid;

  try {
    // Delete subcollections first
    const subcollections = [
      "devices",
      "reminders",
      "scheduledNotifications",
      "syncEvents",
      "categories"
    ];

    for (const subcollection of subcollections) {
      const snapshot = await db
        .collection("users")
        .doc(userId)
        .collection(subcollection)
        .get();

      const batch = db.batch();
      snapshot.docs.forEach((doc) => {
        batch.delete(doc.ref);
      });
      await batch.commit();
    }

    // Delete user document
    await db.collection("users").doc(userId).delete();

    functions.logger.info("User data deleted", { userId });

  } catch (error) {
    functions.logger.error("Failed to delete user data", { error, userId });
    throw error;
  }
});

/**
 * Get user profile.
 */
export const getUserProfile = functions.https.onCall(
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
          "User profile not found"
        );
      }

      const profile = userDoc.data() as UserProfile;

      return {
        success: true,
        profile: {
          ...profile,
          createdAt: profile.createdAt?.toDate(),
          updatedAt: profile.updatedAt?.toDate(),
          lastLoginAt: profile.lastLoginAt?.toDate(),
          subscription: {
            ...profile.subscription,
            expiresAt: profile.subscription.expiresAt?.toDate()
          }
        }
      };

    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      functions.logger.error("Failed to get user profile", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to get user profile"
      );
    }
  }
);

/**
 * Update user settings.
 */
export const updateUserSettings = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { settings } = data;

    if (!settings || typeof settings !== "object") {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Settings object required"
      );
    }

    // Validate settings fields
    const allowedFields = [
      "timezone",
      "defaultReminderPriority",
      "defaultSnoozeDuration",
      "notificationsEnabled",
      "quietHoursEnabled",
      "quietHoursStart",
      "quietHoursEnd",
      "weekStartDay"
    ];

    const updateData: { [key: string]: any } = {};
    for (const [key, value] of Object.entries(settings)) {
      if (allowedFields.includes(key)) {
        updateData[`settings.${key}`] = value;
      }
    }

    if (Object.keys(updateData).length === 0) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "No valid settings fields provided"
      );
    }

    try {
      updateData["updatedAt"] = admin.firestore.Timestamp.now();

      await db.collection("users").doc(userId).update(updateData);

      functions.logger.info("User settings updated", {
        userId,
        fields: Object.keys(updateData)
      });

      return { success: true, message: "Settings updated" };

    } catch (error) {
      functions.logger.error("Failed to update settings", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to update settings"
      );
    }
  }
);

/**
 * Update user profile fields (display name, photo).
 */
export const updateUserProfile = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { displayName, photoURL } = data;

    const updateData: { [key: string]: any } = {
      updatedAt: admin.firestore.Timestamp.now()
    };

    if (displayName !== undefined) {
      if (typeof displayName !== "string" || displayName.length > 100) {
        throw new functions.https.HttpsError(
          "invalid-argument",
          "Invalid display name"
        );
      }
      updateData.displayName = displayName;
    }

    if (photoURL !== undefined) {
      if (photoURL !== null && typeof photoURL !== "string") {
        throw new functions.https.HttpsError(
          "invalid-argument",
          "Invalid photo URL"
        );
      }
      updateData.photoURL = photoURL;
    }

    try {
      await db.collection("users").doc(userId).update(updateData);

      // Also update Firebase Auth profile
      await admin.auth().updateUser(userId, {
        displayName: displayName,
        photoURL: photoURL
      });

      functions.logger.info("User profile updated", { userId });

      return { success: true, message: "Profile updated" };

    } catch (error) {
      functions.logger.error("Failed to update profile", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to update profile"
      );
    }
  }
);

/**
 * Record login activity (called from client after successful auth).
 */
export const recordLogin = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;

    try {
      await db.collection("users").doc(userId).update({
        lastLoginAt: admin.firestore.Timestamp.now()
      });

      return { success: true };

    } catch (error) {
      // If user doc doesn't exist, create it (migration for existing auth users)
      const userDoc = await db.collection("users").doc(userId).get();
      
      if (!userDoc.exists) {
        const user = await admin.auth().getUser(userId);
        
        const now = admin.firestore.Timestamp.now();
        const defaultSettings: UserSettings = {
          timezone: "UTC",
          defaultReminderPriority: "normal",
          defaultSnoozeDuration: 15,
          notificationsEnabled: true,
          quietHoursEnabled: false,
          quietHoursStart: "22:00",
          quietHoursEnd: "07:00",
          weekStartDay: 1
        };

        const defaultSubscription: SubscriptionStatus = {
          tier: "free",
          isActive: true,
          expiresAt: null,
          revenueCatId: null
        };

        await db.collection("users").doc(userId).set({
          id: userId,
          email: user.email || null,
          displayName: user.displayName || null,
          photoURL: user.photoURL || null,
          createdAt: now,
          updatedAt: now,
          lastLoginAt: now,
          settings: defaultSettings,
          subscription: defaultSubscription
        });

        functions.logger.info("User profile created on login", { userId });
        return { success: true, created: true };
      }

      functions.logger.error("Failed to record login", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to record login"
      );
    }
  }
);

/**
 * Export user data (GDPR compliance).
 */
export const exportUserData = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;

    try {
      // Get user profile
      const userDoc = await db.collection("users").doc(userId).get();
      const profile = userDoc.data();

      // Get reminders
      const remindersSnapshot = await db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .get();
      const reminders = remindersSnapshot.docs.map((doc) => doc.data());

      // Get devices
      const devicesSnapshot = await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .get();
      const devices = devicesSnapshot.docs.map((doc) => ({
        ...doc.data(),
        fcmToken: "[REDACTED]" // Don't expose FCM tokens
      }));

      // Get categories
      const categoriesSnapshot = await db
        .collection("users")
        .doc(userId)
        .collection("categories")
        .get();
      const categories = categoriesSnapshot.docs.map((doc) => doc.data());

      const exportData = {
        exportedAt: new Date().toISOString(),
        profile,
        reminders,
        devices,
        categories,
        reminderCount: reminders.length,
        deviceCount: devices.length
      };

      functions.logger.info("User data exported", { userId });

      return {
        success: true,
        data: exportData
      };

    } catch (error) {
      functions.logger.error("Failed to export user data", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to export user data"
      );
    }
  }
);