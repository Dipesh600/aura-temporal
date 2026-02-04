import Foundation
import UIKit

/// Firebase Cloud Messaging service for iOS.
/// Handles silent pushes for cross-device sync.
@MainActor
class FirebaseService: ObservableObject {
    
    static let shared = FirebaseService()
    
    @Published var isRegistered = false
    @Published var fcmToken: String?
    
    private let storage = ReminderStorage.shared
    private let notificationManager = NotificationManager.shared
    
    private var deviceId: String {
        UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
    }
    
    private init() {}
    
    // MARK: - Device Registration
    
    /// Register device with FCM token.
    func registerDevice(fcmToken: String) async {
        self.fcmToken = fcmToken
        
        do {
            // In production, this would call a backend API
            // For now, we just store locally
            let registration = DeviceRegistration(
                id: deviceId,
                deviceName: UIDevice.current.name,
                fcmToken: fcmToken,
                platform: "ios",
                osVersion: UIDevice.current.systemVersion,
                appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
                registeredAt: Date(),
                lastActiveAt: Date(),
                isActive: true
            )
            
            // Store registration (in real app, send to server)
            UserDefaults.standard.set(fcmToken, forKey: "fcm_token")
            UserDefaults.standard.set(deviceId, forKey: "device_id")
            
            isRegistered = true
            print("[Firebase] Device registered: \(deviceId)")
            
        } catch {
            print("[Firebase] Registration failed: \(error)")
        }
    }
    
    // MARK: - Silent Push Handling
    
    /// Handle incoming silent push (data-only FCM message).
    func handleSilentPush(userInfo: [AnyHashable: Any]) async {
        print("[Firebase] Silent push received: \(userInfo)")
        
        guard let payload = FCMSyncPayload.from(userInfo: userInfo) else {
            print("[Firebase] Invalid payload")
            return
        }
        
        await processSyncPayload(payload)
    }
    
    /// Process sync payload and update local data.
    private func processSyncPayload(_ payload: FCMSyncPayload) async {
        // Skip if from this device
        if payload.sourceDevice == deviceId {
            print("[Firebase] Ignoring self-originated message")
            return
        }
        
        print("[Firebase] Processing: \(payload.action) for \(payload.reminderId ?? "unknown")")
        
        switch payload.action {
        case "dismiss_notification":
            await handleDismissNotification(payload)
            
        case "sync_reminder":
            await handleSyncReminder(payload)
            
        default:
            print("[Firebase] Unknown action: \(payload.action)")
        }
    }
    
    private func handleDismissNotification(_ payload: FCMSyncPayload) async {
        guard let notificationId = payload.notificationId else { return }
        
        // Cancel local notification
        await notificationManager.cancelNotification(id: notificationId)
        
        // Update database
        if let reminderId = payload.reminderId {
            do {
                var instance = NotificationInstance(
                    id: notificationId,
                    reminderId: reminderId,
                    scheduledAt: Date(),
                    dismissedAt: Date(),
                    deviceId: deviceId
                )
                try await storage.saveNotificationInstance(instance)
            } catch {
                print("[Firebase] Failed to update notification: \(error)")
            }
        }
    }
    
    private func handleSyncReminder(_ payload: FCMSyncPayload) async {
        guard let reminderId = payload.reminderId else { return }
        
        switch payload.operation {
        case "delete":
            do {
                try await storage.deleteReminder(id: reminderId)
                await notificationManager.cancelNotifications(for: reminderId)
                print("[Firebase] Deleted reminder: \(reminderId)")
            } catch {
                print("[Firebase] Failed to delete: \(error)")
            }
            
        case "complete":
            do {
                if var reminder = try await storage.getReminder(id: reminderId) {
                    reminder.completedAt = Date()
                    try await storage.saveReminder(reminder)
                    await notificationManager.cancelNotifications(for: reminderId)
                    print("[Firebase] Completed reminder: \(reminderId)")
                }
            } catch {
                print("[Firebase] Failed to complete: \(error)")
            }
            
        case "update":
            // In a real app, fetch updated data from server
            print("[Firebase] Reminder updated: \(reminderId)")
            
        default:
            print("[Firebase] Unknown operation: \(payload.operation ?? "nil")")
        }
        
        // Notify UI to refresh
        NotificationCenter.default.post(name: .remindersUpdated, object: nil)
    }
    
    // MARK: - Broadcast Changes
    
    /// Broadcast a reminder change to other devices.
    func broadcastReminderChange(
        reminderId: String,
        operation: String
    ) async {
        // In production, this would call Firebase Cloud Functions
        // to send FCM messages to other devices
        
        let payload: [String: Any] = [
            "action": "sync_reminder",
            "reminderId": reminderId,
            "operation": operation,
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "sourceDevice": deviceId
        ]
        
        print("[Firebase] Broadcasting: \(payload)")
        
        // TODO: Call Cloud Function
        // await callCloudFunction("broadcastReminderChange", data: payload)
    }
    
    /// Broadcast notification dismissal to other devices.
    func broadcastNotificationDismissal(
        reminderId: String,
        notificationId: String
    ) async {
        let payload: [String: Any] = [
            "action": "dismiss_notification",
            "reminderId": reminderId,
            "notificationId": notificationId,
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "sourceDevice": deviceId
        ]
        
        print("[Firebase] Broadcasting dismissal: \(payload)")
        
        // TODO: Call Cloud Function
    }
}

// MARK: - FCM Sync Payload

struct FCMSyncPayload {
    let action: String
    let reminderId: String?
    let notificationId: String?
    let operation: String?
    let timestamp: String
    let sourceDevice: String
    let extraData: [String: Any]
    
    static func from(userInfo: [AnyHashable: Any]) -> FCMSyncPayload? {
        guard let action = userInfo["action"] as? String,
              let timestamp = userInfo["timestamp"] as? String,
              let sourceDevice = userInfo["sourceDevice"] as? String else {
            return nil
        }
        
        return FCMSyncPayload(
            action: action,
            reminderId: userInfo["reminderId"] as? String,
            notificationId: userInfo["notificationId"] as? String,
            operation: userInfo["operation"] as? String,
            timestamp: timestamp,
            sourceDevice: sourceDevice,
            extraData: userInfo as? [String: Any] ?? [:]
        )
    }
}

// MARK: - Device Registration Model

struct DeviceRegistration: Codable {
    let id: String
    let deviceName: String
    let fcmToken: String
    let platform: String
    let osVersion: String
    let appVersion: String
    let registeredAt: Date
    var lastActiveAt: Date
    var isActive: Bool
}

// MARK: - Notification Names

extension Notification.Name {
    static let remindersUpdated = Notification.Name("com.aura.remindersUpdated")
}