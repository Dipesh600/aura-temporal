/**
 * Cross-Device Sync Handlers
 * 
 * Broadcasts reminder changes to all user devices via FCM.
 * Implements silent push for seamless cross-device synchronization.
 */

import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

const db = admin.firestore();
const messaging = admin.messaging();

// Sync operation types
type SyncOperation = "create" | "update" | "delete" | "complete" | "snooze";

// FCM payload for sync
interface SyncPayload {
  action: string;
  reminderId?: string;
  notificationId?: string;
  operation?: SyncOperation;
  timestamp: string;
  sourceDevice: string;
  [key: string]: string | undefined;
}

/**
 * Broadcast a reminder change to all other devices.
 * Called when a reminder is created, updated, deleted, or completed.
 */
export const broadcastReminderChange = functions.https.onCall(
  async (data, context) => {
    // Verify authentication
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { reminderId, operation, sourceDevice, reminderData } = data;

    // Validate required fields
    if (!reminderId || !operation || !sourceDevice) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Missing required fields: reminderId, operation, sourceDevice"
      );
    }

    // Validate operation
    const validOperations: SyncOperation[] = ["create", "update", "delete", "complete", "snooze"];
    if (!validOperations.includes(operation)) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        `Invalid operation. Must be one of: ${validOperations.join(", ")}`
      );
    }

    try {
      // Get all active devices except the source device
      const devicesSnapshot = await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .where("isActive", "==", true)
        .get();

      const targetDevices = devicesSnapshot.docs
        .filter((doc) => doc.id !== sourceDevice)
        .map((doc) => doc.data().fcmToken as string)
        .filter((token) => token);

      if (targetDevices.length === 0) {
        functions.logger.info("No other devices to sync", { userId, reminderId });
        return { success: true, message: "No other devices to sync", sentTo: 0 };
      }

      // Build FCM payload (data-only for silent push)
      const payload: SyncPayload = {
        action: "sync_reminder",
        reminderId,
        operation,
        timestamp: new Date().toISOString(),
        sourceDevice
      };

      // Add reminder data for create/update operations
      if (reminderData && (operation === "create" || operation === "update")) {
        payload.reminderTitle = reminderData.title;
        payload.reminderDueAt = reminderData.dueAt;
      }

      // Send FCM to all target devices
      const response = await messaging.sendEachForMulticast({
        tokens: targetDevices,
        data: payload as { [key: string]: string },
        android: {
          priority: "high"
        },
        apns: {
          headers: {
            "apns-priority": "10",
            "apns-push-type": "background"
          },
          payload: {
            aps: {
              "content-available": 1
            }
          }
        }
      });

      // Log results
      const successCount = response.successCount;
      const failureCount = response.failureCount;

      functions.logger.info("Sync broadcast sent", {
        userId,
        reminderId,
        operation,
        successCount,
        failureCount
      });

      // Handle failed tokens (remove invalid ones)
      if (failureCount > 0) {
        const failedTokens = response.responses
          .map((resp, idx) => (resp.success ? null : targetDevices[idx]))
          .filter((token) => token);

        // Mark devices with failed tokens as inactive
        for (const token of failedTokens) {
          const deviceQuery = await db
            .collection("users")
            .doc(userId)
            .collection("devices")
            .where("fcmToken", "==", token)
            .get();

          const batch = db.batch();
          deviceQuery.docs.forEach((doc) => {
            batch.update(doc.ref, { isActive: false });
          });
          await batch.commit();
        }
      }

      // Record sync event
      await db
        .collection("users")
        .doc(userId)
        .collection("syncEvents")
        .add({
          reminderId,
          operation,
          sourceDevice,
          timestamp: admin.firestore.Timestamp.now(),
          devicesNotified: successCount,
          devicesFailed: failureCount
        });

      return {
        success: true,
        message: "Sync broadcast sent",
        sentTo: successCount,
        failed: failureCount
      };

    } catch (error) {
      functions.logger.error("Sync broadcast failed", { error, userId, reminderId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to broadcast sync"
      );
    }
  }
);

/**
 * Broadcast notification dismissal to all other devices.
 * Cancels pending notifications on other devices when dismissed on one.
 */
export const broadcastNotificationDismissal = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { reminderId, notificationId, sourceDevice } = data;

    if (!reminderId || !notificationId || !sourceDevice) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Missing required fields"
      );
    }

    try {
      // Get all active devices except source
      const devicesSnapshot = await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .where("isActive", "==", true)
        .get();

      const targetDevices = devicesSnapshot.docs
        .filter((doc) => doc.id !== sourceDevice)
        .map((doc) => doc.data().fcmToken as string)
        .filter((token) => token);

      if (targetDevices.length === 0) {
        return { success: true, message: "No other devices", sentTo: 0 };
      }

      // Build dismissal payload
      const payload = {
        action: "dismiss_notification",
        reminderId,
        notificationId,
        timestamp: new Date().toISOString(),
        sourceDevice
      };

      // Send FCM
      const response = await messaging.sendEachForMulticast({
        tokens: targetDevices,
        data: payload,
        android: {
          priority: "high"
        },
        apns: {
          headers: {
            "apns-priority": "10",
            "apns-push-type": "background"
          },
          payload: {
            aps: {
              "content-available": 1
            }
          }
        }
      });

      functions.logger.info("Dismissal broadcast sent", {
        userId,
        notificationId,
        successCount: response.successCount
      });

      return {
        success: true,
        sentTo: response.successCount,
        failed: response.failureCount
      };

    } catch (error) {
      functions.logger.error("Dismissal broadcast failed", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to broadcast dismissal"
      );
    }
  }
);

/**
 * Sync all reminders to a newly registered device.
 * Called when a new device is added to sync existing data.
 */
export const syncRemindersToDevice = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;
    const { deviceId } = data;

    if (!deviceId) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Missing deviceId"
      );
    }

    try {
      // Get all active reminders
      const remindersSnapshot = await db
        .collection("users")
        .doc(userId)
        .collection("reminders")
        .where("isArchived", "==", false)
        .get();

      const reminders = remindersSnapshot.docs.map((doc) => ({
        id: doc.id,
        ...doc.data()
      }));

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

      if (!fcmToken) {
        throw new functions.https.HttpsError(
          "failed-precondition",
          "Device has no FCM token"
        );
      }

      // Send sync payload
      await messaging.send({
        token: fcmToken,
        data: {
          action: "full_sync",
          reminders: JSON.stringify(reminders),
          timestamp: new Date().toISOString()
        },
        android: {
          priority: "high"
        },
        apns: {
          headers: {
            "apns-priority": "10"
          },
          payload: {
            aps: {
              "content-available": 1
            }
          }
        }
      });

      functions.logger.info("Full sync sent to device", {
        userId,
        deviceId,
        reminderCount: reminders.length
      });

      return {
        success: true,
        reminderCount: reminders.length
      };

    } catch (error) {
      functions.logger.error("Full sync failed", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to sync reminders"
      );
    }
  }
);