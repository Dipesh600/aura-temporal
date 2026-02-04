/**
 * Notification Handlers
 * 
 * Manages scheduled notifications and push delivery.
 */

import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const db = admin.firestore();
const messaging = admin.messaging();

/**
 * Schedule a notification for a reminder.
 * Stores notification intent in Firestore for reliability.
 */
export const scheduleNotification = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { 
      notificationId, 
      reminderId, 
      title, 
      body, 
      scheduledAt, 
      priority,
      deviceId 
    } = data;

    if (!notificationId || !reminderId || !title || !scheduledAt) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Missing required fields"
      );
    }

    try {
      // Store scheduled notification
      await db
        .collection("users")
        .doc(userId)
        .collection("scheduledNotifications")
        .doc(notificationId)
        .set({
          id: notificationId,
          reminderId,
          title,
          body: body || "",
          scheduledAt: admin.firestore.Timestamp.fromDate(new Date(scheduledAt)),
          priority: priority || "normal",
          deviceId,
          createdAt: admin.firestore.Timestamp.now(),
          sent: false,
          cancelled: false
        });

      functions.logger.info("Notification scheduled", { 
        userId, 
        notificationId, 
        scheduledAt 
      });

      return { success: true, notificationId };

    } catch (error) {
      functions.logger.error("Failed to schedule notification", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to schedule notification"
      );
    }
  }
);

/**
 * Cancel a scheduled notification.
 */
export const cancelScheduledNotification = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { notificationId } = data;

    if (!notificationId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Missing notificationId"
      );
    }

    try {
      await db
        .collection("users")
        .doc(userId)
        .collection("scheduledNotifications")
        .doc(notificationId)
        .update({
          cancelled: true,
          cancelledAt: admin.firestore.Timestamp.now()
        });

      return { success: true };

    } catch (error) {
      functions.logger.error("Failed to cancel notification", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to cancel notification"
      );
    }
  }
);

/**
 * Send a push notification immediately.
 * Used for testing and immediate alerts.
 */
export const sendPushNotification = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { title, body, reminderId, deviceId, priority } = data;

    if (!title || !deviceId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Missing required fields: title, deviceId"
      );
    }

    try {
      // Get device FCM token
      const deviceDoc = await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .doc(deviceId)
        .get();

      if (!deviceDoc.exists) {
        throw new functions.https.HttpsError(
          "not-found",
          "Device not found"
        );
      }

      const fcmToken = deviceDoc.data()?.fcmToken;
      const platform = deviceDoc.data()?.platform;

      if (!fcmToken) {
        throw new functions.https.HttpsError(
          "failed-precondition",
          "Device has no FCM token"
        );
      }

      // Build platform-specific message
      const message: admin.messaging.Message = {
        token: fcmToken,
        notification: {
          title,
          body: body || ""
        },
        data: {
          reminderId: reminderId || "",
          timestamp: new Date().toISOString()
        }
      };

      // Platform-specific options
      if (platform === "android") {
        message.android = {
          priority: priority === "urgent" ? "high" : "normal",
          notification: {
            channelId: "aura_reminders",
            priority: priority === "urgent" ? "high" : "default",
            sound: "default"
          }
        };
      } else if (platform === "ios") {
        message.apns = {
          headers: {
            "apns-priority": priority === "urgent" ? "10" : "5"
          },
          payload: {
            aps: {
              alert: {
                title,
                body: body || ""
              },
              sound: "default",
              badge: 1
            }
          }
        };
      }

      await messaging.send(message);

      functions.logger.info("Push notification sent", {
        userId,
        deviceId,
        title
      });

      return { success: true };

    } catch (error) {
      functions.logger.error("Failed to send push", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to send notification"
      );
    }
  }
);

/**
 * Scheduled function to process pending notifications.
 * Runs every minute to send notifications that are due.
 */
export const processScheduledNotifications = functions.pubsub
  .schedule("every 1 minutes")
  .onRun(async (context) => {
    const now = admin.firestore.Timestamp.now();
    const oneMinuteAgo = admin.firestore.Timestamp.fromMillis(
      now.toMillis() - 60000
    );

    try {
      // Get all users
      const usersSnapshot = await db.collection("users").get();

      for (const userDoc of usersSnapshot.docs) {
        const userId = userDoc.id;

        // Get due notifications
        const notificationsSnapshot = await db
          .collection("users")
          .doc(userId)
          .collection("scheduledNotifications")
          .where("sent", "==", false)
          .where("cancelled", "==", false)
          .where("scheduledAt", "<=", now)
          .where("scheduledAt", ">=", oneMinuteAgo)
          .get();

        for (const notifDoc of notificationsSnapshot.docs) {
          const notif = notifDoc.data();

          // Get all active devices for this user
          const devicesSnapshot = await db
            .collection("users")
            .doc(userId)
            .collection("devices")
            .where("isActive", "==", true)
            .get();

          const tokens = devicesSnapshot.docs
            .map((doc) => doc.data().fcmToken)
            .filter((token) => token);

          if (tokens.length > 0) {
            // Send to all devices
            await messaging.sendEachForMulticast({
              tokens,
              notification: {
                title: notif.title,
                body: notif.body
              },
              data: {
                notificationId: notif.id,
                reminderId: notif.reminderId,
                action: "reminder_due"
              },
              android: {
                priority: notif.priority === "urgent" ? "high" : "normal"
              },
              apns: {
                headers: {
                  "apns-priority": notif.priority === "urgent" ? "10" : "5"
                },
                payload: {
                  aps: {
                    sound: "default"
                  }
                }
              }
            });
          }

          // Mark as sent
          await notifDoc.ref.update({
            sent: true,
            sentAt: admin.firestore.Timestamp.now()
          });

          functions.logger.info("Scheduled notification sent", {
            userId,
            notificationId: notif.id
          });
        }
      }

    } catch (error) {
      functions.logger.error("Failed to process scheduled notifications", { error });
    }

    return null;
  });

/**
 * Clean up old notifications (runs daily).
 */
export const cleanupOldNotifications = functions.pubsub
  .schedule("every 24 hours")
  .onRun(async (context) => {
    const thirtyDaysAgo = admin.firestore.Timestamp.fromMillis(
      Date.now() - 30 * 24 * 60 * 60 * 1000
    );

    try {
      const usersSnapshot = await db.collection("users").get();

      for (const userDoc of usersSnapshot.docs) {
        const userId = userDoc.id;

        // Delete old sent/cancelled notifications
        const oldNotifications = await db
          .collection("users")
          .doc(userId)
          .collection("scheduledNotifications")
          .where("scheduledAt", "<", thirtyDaysAgo)
          .get();

        const batch = db.batch();
        oldNotifications.docs.forEach((doc) => {
          batch.delete(doc.ref);
        });
        await batch.commit();

        if (oldNotifications.size > 0) {
          functions.logger.info("Cleaned up old notifications", {
            userId,
            count: oldNotifications.size
          });
        }
      }

    } catch (error) {
      functions.logger.error("Failed to cleanup notifications", { error });
    }

    return null;
  });