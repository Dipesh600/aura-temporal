# Aura – Quick Start Guide

## Project Structure at a Glance

```
aura/                                    # Root project
├── shared/                              # Kotlin Multiplatform module
│   ├── src/commonMain/kotlin/           # Shared business logic (100% cross-platform)
│   │   ├── domain/model/Reminder.kt     # Core data model + RFC 5545 RRule
│   │   ├── domain/usecase/              # Use cases (orchestration layer)
│   │   ├── domain/util/RRuleParser.kt   # RRule parsing & calculation
│   │   ├── domain/service/              # Cross-platform service interfaces
│   │   └── data/repository/             # Repository interfaces
│   ├── src/commonMain/sqldelight/       # SQLDelight schema
│   ├── src/androidMain/kotlin/          # Android-specific implementations
│   ├── src/iosMain/kotlin/              # iOS-specific implementations (KMP bridges)
│   └── src/commonTest/kotlin/           # Unit tests (shared)
│
├── android/                             # Android app (Jetpack Compose)
│   ├── src/main/kotlin/com/aura/
│   │   ├── MainActivity.kt
│   │   ├── ui/                          # Compose screens
│   │   ├── notification/                # AlarmManager + BroadcastReceiver
│   │   ├── service/                     # Firebase + RevenueCat implementations
│   │   └── data/                        # Android repository implementations
│   └── build.gradle.kts
│
├── ios/                                 # iOS app (SwiftUI)
│   ├── Aura/
│   │   ├── AuraApp.swift
│   │   ├── Views/                       # SwiftUI screens
│   │   ├── Services/                    # KMP bridges + notification handlers
│   │   └── Managers/                    # Firebase + RevenueCat + sync
│   ├── AuraNotificationService/         # UNNotificationServiceExtension
│   ├── Podfile                          # CocoaPods for iOS KMP
│   └── Aura.xcodeproj
│
├── build.gradle.kts                     # Root Gradle config
├── settings.gradle.kts                  # Project setup
├── README.md                            # Overview
├── ARCHITECTURE.md                      # Design patterns & layers
├── PLATFORM_IMPLEMENTATION.md           # Detailed iOS/Android setup
└── QUICKSTART.md                        # This file
```

## What's Already Done ✅

### 1. **Shared Module** (100% complete scaffold)
- ✅ Core data models (`Reminder`, `RecurrenceRule`, `NotificationInstance`)
- ✅ RFC 5545 RRule parser (`RRuleParser` + `RRuleCalculator`)
- ✅ Repository interfaces (`ReminderRepository`, `SyncRepository`)
- ✅ 9 domain use cases (create, complete, snooze, sync, etc.)
- ✅ Cross-platform service interfaces (Firebase, RevenueCat, notifications)
- ✅ SQLDelight schema with 4 tables + indexes
- ✅ Unit tests for RRule parsing

### 2. **Gradle Configuration**
- ✅ KMP setup for Android + iOS
- ✅ SQLDelight integration
- ✅ Dependencies declared (Coroutines, Serialization, Firebase, RevenueCat)

### 3. **Documentation**
- ✅ Architecture overview
- ✅ Platform implementation guide
- ✅ Database schema explained
- ✅ Cross-device sync flow documented

---

## What You Need to Implement

### Phase 1: Android (Jetpack Compose UI)

**Priority: HIGH**

#### 1. Database Initialization
Create `android/src/main/kotlin/com/aura/data/AndroidReminderRepository.kt`:
- Implement `ReminderRepository` interface using SQLDelight
- Connect to `AuraDatabase` (generated from SQLDelight)
- Implement all CRUD methods

**File template provided in** `PLATFORM_IMPLEMENTATION.md`

#### 2. Notification Scheduling
Create `android/src/main/kotlin/com/aura/notification/AndroidNotificationManager.kt`:
- Implement `PlatformNotificationManager` interface
- Use `AlarmManager.setExactAndAllowWhileIdle()` for scheduling
- Create `NotificationReceiver` for alarm broadcasts

**File template provided in** `PLATFORM_IMPLEMENTATION.md`

#### 3. Main UI (Jetpack Compose)
Create `android/src/main/kotlin/com/aura/MainActivity.kt`:
```kotlin
@Composable
fun ReminderListScreen(viewModel: ReminderViewModel) {
    // List of reminders
    // New reminder FAB
    // Detail navigation
}
```

#### 4. RemoteInput for Snooze
In `NotificationReceiver`:
```kotlin
val snoozeInput = RemoteInput.Builder("snooze_duration")
    .setLabel("Snooze for (minutes)")
    .build()

// User types "22" in notification → custom snooze duration
```

#### 5. Firebase Messaging Service
Create `android/src/main/kotlin/com/aura/service/AuraFirebaseMessagingService.kt`:
- Extend `FirebaseMessagingService`
- Handle data-only (silent) FCM messages
- Call `CrossDeviceSyncService.handleSyncBroadcast()`

**File template provided in** `PLATFORM_IMPLEMENTATION.md`

### Phase 2: iOS (SwiftUI UI)

**Priority: HIGH**

#### 1. KMP Bridge for Shared Module
Create `ios/Aura/Services/ReminderRepositoryBridge.swift`:
- Wrap Kotlin shared module in Swift
- Initialize SQLDelight driver for iOS
- Call use cases from SwiftUI ViewModels

**File template provided in** `PLATFORM_IMPLEMENTATION.md`

#### 2. UNTextInputNotificationAction
Create `ios/Aura/Services/NotificationManager.swift`:
```swift
let snoozeAction = UNTextInputNotificationAction(
    identifier: "snooze",
    title: "Snooze",
    textInputPlaceholder: "Minutes"
)
// User types "22" directly in notification → custom snooze
```

#### 3. Main SwiftUI App
Create `ios/Aura/AuraApp.swift`:
```swift
@main
struct AuraApp: App {
    var body: some Scene {
        WindowGroup {
            ReminderListView()
        }
    }
}
```

#### 4. NotificationServiceExtension
Create `ios/AuraNotificationService/NotificationService.swift`:
- Handle silent FCM messages in background
- Cancel notifications for dismissed reminders

#### 5. Firebase Integration
Create `ios/Aura/Services/FirebaseMessagingHandler.swift`:
- Register FCM token on first launch
- Sync token with backend

**File template provided in** `PLATFORM_IMPLEMENTATION.md`

### Phase 3: Backend Services (Firebase)

**Priority: MEDIUM** (Can work locally first)

#### 1. Firebase Cloud Functions
```javascript
// index.js
exports.broadcastReminderChange = functions.https.onCall(async (data, context) => {
  const { reminderId, operation, sourceDevice, targetDevices } = data;
  
  // Validate user is authenticated
  const uid = context.auth.uid;
  
  // Send FCM to target devices
  for (const deviceId of targetDevices) {
    await admin.messaging().send({
      token: deviceTokens[deviceId],
      data: {
        action: 'sync_reminder',
        reminderId,
        operation,
        sourceDevice,
        timestamp: new Date().toISOString()
      }
      // No notification field = silent push
    });
  }
});
```

#### 2. Device Registration Endpoint
```javascript
exports.registerDevice = functions.https.onCall(async (data, context) => {
  const { deviceId, fcmToken, platform } = data;
  const uid = context.auth.uid;
  
  // Store in Firestore
  await db.collection('users').doc(uid)
    .collection('devices').doc(deviceId)
    .set({ fcmToken, platform, lastActive: new Date() });
});
```

#### 3. Firebase Security Rules
```javascript
match /users/{userId} {
  match /devices/{deviceId} {
    allow read, write: if request.auth.uid == userId;
  }
  match /reminders/{reminderId} {
    allow read, write: if request.auth.uid == userId;
  }
}
```

### Phase 4: RevenueCat Integration

**Priority: MEDIUM** (Monetization)

#### 1. Android RevenueCat Setup
```kotlin
// In MainActivity
Purchases.configure(context, "REVENUECAT_API_KEY")

// When user purchases
Purchases.sharedInstance.restorePurchases { _, error in
    if let error = error {
        // Handle error
    }
}
```

#### 2. iOS RevenueCat Setup
```swift
Purchases.configure(withAPIKey: "REVENUECAT_API_KEY")
Purchases.shared.syncPurchases()
```

#### 3. Firebase UID Sync
Both platforms after Firebase Auth:
```kotlin
// Android
Purchases.sharedInstance.logIn(firebaseUid) { _, _, error in ... }

// iOS
Purchases.shared.logIn(firebaseUid) { _, _, error in ... }
```

---

## Development Workflow

### 1. Local Development (No Backend)

Start with **in-memory or local SQLite** for rapid iteration:

```kotlin
// Test data
val testReminder = Reminder(
    id = "test-1",
    title = "Buy groceries",
    dueAt = Instant.now().plus(Duration.days(1)),
    recurrenceRule = RRuleParser.parseRRule("FREQ=WEEKLY;BYDAY=MO,WE,FR"),
    deviceId = "local-device"
)
```

### 2. Testing Notifications

**Android**:
```bash
adb shell am broadcast -a com.aura.NOTIFICATION_ACTION \
  --es notificationId "test-123" \
  --es reminderId "reminder-456"
```

**iOS**:
```swift
// In Xcode, send test notification via simulator
UNUserNotificationCenter.current().add(request)
```

### 3. Cross-Device Testing

Run app on 2 Android devices (emulator + physical):
1. Create reminder on Device A
2. Dismiss on Device B
3. Device A should auto-cancel notification (via FCM)

---

## Key Files to Understand

| File | Purpose |
|------|---------|
| `Reminder.kt` | Data model with RRule support |
| `RRuleParser.kt` | RFC 5545 parsing logic |
| `ReminderRepository.kt` | Database interface (CRUD) |
| `ReminderUseCases.kt` | Business logic orchestration |
| `NotificationScheduler.kt` | Cross-platform notification logic |
| `FirebaseMessagingService.kt` | FCM interface + sync |
| `1.sqdelight` | Database schema |

---

## Testing the RFC 5545 RRule Engine

```kotlin
// In your tests or main
val ruleString = "FREQ=WEEKLY;BYDAY=MO,WE,FR;UNTIL=20240630T235959Z"
val baseTime = Instant.parse("2024-01-15T10:00:00Z")

val rule = RRuleParser.parseRRule(ruleString, baseTime)!!
val calculator = RRuleCalculator(rule)

val nextOccurrences = calculator.getNextOccurrences(from = baseTime, count = 5)
// Output: [2024-01-17T10:00:00Z, 2024-01-19T10:00:00Z, ...]
// (Monday, Wednesday, Friday)
```

---

## Common Tasks

### Adding a new Reminder field
1. Update `Reminder.kt` data class
2. Update `reminder` table in `1.sqdelight`
3. Update `ReminderRepository` interface
4. Update platform implementations

### Adding a new use case
1. Create file in `domain/usecase/`
2. Inject repositories + services
3. Implement orchestration logic
4. Add unit tests in `commonTest/`

### Adding a platform feature
1. Define interface in `domain/service/`
2. Implement on Android in `androidMain/`
3. Implement on iOS in `iosMain/`
4. Call from shared use cases

---

## Debugging Tips

### SQLDelight Queries
SQLDelight generates `.kt` files with type-safe queries:
```kotlin
database.reminderQueries.selectAll() // Returns Flow<List<...>>
database.reminderQueries.selectById(id) // Returns Flow<...?>
```

### Kotlin Coroutines
All database operations are suspending:
```kotlin
suspend fun upsertReminder(reminder: Reminder): Result<Unit> = runCatching {
    reminderRepository.upsertReminder(reminder).getOrThrow()
}
```

### Flow vs. StateFlow
- `Flow<List<Reminder>>` = cold, one-shot observables
- On Android, convert to `StateFlow` in ViewModel
- On iOS, convert to Combine `AnyPublisher`

---

## Next Steps Checklist

- [ ] Clone repo and verify KMP build
- [ ] Run shared unit tests (`./gradlew shared:test`)
- [ ] Implement Android `ReminderRepository`
- [ ] Implement Android notification scheduling
- [ ] Build first Android screen (reminder list)
- [ ] Implement iOS KMP bridge
- [ ] Build first iOS screen (reminder list)
- [ ] Integrate Firebase Auth (both platforms)
- [ ] Test FCM sync (two devices)
- [ ] Add RevenueCat (monetization)
- [ ] Polish UI + animations ("Stock+" design)
- [ ] Submit to App Store / Play Store

---

## Resources

- **RFC 5545**: https://tools.ietf.org/html/rfc5545
- **Kotlin Multiplatform**: https://kotlinlang.org/docs/multiplatform.html
- **SQLDelight**: https://cashapp.github.io/sqldelight/
- **Jetpack Compose**: https://developer.android.com/jetpack/compose
- **SwiftUI**: https://developer.apple.com/swiftui/
- **Android Notifications**: https://developer.android.com/develop/ui/views/notifications
- **iOS UserNotifications**: https://developer.apple.com/documentation/usernotifications
- **Firebase**: https://firebase.google.com/docs
- **RevenueCat**: https://www.revenuecat.com/docs

---

## Questions?

Refer to:
- `ARCHITECTURE.md` for design decisions
- `PLATFORM_IMPLEMENTATION.md` for code templates
- Test files in `commonTest/` for examples