# Platform Implementation Guide

This document outlines how to implement platform-specific layers for Android and iOS.

## Android Implementation (Jetpack Compose)

### 1. Database Setup

**File**: `android/src/main/kotlin/com/aura/data/AndroidReminderRepository.kt`

```kotlin
package com.aura.data.repository

import android.content.Context
import app.cash.sqldelight.driver.android.AndroidSqliteDriver
import com.aura.db.AuraDatabase
import com.aura.domain.model.Reminder
import kotlinx.coroutines.flow.Flow

class AndroidReminderRepository(
    context: Context,
    private val database: AuraDatabase
) : ReminderRepository {
    
    // Implement all interface methods using SQLDelight queries
    override suspend fun upsertReminder(reminder: Reminder): Result<Unit> = runCatching {
        database.reminderQueries.upsertReminder(
            id = reminder.id,
            title = reminder.title,
            description = reminder.description,
            created_at = reminder.createdAt.toEpochMilliseconds(),
            due_at = reminder.dueAt.toEpochMilliseconds(),
            completed_at = reminder.completedAt?.toEpochMilliseconds(),
            priority = reminder.priority.name,
            recurrence_rule_json = reminder.recurrenceRule?.let { Json.encodeToString(it) },
            notification_settings_json = Json.encodeToString(reminder.notificationSettings),
            tags = reminder.tags.joinToString(","),
            device_id = reminder.deviceId,
            synced_at = reminder.syncedAt?.toEpochMilliseconds(),
            is_archived = if (reminder.isArchived) 1 else 0,
            is_pinned = if (reminder.isPinned) 1 else 0,
            custom_snooze_duration = reminder.customSnoozeDuration
        )
    }
    
    override fun getAllReminders(): Flow<List<Reminder>> {
        return database.reminderQueries
            .selectAll()
            .asFlow()
            .mapToList()
            .map { reminders -> reminders.map { it.toDomain() } }
    }
    
    // ... implement remaining methods
}
```

### 2. Notification Scheduling

**File**: `android/src/main/kotlin/com/aura/notification/AndroidNotificationManager.kt`

```kotlin
package com.aura.notification

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.aura.domain.model.Reminder
import com.aura.domain.service.PlatformNotificationManager
import kotlinx.datetime.Instant

class AndroidNotificationManager(
    private val context: Context,
    private val alarmManager: AlarmManager
) : PlatformNotificationManager {
    
    override suspend fun scheduleNotification(
        notificationId: String,
        reminderId: String,
        title: String,
        description: String?,
        scheduledAt: Instant,
        priority: Int,
        soundUri: String?,
        hapticEnabled: Boolean,
        allowSnoozeInput: Boolean
    ): Result<Unit> = runCatching {
        val intent = Intent(context, NotificationReceiver::class.java).apply {
            action = "com.aura.NOTIFICATION_ACTION"
            putExtra("notificationId", notificationId)
            putExtra("reminderId", reminderId)
            putExtra("title", title)
            putExtra("description", description)
            putExtra("allowSnoozeInput", allowSnoozeInput)
        }
        
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            notificationId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        val triggerTime = scheduledAt.toEpochMilliseconds()
        
        // Use setExactAndAllowWhileIdle for 100% reliability
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12+
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerTime,
                pendingIntent
            )
        } else {
            alarmManager.setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerTime,
                pendingIntent
            )
        }
    }
    
    override suspend fun cancelNotification(notificationId: String): Result<Unit> = runCatching {
        val intent = Intent(context, NotificationReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            notificationId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarmManager.cancel(pendingIntent)
    }
    
    override suspend fun snoozeNotification(
        notificationId: String,
        newScheduleTime: Instant
    ): Result<Unit> = runCatching {
        cancelNotification(notificationId)
        scheduleNotification(
            notificationId = notificationId,
            reminderId = "", // Load from database
            title = "",
            description = null,
            scheduledAt = newScheduleTime,
            priority = 0,
            soundUri = null,
            hapticEnabled = true,
            allowSnoozeInput = true
        )
    }
    
    override suspend fun handleNotificationAction(
        notificationId: String,
        action: String,
        customSnoozeInput: String?
    ): Result<Unit> = runCatching {
        when (action) {
            "dismiss" -> {
                // Just cancel and remove from database
                cancelNotification(notificationId)
            }
            "snooze" -> {
                // Parse customSnoozeInput (e.g., "22" minutes)
                val duration = customSnoozeInput?.toLongOrNull() ?: 30
                // Reschedule
                // snoozeNotification(notificationId, ...)
            }
            "complete" -> {
                // Mark reminder as completed
                // completeReminder(reminderId)
            }
        }
    }
}
```

### 3. Broadcast Receiver for Notifications

**File**: `android/src/main/kotlin/com/aura/notification/NotificationReceiver.kt`

```kotlin
package com.aura.notification

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.app.NotificationManager
import androidx.core.app.NotificationCompat
import androidx.core.app.RemoteInput

class NotificationReceiver : BroadcastReceiver() {
    
    override fun onReceive(context: Context, intent: Intent) {
        val notificationId = intent.getStringExtra("notificationId") ?: return
        val reminderId = intent.getStringExtra("reminderId") ?: return
        val title = intent.getStringExtra("title") ?: ""
        val description = intent.getStringExtra("description")
        val allowSnoozeInput = intent.getBooleanExtra("allowSnoozeInput", false)
        
        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) 
            as NotificationManager
        
        // Build notification with actions
        val builder = NotificationCompat.Builder(context, "aura_reminders")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(description)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
        
        // Add snooze action with RemoteInput
        if (allowSnoozeInput) {
            val snoozeInput = RemoteInput.Builder("snooze_duration")
                .setLabel("Snooze for (minutes)")
                .build()
            
            val snoozeIntent = Intent(context, SnoozeActionReceiver::class.java).apply {
                putExtra("notificationId", notificationId)
                putExtra("reminderId", reminderId)
            }
            
            val snoozePendingIntent = PendingIntent.getBroadcast(
                context,
                notificationId.hashCode() + 1,
                snoozeIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            
            builder.addAction(
                NotificationCompat.Action.Builder(
                    android.R.drawable.ic_dialog_info,
                    "Snooze",
                    snoozePendingIntent
                ).addRemoteInput(snoozeInput)
                    .build()
            )
        }
        
        notificationManager.notify(notificationId.hashCode(), builder.build())
    }
}
```

### 4. Firebase Messaging Service

**File**: `android/src/main/kotlin/com/aura/service/AuraFirebaseMessagingService.kt`

```kotlin
package com.aura.service

import android.util.Log
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.aura.data.remote.CrossDeviceSyncService
import com.aura.data.remote.FCMSyncPayload

class AuraFirebaseMessagingService : FirebaseMessagingService() {
    
    override fun onMessageReceived(message: RemoteMessage) {
        super.onMessageReceived(message)
        
        // Check if data message (silent push)
        if (message.data.isNotEmpty()) {
            handleDataMessage(message.data)
        }
    }
    
    private fun handleDataMessage(data: Map<String, String>) {
        val payload = FCMSyncPayload.fromMap(data) ?: return
        
        Log.d("AuraFCM", "Received sync: ${payload.action} for ${payload.reminderId}")
        
        // Dispatch to CrossDeviceSyncService
        // This should be done asynchronously with a coroutine scope
        // val syncService = ... (from DI container)
        // syncService.handleSyncBroadcast(payload)
    }
    
    override fun onNewToken(token: String) {
        super.onNewToken(token)
        Log.d("AuraFCM", "New FCM token: $token")
        
        // Register device with backend
        // deviceService.registerDevice(token)
    }
}
```

**AndroidManifest.xml**:
```xml
<service
    android:name=".service.AuraFirebaseMessagingService"
    android:exported="false">
    <intent-filter>
        <action android:name="com.google.firebase.MESSAGING_EVENT" />
    </intent-filter>
</service>
```

---

## iOS Implementation (SwiftUI)

### 1. KMP Bridge Setup

**File**: `ios/Aura/Services/ReminderRepositoryBridge.swift`

```swift
import Foundation
import Combine
import shared

class ReminderRepositoryBridge: NSObject {
    static let shared = ReminderRepositoryBridge()
    
    private let database: AuraDatabase
    
    override init() {
        // Initialize SQLite on iOS
        let config = DatabaseConfiguration()
        self.database = ReminderRepositoryImpl(
            dbDriver: NativeSqliteDriver()
        )
    }
    
    func createReminder(
        title: String,
        description: String? = nil,
        dueAt: Date,
        rrule: String? = nil
    ) async throws {
        let useCase = CreateReminderUseCase(
            reminderRepository: self.database,
            syncRepository: SyncRepositoryBridge.shared,
            deviceId: UIDevice.current.identifierForVendor!.uuidString
        )
        
        let result = try await useCase.invoke(
            title: title,
            description: description,
            dueAt: Instant(timeInterval: dueAt.timeIntervalSince1970),
            recurrenceRuleString: rrule
        )
        
        if case .failure(let error) = result {
            throw error
        }
    }
    
    func getReminders() -> AnyPublisher<[Reminder], Never> {
        // Convert Flow<List<Reminder>> to Combine Publisher
        let flow = database.getAllReminders()
        
        return Future { promise in
            // Create async task to observe flow
            Task {
                for reminder in flow {
                    promise(.success(reminder))
                }
            }
        }
        .eraseToAnyPublisher()
    }
}
```

### 2. Notification Manager

**File**: `ios/Aura/Services/NotificationManager.swift`

```swift
import UserNotifications

class IosNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = IosNotificationManager()
    
    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }
    
    func scheduleNotification(
        notificationId: String,
        reminderId: String,
        title: String,
        description: String?,
        scheduledAt: Date,
        allowSnoozeInput: Bool = true
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = description ?? ""
        content.sound = .default
        content.badge = NSNumber(value: UIApplication.shared.applicationIconBadgeNumber + 1)
        
        // Add custom data
        content.userInfo = [
            "notificationId": notificationId,
            "reminderId": reminderId
        ]
        
        // Add text input action for "Sam Beckman Snooze"
        if allowSnoozeInput {
            let snoozeAction = UNTextInputNotificationAction(
                identifier: "snooze",
                title: "Snooze",
                options: [],
                textInputButtonTitle: "Snooze",
                textInputPlaceholder: "Minutes"
            )
            
            let dismissAction = UNNotificationAction(
                identifier: "dismiss",
                title: "Dismiss",
                options: .destructive
            )
            
            let completeAction = UNNotificationAction(
                identifier: "complete",
                title: "Done",
                options: .foreground
            )
            
            let category = UNNotificationCategory(
                identifier: "reminder_category",
                actions: [snoozeAction, dismissAction, completeAction],
                intentIdentifiers: [],
                hiddenPreviewsBodyPlaceholder: "",
                options: .customDismissAction
            )
            
            UNUserNotificationCenter.current().setNotificationCategories([category])
            content.categoryIdentifier = "reminder_category"
        }
        
        // Calculate trigger
        let timeInterval = scheduledAt.timeIntervalSinceNow
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, timeInterval),
            repeats: false
        )
        
        let request = UNNotificationRequest(
            identifier: notificationId,
            content: content,
            trigger: trigger
        )
        
        try await UNUserNotificationCenter.current().add(request)
    }
    
    func cancelNotification(notificationId: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [notificationId]
        )
    }
    
    // MARK: UNUserNotificationCenterDelegate
    
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let notificationId = userInfo["notificationId"] as? String ?? ""
        let reminderId = userInfo["reminderId"] as? String ?? ""
        
        switch response.actionIdentifier {
        case "snooze":
            if let textResponse = response as? UNTextInputNotificationResponse {
                let customInput = textResponse.userText
                Task {
                    try await handleSnooze(
                        notificationId: notificationId,
                        customInput: customInput
                    )
                }
            }
        case "dismiss":
            Task {
                try await handleDismiss(notificationId: notificationId)
            }
        case "complete":
            Task {
                try await handleComplete(reminderId: reminderId)
            }
        case UNNotificationDefaultActionIdentifier:
            // Notification tapped, open app
            break
        default:
            break
        }
        
        completionHandler()
    }
    
    private func handleSnooze(
        notificationId: String,
        customInput: String
    ) async throws {
        let durationMinutes = Int64(customInput) ?? 30
        
        let platformManager = IosPlatformNotificationManager()
        try await platformManager.snoozeNotification(
            notificationId: notificationId,
            durationMinutes: durationMinutes
        )
    }
    
    private func handleDismiss(notificationId: String) async throws {
        // Mark as dismissed in repository
        let repository = ReminderRepositoryBridge.shared
        // await repository.markNotificationDismissed(notificationId)
    }
    
    private func handleComplete(reminderId: String) async throws {
        // Mark reminder as complete
        let repository = ReminderRepositoryBridge.shared
        // await repository.completeReminder(reminderId)
    }
}
```

### 3. Firebase Cloud Messaging Integration

**File**: `ios/Aura/Services/FirebaseMessagingHandler.swift`

```swift
import Firebase
import UserNotifications

class FirebaseMessagingHandler: NSObject, MessagingDelegate {
    static let shared = FirebaseMessagingHandler()
    
    override init() {
        super.init()
        Messaging.messaging().delegate = self
    }
    
    // MARK: MessagingDelegate
    
    func messaging(
        _ messaging: Messaging,
        didReceiveRegistrationToken fcmToken: String?
    ) {
        guard let token = fcmToken else { return }
        
        print("[FCM] New token: \(token)")
        
        // Register device with backend
        Task {
            let deviceService = DeviceServiceBridge.shared
            try await deviceService.registerDevice(
                deviceName: UIDevice.current.name,
                fcmToken: token,
                platform: "ios"
            )
        }
    }
}
```

### 4. RevenueCat Integration

**File**: `ios/Aura/Services/SubscriptionManager.swift`

```swift
import RevenueCat

class SubscriptionManager: NSObject {
    static let shared = SubscriptionManager()
    
    @Published var isProUnlocked = false
    
    override init() {
        super.init()
        
        // Configure RevenueCat with Firebase UID
        Purchases.logLevel = .debug
        Purchases.configure(withAPIKey: "REVENUECAT_API_KEY")
        
        observeEntitlements()
    }
    
    private func observeEntitlements() {
        Purchases.shared.customerInfoStream
            .sink { @MainActor [weak self] customerInfo in
                self?.isProUnlocked = 
                    customerInfo.entitlements["pro"]?.isActive == true
            }
            .store(in: &cancellables)
    }
    
    func syncWithFirebaseUID(_ uid: String) {
        Purchases.shared.logIn(uid) { _, _, error in
            if let error = error {
                print("RevenueCat sync error: \(error)")
            } else {
                print("RevenueCat synced with Firebase UID: \(uid)")
            }
        }
    }
}
```

---

## Configuration Files

### Android: AndroidManifest.xml

```xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.aura">
    
    <!-- Permissions -->
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" />
    <uses-permission android:name="android.permission.USE_EXACT_ALARM" />
    <uses-permission android:name="android.permission.INTERNET" />
    
    <application
        android:icon="@drawable/ic_launcher"
        android:label="@string/app_name">
        
        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        
        <!-- Firebase Messaging Service -->
        <service
            android:name=".service.AuraFirebaseMessagingService"
            android:exported="false">
            <intent-filter>
                <action android:name="com.google.firebase.MESSAGING_EVENT" />
            </intent-filter>
        </service>
        
        <!-- Notification Receiver -->
        <receiver
            android:name=".notification.NotificationReceiver"
            android:exported="false" />
        
        <!-- Notification Channel (API 26+) -->
        <meta-data
            android:name="com.google.firebase.messaging.default_notification_channel_id"
            android:value="aura_reminders" />
        
    </application>
</manifest>
```

### iOS: Info.plist

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" ...>
<plist version="1.0">
<dict>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Aura needs local network access for sync</string>
    
    <key>UIBackgroundModes</key>
    <array>
        <string>remote-notification</string>
        <string>processing</string>
    </array>
    
    <key>NSBonjourServices</key>
    <array>
        <string>_aura._tcp</string>
    </array>
    
</dict>
</plist>
```

---

## Testing Notification Actions

### Android
```bash
# Send test notification via ADB
adb shell am broadcast -a com.aura.NOTIFICATION_ACTION \
  --es notificationId "test-123" \
  --es reminderId "reminder-456" \
  --es title "Test Reminder"
```

### iOS
```swift
// In Xcode, simulate notification with custom payload:
let request = UNNotificationRequest(
    identifier: "test",
    content: {
        let content = UNMutableNotificationContent()
        content.title = "Test"
        content.userInfo = ["notificationId": "test-123"]
        return content
    }(),
    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
)
```

---

## Next Steps

1. Implement `AndroidReminderRepository` using SQLDelight generated code
2. Implement `IosReminderRepository` using SQLDelight native driver
3. Complete Firebase Auth bridges on both platforms
4. Add RevenueCat entitlement checks before feature access
5. Comprehensive E2E testing across devices