import Foundation
import UserNotifications
import SwiftUI
import Combine

/// iOS Notification Manager using UNUserNotificationCenter.
/// Implements "Sam Beckman Snooze" via UNTextInputNotificationAction.
@MainActor
class NotificationManager: NSObject, ObservableObject {
    
    static let shared = NotificationManager()
    
    @Published var isAuthorized = false
    @Published var pendingNotifications: [UNNotificationRequest] = []
    
    private let center = UNUserNotificationCenter.current()
    
    // Notification action identifiers
    static let snoozeActionId = "SNOOZE_ACTION"
    static let dismissActionId = "DISMISS_ACTION"
    static let completeActionId = "COMPLETE_ACTION"
    static let categoryId = "REMINDER_CATEGORY"
    static let snoozeInputKey = "snooze_duration"
    
    override init() {
        super.init()
        setupNotificationCategories()
        checkAuthorizationStatus()
    }
    
    // MARK: - Authorization
    
    /// Request notification permissions from the user.
    func requestAuthorization() {
        center.requestAuthorization(options: [.alert, .sound, .badge, .criticalAlert]) { [weak self] granted, error in
            DispatchQueue.main.async {
                self?.isAuthorized = granted
                if granted {
                    print("[Notifications] Authorization granted")
                } else if let error = error {
                    print("[Notifications] Authorization error: \(error)")
                }
            }
        }
    }
    
    /// Check current authorization status.
    private func checkAuthorizationStatus() {
        center.getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.isAuthorized = settings.authorizationStatus == .authorized
            }
        }
    }
    
    // MARK: - Notification Categories
    
    /// Set up notification categories with actions.
    /// Implements "Sam Beckman Snooze" via UNTextInputNotificationAction.
    private func setupNotificationCategories() {
        // Snooze action with custom text input
        let snoozeAction = UNTextInputNotificationAction(
            identifier: Self.snoozeActionId,
            title: "Snooze",
            options: [],
            icon: UNNotificationActionIcon(systemImageName: "clock.arrow.circlepath"),
            textInputButtonTitle: "Snooze",
            textInputPlaceholder: "Minutes (e.g., 22)"
        )
        
        // Dismiss action
        let dismissAction = UNNotificationAction(
            identifier: Self.dismissActionId,
            title: "Dismiss",
            options: [.destructive],
            icon: UNNotificationActionIcon(systemImageName: "xmark")
        )
        
        // Complete action
        let completeAction = UNNotificationAction(
            identifier: Self.completeActionId,
            title: "Done",
            options: [.foreground],
            icon: UNNotificationActionIcon(systemImageName: "checkmark.circle.fill")
        )
        
        // Create category with all actions
        let category = UNNotificationCategory(
            identifier: Self.categoryId,
            actions: [snoozeAction, dismissAction, completeAction],
            intentIdentifiers: [],
            hiddenPreviewsBodyPlaceholder: "Reminder",
            options: [.customDismissAction, .allowInCarPlay]
        )
        
        center.setNotificationCategories([category])
    }
    
    // MARK: - Schedule Notifications
    
    /// Schedule a notification for a reminder.
    func scheduleNotification(for reminder: Reminder) async throws {
        guard isAuthorized else {
            throw NotificationError.notAuthorized
        }
        
        guard reminder.notificationSettings.enableNotifications else {
            return
        }
        
        // Cancel existing notifications for this reminder
        await cancelNotifications(for: reminder.id)
        
        // Schedule notifications for each timing
        for minutesBefore in reminder.notificationSettings.notifyBeforeMinutes {
            let scheduledAt = reminder.dueAt.addingTimeInterval(-Double(minutesBefore * 60))
            
            // Only schedule if in the future
            if scheduledAt > Date() {
                let notificationId = "\(reminder.id)_\(minutesBefore)"
                try await scheduleNotificationRequest(
                    notificationId: notificationId,
                    reminder: reminder,
                    scheduledAt: scheduledAt,
                    minutesBefore: minutesBefore
                )
            }
        }
        
        await refreshPendingNotifications()
    }
    
    /// Create and schedule a single notification request.
    private func scheduleNotificationRequest(
        notificationId: String,
        reminder: Reminder,
        scheduledAt: Date,
        minutesBefore: Int
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        
        if minutesBefore == 0 {
            content.body = reminder.description ?? "Time for: \(reminder.title)"
        } else {
            let timeDesc = minutesBefore >= 60 
                ? "\(minutesBefore / 60) hour(s)" 
                : "\(minutesBefore) minutes"
            content.body = "Due in \(timeDesc): \(reminder.description ?? reminder.title)"
        }
        
        content.sound = reminder.notificationSettings.soundEnabled ? .default : nil
        content.badge = NSNumber(value: UIApplication.shared.applicationIconBadgeNumber + 1)
        content.categoryIdentifier = Self.categoryId
        content.threadIdentifier = reminder.id
        
        // Custom data for handling actions
        content.userInfo = [
            "notificationId": notificationId,
            "reminderId": reminder.id,
            "reminderTitle": reminder.title,
            "allowSnoozeInput": reminder.notificationSettings.allowSnoozeInput
        ]
        
        // Priority-based interruption level
        if #available(iOS 15.0, *) {
            switch reminder.priority {
            case .urgent:
                content.interruptionLevel = .timeSensitive
            case .high:
                content.interruptionLevel = .active
            default:
                content.interruptionLevel = .passive
            }
        }
        
        // Create trigger
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, scheduledAt.timeIntervalSinceNow),
            repeats: false
        )
        
        let request = UNNotificationRequest(
            identifier: notificationId,
            content: content,
            trigger: trigger
        )
        
        try await center.add(request)
        print("[Notifications] Scheduled: \(notificationId) for \(scheduledAt)")
    }
    
    // MARK: - Cancel Notifications
    
    /// Cancel all notifications for a specific reminder.
    func cancelNotifications(for reminderId: String) async {
        let pending = await center.pendingNotificationRequests()
        let matching = pending.filter { $0.identifier.hasPrefix(reminderId) }
        
        center.removePendingNotificationRequests(withIdentifiers: matching.map { $0.identifier })
        print("[Notifications] Cancelled \(matching.count) notifications for \(reminderId)")
        
        await refreshPendingNotifications()
    }
    
    /// Cancel a specific notification.
    func cancelNotification(id: String) async {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        print("[Notifications] Cancelled: \(id)")
        
        await refreshPendingNotifications()
    }
    
    // MARK: - Handle Actions
    
    /// Handle notification action response.
    /// Called from AppDelegate when user interacts with notification.
    func handleNotificationAction(
        response: UNNotificationResponse,
        notificationId: String,
        reminderId: String
    ) async {
        let actionId = response.actionIdentifier
        
        switch actionId {
        case Self.snoozeActionId:
            await handleSnoozeAction(response: response, notificationId: notificationId, reminderId: reminderId)
            
        case Self.dismissActionId:
            await handleDismissAction(notificationId: notificationId, reminderId: reminderId)
            
        case Self.completeActionId:
            await handleCompleteAction(reminderId: reminderId)
            
        case UNNotificationDefaultActionIdentifier:
            // User tapped notification - open app
            print("[Notifications] Tapped: \(reminderId)")
            
        case UNNotificationDismissActionIdentifier:
            // User dismissed notification
            print("[Notifications] Dismissed: \(reminderId)")
            
        default:
            print("[Notifications] Unknown action: \(actionId)")
        }
    }
    
    /// Handle "Sam Beckman Snooze" action with custom duration.
    private func handleSnoozeAction(
        response: UNNotificationResponse,
        notificationId: String,
        reminderId: String
    ) async {
        var durationMinutes: Int = 30 // Default
        
        // Extract custom duration from text input
        if let textResponse = response as? UNTextInputNotificationResponse {
            let input = textResponse.userText.trimmingCharacters(in: .whitespacesAndNewlines)
            durationMinutes = Int(input) ?? 30
        }
        
        print("[Notifications] Snooze: \(reminderId) for \(durationMinutes) minutes")
        
        // Broadcast snooze action
        NotificationCenter.default.post(
            name: .reminderSnoozed,
            object: nil,
            userInfo: [
                "reminderId": reminderId,
                "duration": durationMinutes
            ]
        )
    }
    
    private func handleDismissAction(notificationId: String, reminderId: String) async {
        print("[Notifications] Dismiss action: \(reminderId)")
        
        NotificationCenter.default.post(
            name: .reminderDismissed,
            object: nil,
            userInfo: ["reminderId": reminderId]
        )
    }
    
    private func handleCompleteAction(reminderId: String) async {
        print("[Notifications] Complete action: \(reminderId)")
        
        NotificationCenter.default.post(
            name: .reminderCompleted,
            object: nil,
            userInfo: ["reminderId": reminderId]
        )
    }
    
    // MARK: - Helpers
    
    /// Refresh list of pending notifications.
    func refreshPendingNotifications() async {
        let pending = await center.pendingNotificationRequests()
        await MainActor.run {
            pendingNotifications = pending
        }
    }
    
    /// Clear all pending notifications.
    func clearAllNotifications() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
    
    /// Reset app badge count.
    func clearBadge() {
        UIApplication.shared.applicationIconBadgeNumber = 0
    }
}

// MARK: - Notification Names

extension Notification.Name {
    static let reminderSnoozed = Notification.Name("com.aura.reminderSnoozed")
    static let reminderDismissed = Notification.Name("com.aura.reminderDismissed")
    static let reminderCompleted = Notification.Name("com.aura.reminderCompleted")
}

// MARK: - Errors

enum NotificationError: LocalizedError {
    case notAuthorized
    case scheduleFailed(String)
    
    var errorDescription: String? {
        switch self {
        case .notAuthorized:
            return "Notification permissions not granted"
        case .scheduleFailed(let reason):
            return "Failed to schedule notification: \(reason)"
        }
    }
}