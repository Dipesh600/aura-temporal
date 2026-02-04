/**
 * Device Registration Handlers
 * 
 * Manages device registration for FCM targeting and cross-device sync.
 */

import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import { v4 as uuidv4 } from "uuid";

const db = admin.firestore();

// Device registration data
interface DeviceRegistration {
  id: string;
  userId: string;
  deviceName: string;
  fcmToken: string;
  platform: "ios" | "android";
  osVersion: string;
  appVersion: string;
  registeredAt: admin.firestore.Timestamp;
  lastActiveAt: admin.firestore.Timestamp;
  isActive: boolean;
}

/**
 * Register or update a device for push notifications.
 * Called when the app starts or when FCM token refreshes.
 */
export const registerDevice = functions.https.onCall(
  async (data, context) => {
    // Verify authentication
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated to register a device"
      );
    }

    const userId = context.auth.uid;
    const { deviceId, deviceName, fcmToken, platform, osVersion, appVersion } = data;

    // Validate required fields
    if (!deviceId || !fcmToken || !platform) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Missing required fields: deviceId, fcmToken, platform"
      );
    }

    // Validate platform
    if (!["ios", "android"].includes(platform)) {
      throw new functions.https.HttpsError(
        "invalid-argument",
        "Platform must be 'ios' or 'android'"
      );
    }

    try {
      const now = admin.firestore.Timestamp.now();
      
      const deviceData: DeviceRegistration = {
        id: deviceId,
        userId,
        deviceName: deviceName || "Unknown Device",
        fcmToken,
        platform,
        osVersion: osVersion || "Unknown",
        appVersion: appVersion || "1.0.0",
        registeredAt: now,
        lastActiveAt: now,
        isActive: true
      };

      // Check if device already exists
      const existingDevice = await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .doc(deviceId)
        .get();

      if (existingDevice.exists) {
        // Update existing device
        await existingDevice.ref.update({
          fcmToken,
          lastActiveAt: now,
          isActive: true,
          osVersion: osVersion || existingDevice.data()?.osVersion,
          appVersion: appVersion || existingDevice.data()?.appVersion
        });

        functions.logger.info("Device updated", { userId, deviceId });
      } else {
        // Register new device
        await db
          .collection("users")
          .doc(userId)
          .collection("devices")
          .doc(deviceId)
          .set(deviceData);

        functions.logger.info("Device registered", { userId, deviceId, platform });
      }

      // Deactivate old devices with same FCM token (token reuse)
      const duplicateTokenDevices = await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .where("fcmToken", "==", fcmToken)
        .where("id", "!=", deviceId)
        .get();

      const batch = db.batch();
      duplicateTokenDevices.docs.forEach((doc) => {
        batch.update(doc.ref, { isActive: false });
      });
      await batch.commit();

      return {
        success: true,
        deviceId,
        message: existingDevice.exists ? "Device updated" : "Device registered"
      };

    } catch (error) {
      functions.logger.error("Device registration failed", { error, userId });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to register device"
      );
    }
  }
);

/**
 * Unregister a device (called on logout or app uninstall).
 */
export const unregisterDevice = functions.https.onCall(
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
      await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .doc(deviceId)
        .update({
          isActive: false,
          lastActiveAt: admin.firestore.Timestamp.now()
        });

      functions.logger.info("Device unregistered", { userId, deviceId });

      return { success: true, message: "Device unregistered" };

    } catch (error) {
      functions.logger.error("Device unregistration failed", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to unregister device"
      );
    }
  }
);

/**
 * Get all active devices for the current user.
 */
export const getActiveDevices = functions.https.onCall(
  async (data, context) => {
    if (!context.auth) {
      throw new functions.https.HttpsError(
        "unauthenticated",
        "User must be authenticated"
      );
    }

    const userId = context.auth.uid;

    try {
      const devicesSnapshot = await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .where("isActive", "==", true)
        .orderBy("lastActiveAt", "desc")
        .get();

      const devices = devicesSnapshot.docs.map((doc) => ({
        id: doc.id,
        ...doc.data(),
        registeredAt: doc.data().registeredAt?.toDate(),
        lastActiveAt: doc.data().lastActiveAt?.toDate()
      }));

      return { success: true, devices };

    } catch (error) {
      functions.logger.error("Failed to get devices", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to get devices"
      );
    }
  }
);

/**
 * Update device activity timestamp (heartbeat).
 */
export const updateDeviceActivity = functions.https.onCall(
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
      await db
        .collection("users")
        .doc(userId)
        .collection("devices")
        .doc(deviceId)
        .update({
          lastActiveAt: admin.firestore.Timestamp.now()
        });

      return { success: true };

    } catch (error) {
      functions.logger.error("Failed to update activity", { error });
      throw new functions.https.HttpsError(
        "internal",
        "Failed to update device activity"
      );
    }
  }
);