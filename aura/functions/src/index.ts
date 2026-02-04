/**
 * Aura Cloud Functions
 * 
 * Firebase Cloud Functions for cross-device sync, notifications,
 * and backend services for the Aura Temporal Management System.
 */

import * as functions from "firebase-functions";
import * as admin from "firebase-admin";

// Initialize Firebase Admin
admin.initializeApp();

// Export handlers
export * from "./handlers/device";
export * from "./handlers/sync";
export * from "./handlers/notifications";
export * from "./handlers/auth";
export * from "./handlers/reminders";
export * from "./handlers/webhooks";

// Health check endpoint
export const healthCheck = functions.https.onRequest((req, res) => {
  res.json({
    status: "healthy",
    timestamp: new Date().toISOString(),
    version: "1.0.0",
    service: "aura-functions"
  });
});