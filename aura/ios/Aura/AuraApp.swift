import SwiftUI
import UserNotifications
import Firebase

/// Main entry point for the Aura iOS app.
/// Handles app lifecycle, notification authorization, and Firebase initialization.
@main
struct AuraApp: App {
    
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var reminderViewModel = ReminderViewModel()
    @StateObject private var notificationManager = NotificationManager.shared
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(reminderViewModel)
                .environmentObject(notificationManager)
                .onAppear {
                    setupNotifications()
                }
        }
    }
    
    private func setupNotifications() {
        notificationManager.requestAuthorization()
    }
}

/// Content view that handles navigation between screens.
struct ContentView: View {
    @EnvironmentObject var viewModel: ReminderViewModel
    @State private var showingCreateSheet = false
    @State private var selectedReminder: Reminder?
    
    var body: some View {
        NavigationView {
            ReminderListView(
                onCreateNew: { showingCreateSheet = true },
                onReminderSelected: { reminder in
                    selectedReminder = reminder
                }
            )
        }
        .sheet(isPresented: $showingCreateSheet) {
            CreateReminderView(isPresented: $showingCreateSheet)
                .environmentObject(viewModel)
        }
        .sheet(item: $selectedReminder) { reminder in
            ReminderDetailView(reminder: reminder)
                .environmentObject(viewModel)
        }
    }
}

/// App delegate for Firebase and notification handling.
class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Initialize Firebase
        FirebaseApp.configure()
        
        // Set up notification delegate
        UNUserNotificationCenter.current().delegate = self
        
        // Set up Firebase Messaging delegate
        Messaging.messaging().delegate = self
        
        // Register for remote notifications
        application.registerForRemoteNotifications()
        
        return true
    }
    
    // MARK: - UNUserNotificationCenterDelegate
    
    /// Handle notification when app is in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show banner even when app is in foreground
        completionHandler([.banner, .sound, .badge])
    }
    
    /// Handle notification action (snooze, dismiss, complete)
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let notificationId = userInfo["notificationId"] as? String ?? ""
        let reminderId = userInfo["reminderId"] as? String ?? ""
        
        Task {
            await NotificationManager.shared.handleNotificationAction(
                response: response,
                notificationId: notificationId,
                reminderId: reminderId
            )
        }
        
        completionHandler()
    }
    
    // MARK: - MessagingDelegate
    
    /// Handle FCM token refresh
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let token = fcmToken else { return }
        
        print("[FCM] Token received: \(token)")
        
        Task {
            await FirebaseService.shared.registerDevice(fcmToken: token)
        }
    }
    
    // MARK: - Remote Notifications
    
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Messaging.messaging().apnsToken = deviceToken
    }
    
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        // Handle silent push (data-only FCM message)
        Task {
            await FirebaseService.shared.handleSilentPush(userInfo: userInfo)
            completionHandler(.newData)
        }
    }
}

// Placeholder for Firebase import
enum Firebase {
    static func configure() {}
}
typealias FirebaseApp = Firebase
typealias Messaging = MessagingPlaceholder

class MessagingPlaceholder {
    static let shared = MessagingPlaceholder()
    var delegate: Any?
    var apnsToken: Data?
    
    func token(completion: @escaping (String?, Error?) -> Void) {
        completion("placeholder-token", nil)
    }
}

protocol MessagingDelegate: AnyObject {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?)
}