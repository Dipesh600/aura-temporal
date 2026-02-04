import UserNotifications

/// Notification Service Extension for rich notifications and background processing.
class NotificationService: UNNotificationServiceExtension {
    
    var contentHandler: ((UNNotificationContent) -> Void)?
    var bestAttemptContent: UNMutableNotificationContent?
    
    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        bestAttemptContent = (request.content.mutableCopy() as? UNMutableNotificationContent)
        
        guard let bestAttemptContent = bestAttemptContent else {
            contentHandler(request.content)
            return
        }
        
        // Process the notification
        processNotification(bestAttemptContent)
        
        // Deliver the notification
        contentHandler(bestAttemptContent)
    }
    
    override func serviceExtensionTimeWillExpire() {
        // Called just before the extension will be terminated by the system.
        // Use this as an opportunity to deliver your "best attempt" at modified content.
        if let contentHandler = contentHandler, let bestAttemptContent = bestAttemptContent {
            contentHandler(bestAttemptContent)
        }
    }
    
    private func processNotification(_ content: UNMutableNotificationContent) {
        // Check if this is a silent sync message
        if let action = content.userInfo["action"] as? String {
            switch action {
            case "dismiss_notification":
                // Cancel the notification identified in payload
                if let notificationId = content.userInfo["notificationId"] as? String {
                    UNUserNotificationCenter.current().removePendingNotificationRequests(
                        withIdentifiers: [notificationId]
                    )
                }
                
            case "sync_reminder":
                // Handle sync - in real app, update local database
                if let operation = content.userInfo["operation"] as? String,
                   let reminderId = content.userInfo["reminderId"] as? String {
                    handleSyncOperation(operation: operation, reminderId: reminderId)
                }
                
            default:
                break
            }
        }
        
        // Modify notification content if needed
        if let priority = content.userInfo["priority"] as? String {
            switch priority {
            case "URGENT":
                content.title = "⚠️ \(content.title)"
            case "HIGH":
                content.title = "❗ \(content.title)"
            default:
                break
            }
        }
    }
    
    private func handleSyncOperation(operation: String, reminderId: String) {
        // In a real implementation, this would update the shared database
        // Since NSE has limited capabilities, we post a notification for the main app
        
        switch operation {
        case "delete":
            // Cancel any pending notifications for this reminder
            UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                let matching = requests.filter { $0.identifier.hasPrefix(reminderId) }
                let ids = matching.map { $0.identifier }
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
            }
            
        case "complete":
            // Cancel notifications and mark as complete
            UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                let matching = requests.filter { $0.identifier.hasPrefix(reminderId) }
                let ids = matching.map { $0.identifier }
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
            }
            
        default:
            break
        }
    }
}