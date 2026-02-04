# Aura Architecture Document

## Overview

Aura is a **Kotlin Multiplatform (KMP)** reminder system with 100% shared business logic across iOS and Android. The architecture prioritizes **clean separation of concerns**, **testability**, and **platform-specific optimizations** where necessary.

## Architecture Layers

### 1. Domain Layer (Shared)
**Location**: `shared/src/commonMain/kotlin/com/aura/domain/`

Contains pure business logic with **zero platform dependencies**.

#### Models
- `Reminder.kt`: Core data class with RFC 5545 RRule support
- `NotificationSettings`: Per-reminder notification configuration
- `NotificationInstance`: Audit trail for individual notification events
- `RecurrenceRule`: RFC 5545 RRULE representation

#### Use Cases
Classes in `usecase/` orchestrate domain logic:
- `CreateReminderUseCase`: New reminder creation with validation
- `CompleteReminderUseCase`: Completion + auto-recurrence scheduling
- `SnoozeReminderUseCase`: "Sam Beckman Snooze" feature
- `GetUpcomingRemindersUseCase`: Active reminder retrieval
- `SyncReminderChangeUseCase`: Cross-device broadcast
- `GetNextOccurrencesUseCase`: RRule calculation

#### Services
- `NotificationScheduler`: Abstract interface for platform-specific notification scheduling
- `RRuleParser` + `RRuleCalculator`: RFC 5545 parsing and occurrence calculation

### 2. Data Layer (Shared + Platform-Specific)
**Location**: `shared/src/commonMain/kotlin/com/aura/data/`

#### Repositories (Interfaces)
```kotlin
interface ReminderRepository {
    suspend fun upsertReminder(reminder: Reminder): Result<Unit>
    suspend fun getReminderById(id: String): Result<Reminder?>
    fun getAllReminders(): Flow<List<Reminder>>
    // ... 10+ CRUD methods
}

interface SyncRepository {
    suspend fun registerDevice(...): Result<Unit>
    suspend fun markSynced(...): Result<Unit>
    fun getPendingSyncItems(): Flow<List<SyncItem>>
}
```

These interfaces are **implemented separately on Android and iOS** to leverage platform-specific database drivers.

#### Remote Services
- `FirebaseMessagingService`: FCM token + message listening (both platforms)
- `FirebaseAuthService`: Cross-platform auth
- `RevenueCatService`: Subscription management
- `CrossDeviceSyncService`: FCM broadcast orchestration

### 3. Presentation Layer (Platform-Specific)

#### Android
**Technology**: Jetpack Compose
**Location**: `android/src/main/kotlin/com/aura/`

- `ui/`: Composable screens
- `viewmodel/`: AndroidViewModel + StateFlow for reactive state
- `service/`: Firebase & AlarmManager implementations
- `notification/`: BroadcastReceiver for notification actions

#### iOS
**Technology**: SwiftUI
**Location**: `ios/Aura/`

- `Views/`: SwiftUI screens
- `ViewModels/`: Observable state management
- `Services/`: KMP bridge implementations
- `AuraNotificationService/`: UNNotificationServiceExtension for notification handling

## Data Flow

### Creating a Reminder

```
UI (Android/iOS)
    ↓
CreateReminderUseCase
    ↓
ReminderRepository.upsertReminder()
    ↓
SQLDelight INSERT
    ↓
NotificationScheduler.scheduleNotifications()
    ↓
PlatformNotificationManager (Android AlarmManager / iOS UNUserNotificationCenter)
```

### Handling Notification Snooze

```
Notification UI (Android RemoteInput / iOS UNTextInputNotificationAction)
    ↓
Custom snooze duration text input
    ↓
PlatformNotificationManager.handleNotificationAction()
    ↓
SnoozeReminderUseCase
    ↓
Update reminder.dueAt
    ↓
Reschedule notification
```

### Cross-Device Sync (Dismissal)

```
User dismisses reminder on Device A
    ↓
ReminderRepository.deleteReminder(id)
    ↓
SyncRepository.markSynced("reminder", id, [])
    ↓
CrossDeviceSyncService.broadcastReminderChange()
    ↓
Firebase Admin SDK (server)
    ↓
Send data-only FCM message to Device B, C, D
    ↓
Device B/C/D: FirebaseMessagingService.observeIncomingMessages()
    ↓
ReminderRepository.deleteReminder(id) (local)
    ↓
PlatformNotificationManager.cancelNotification(id)
```

## Database Schema

### Entities

#### `reminder`
```sql
CREATE TABLE reminder (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT,
    created_at INTEGER NOT NULL,        -- Instant as epoch ms
    due_at INTEGER NOT NULL,
    completed_at INTEGER,
    priority TEXT NOT NULL,              -- LOW, NORMAL, HIGH, URGENT
    recurrence_rule_json TEXT,           -- Serialized RecurrenceRule
    notification_settings_json TEXT,     -- Serialized settings
    tags TEXT,
    device_id TEXT NOT NULL,
    synced_at INTEGER,
    is_archived INTEGER,
    is_pinned INTEGER,
    custom_snooze_duration INTEGER,
    updated_at INTEGER NOT NULL
);
```

#### `notification_instance`
Audit trail for individual notification sends/dismissals.
```sql
CREATE TABLE notification_instance (
    id TEXT PRIMARY KEY,
    reminder_id TEXT NOT NULL,
    scheduled_at INTEGER NOT NULL,
    sent_at INTEGER,
    dismissed_at INTEGER,
    snoozed_at INTEGER,
    snooze_duration INTEGER,
    snooze_reason TEXT,                  -- Custom input from user
    device_id TEXT NOT NULL,
    FOREIGN KEY (reminder_id) REFERENCES reminder(id)
);
```

#### `sync_metadata`
Tracks pending/completed sync operations for FCM broadcast.
```sql
CREATE TABLE sync_metadata (
    id TEXT PRIMARY KEY,
    entity_type TEXT NOT NULL,           -- "reminder", "notification"
    entity_id TEXT NOT NULL,
    operation TEXT NOT NULL,             -- "create", "update", "delete"
    synced_at INTEGER NOT NULL,
    synced_to_devices TEXT,              -- Comma-separated device IDs
    sync_status TEXT NOT NULL            -- "pending", "synced", "failed"
);
```

#### `device_registration`
Register all devices for FCM targeting.
```sql
CREATE TABLE device_registration (
    id TEXT PRIMARY KEY,
    device_name TEXT NOT NULL,
    fcm_token TEXT NOT NULL,
    platform TEXT NOT NULL,              -- "ios", "android"
    registered_at INTEGER NOT NULL,
    last_active_at INTEGER NOT NULL,
    is_active INTEGER NOT NULL DEFAULT 1
);
```

## RFC 5545 RRule Support

### Parsing Examples

```kotlin
// Simple daily
"FREQ=DAILY;INTERVAL=1"

// Weekly on specific days
"FREQ=WEEKLY;BYDAY=MO,WE,FR"

// Monthly, up to 10 occurrences
"FREQ=MONTHLY;COUNT=10"

// Until a specific date
"FREQ=DAILY;UNTIL=20240331T235959Z"

// Custom: 7 days after completion
"FREQ=CUSTOM_DAYS_AFTER_COMPLETION;INTERVAL=7"
```

### Calculation Flow

```kotlin
val rule = RRuleParser.parseRRule(ruleString, startInstant)
val calculator = RRuleCalculator(rule)
val nextFive = calculator.getNextOccurrences(from = now, count = 5)
```

The `RRuleCalculator` respects:
- `INTERVAL` (advance by n periods)
- `BYDAY` (filter by day of week)
- `BYMONTHDAY` (filter by date)
- `BYMONTH` (filter by month)
- `COUNT` / `UNTIL` (termination)

## Notification Strategy

### iOS
- **Trigger**: `UNCalendarNotificationTrigger` (scheduled time)
- **Actions**: 
  - `UNTextInputNotificationAction` (snooze with custom input)
  - `UNNotificationAction` (dismiss, complete, snooze)
- **Delivery**: UNUserNotificationCenter + NotificationServiceExtension

### Android
- **Trigger**: `AlarmManager.setExactAndAllowWhileIdle()`
- **Reliability**: WorkManager fallback for API <31
- **Actions**: 
  - RemoteInput (custom snooze duration)
  - Notification.Action (dismiss, complete)
- **Delivery**: Custom BroadcastReceiver → PendingIntent chain

## Cross-Device Sync (FCM)

### Silent Data Payload
```json
{
  "action": "dismiss_notification",
  "reminderId": "uuid",
  "notificationId": "notif-id",
  "operation": "delete",
  "timestamp": "2024-01-15T10:30:00Z",
  "sourceDevice": "device-a"
}
```

**Why data-only?** Silent pushes wake background services without user notifications, preventing notification spam.

### Flow
1. **Device A** dismisses reminder → delete from local SQLite
2. **Device A** broadcasts via `CrossDeviceSyncService.broadcastReminderChange()`
3. **Backend** (Firebase Cloud Functions) receives payload, validates auth, sends FCM to other devices
4. **Device B/C/D** receive silent message → parse payload → local database update
5. **Device B/C/D** cancel notification if pending

## Dependency Injection

Repositories and services are injected via constructor:

```kotlin
class CreateReminderUseCase(
    private val reminderRepository: ReminderRepository,
    private val syncRepository: SyncRepository,
    private val deviceId: String
)
```

Implementations are created at app startup:

**Android**:
```kotlin
// In Application class
val reminderRepo = AndroidReminderRepository(database)
val syncRepo = AndroidSyncRepository(database)
val createReminder = CreateReminderUseCase(reminderRepo, syncRepo, deviceId)
```

**iOS**:
```swift
// In SceneDelegate
let reminderRepo = IosReminderRepository(database)
let createReminder = CreateReminderUseCase(...)
```

## Error Handling

All use cases and repositories return `Result<T>`:

```kotlin
suspend fun upsertReminder(reminder: Reminder): Result<Unit> = runCatching {
    // Logic that might throw
    database.insert(reminder)
}
```

Callers unwrap with `getOrThrow()` or handle failures:

```kotlin
reminderRepository.upsertReminder(reminder)
    .onSuccess { /* update UI */ }
    .onFailure { /* show error dialog */ }
```

## Testing Strategy

### Unit Tests
- Domain models (serialization, recurrence calculation)
- Use cases (business logic orchestration)
- RRule parsing (RFC 5545 compliance)

**Location**: `shared/src/commonTest/kotlin/`

### Integration Tests
- Database schema + migrations
- Repository layer (read/write fidelity)

**Platform-specific**: `android/src/test`, `ios/AuraTests`

### E2E Tests
- Full reminder lifecycle (create → schedule → complete)
- Cross-device sync (notification dismissal broadcast)
- Notification action handling

## Performance Considerations

### Database
- Indexed on `due_at`, `device_id`, `is_archived` for fast queries
- SQLDelight generates optimized code (no reflection)

### Notifications
- Batched reminder queries (avoid individual SELECT per reminder)
- Lazy notification instance creation (only when needed)

### Sync
- Debounce sync metadata updates (batch writes)
- Only sync changes (delta sync, not full resync)

## Security

### Authentication
- Firebase Auth for user identity
- UID shared across platforms via RevenueCat

### Data
- SQLDelight encryption on Android (via SQLCipher)
- iOS: Keychain for sensitive tokens
- FCM payloads validated on backend (not trusted client-side)

### API
- Firebase Security Rules protect cloud data
- Device registration checked before sync

## Extending the System

### Adding a New Recurrence Type
1. Add enum variant to `RecurrenceFrequency`
2. Update `RRuleParser.parseFrequency()`
3. Update `RRuleCalculator.advanceByFrequency()`
4. Add unit test

### Adding Platform-Specific Notification Feature
1. Define interface in `NotificationScheduler`
2. Implement on Android (AlarmManager)
3. Implement on iOS (UNUserNotificationCenter)
4. Integrate into `DefaultNotificationScheduler`

### Adding Cloud Sync
1. Implement `FirebaseMessagingService` on both platforms
2. Hook into `CrossDeviceSyncService`
3. Add Cloud Functions for server-side validation
4. Test with multiple devices

## References

- **iCalendar RFC 5545**: https://tools.ietf.org/html/rfc5545
- **Android AlarmManager**: https://developer.android.com/training/scheduling/alarms
- **iOS UNUserNotificationCenter**: https://developer.apple.com/documentation/usernotifications
- **Kotlin Multiplatform**: https://kotlinlang.org/docs/multiplatform.html
- **SQLDelight**: https://cashapp.github.io/sqldelight/
- **Firebase Cloud Messaging**: https://firebase.google.com/docs/cloud-messaging