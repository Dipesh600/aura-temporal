# Aura – Temporal Management System

A high-fidelity, cross-platform reminder system for iOS (SwiftUI) and Android (Jetpack Compose) prioritizing **Platform Coherence** and **Deep Interactivity**.

## Architecture Overview

### Tech Stack

- **Shared Logic**: Kotlin Multiplatform (KMP) with 100% business logic shared
- **Local Persistence**: SQLDelight with RFC 5545 RRule support
- **Notification Engine**: 
  - iOS: `UNTextInputNotificationAction` for custom snooze input
  - Android: `AlarmManager.setExactAndAllowWhileIdle` + `RemoteInput` for 100% reliability
- **Cross-Device Sync**: Firebase Cloud Messaging (FCM) silent pushes + data-only messages
- **Monetization**: RevenueCat for unified cross-platform subscription management
- **Design**: "Stock+" minimalist aesthetic with Material You (Android) + Glassmorphism (iOS)

### Project Structure

```
aura/
├── shared/                              # KMP shared module
│   ├── src/commonMain/kotlin/
│   │   ├── com/aura/domain/
│   │   │   ├── model/
│   │   │   │   └── Reminder.kt         # Core data model with RRule support
│   │   │   ├── usecase/
│   │   │   │   └── ReminderUseCases.kt # Business logic orchestration
│   │   │   ├── service/
│   │   │   │   └── NotificationScheduler.kt # Cross-platform notification logic
│   │   │   └── util/
│   │   │       └── RRuleParser.kt      # RFC 5545 parsing & calculation
│   │   └── com/aura/data/
│   │       ├── repository/
│   │       │   ├── ReminderRepository.kt
│   │       │   └── SyncRepository.kt
│   │       └── remote/
│   │           └── FirebaseMessagingService.kt
│   ├── src/commonMain/sqldelight/
│   │   └── databases/
│   │       └── 1.sqdelight              # Schema: reminders, notifications, sync_metadata
│   ├── src/androidMain/kotlin/          # Android implementations
│   ├── src/iosMain/kotlin/              # iOS implementations (KMP bridges)
│   └── build.gradle.kts
├── android/                             # Android app module (Jetpack Compose UI)
│   ├── src/main/
│   │   ├── kotlin/com/aura/
│   │   │   ├── MainActivity.kt
│   │   │   ├── ui/                      # Compose screens & components
│   │   │   ├── notification/            # Notification receivers & handlers
│   │   │   └── service/                 # Firebase & platform integrations
│   │   └── AndroidManifest.xml
│   └── build.gradle.kts
├── ios/                                 # iOS app (SwiftUI)
│   ├── Aura/
│   │   ├── AuraApp.swift
│   │   ├── Views/                       # SwiftUI screens
│   │   ├── ViewModels/
│   │   └── Services/                    # iOS-specific bridges to KMP
│   ├── AuraNotificationService/         # Notification extension
│   ├── Podfile
│   └── Aura.xcodeproj/
└── build.gradle.kts
```

## Core Models

### Reminder
The primary entity representing a temporal task. Includes:
- **RRule Support**: RFC 5545 compliant recurrence rules for complex patterns
  - `FREQ=DAILY;INTERVAL=3` → Every 3 days
  - `FREQ=WEEKLY;BYDAY=MO,WE,FR` → M/W/F recurring
  - `FREQ=CUSTOM_DAYS_AFTER_COMPLETION;INTERVAL=7` → 7 days after completion
- **NotificationSettings**: Granular control over notification timing and actions
- **Cross-Device Sync**: `deviceId`, `syncedAt`, and `syncStatus` for FCM coordination

### RecurrenceRule (RFC 5545)
Parsed from RRULE strings with support for:
- `FREQ` (HOURLY, DAILY, WEEKLY, MONTHLY, YEARLY)
- `INTERVAL` (every n periods)
- `COUNT` / `UNTIL` (termination conditions)
- `BYDAY`, `BYMONTHDAY`, `BYMONTH` (constraints)
- Custom `DAYS_AFTER_COMPLETION` type for task chaining

### NotificationInstance
Tracks individual notification sends/dismissals for audit and sync coordination.

## Key Features

### 1. Sam Beckman Snooze™
Users tap the notification and input custom duration directly:
- **iOS**: `UNTextInputNotificationAction` captures text in notification banner
- **Android**: `RemoteInput` in `Notification.Action` with dialog
- Duration stored and reused for future occurrences

### 2. Cross-Device Sync via FCM
When a task is dismissed on **Device A**:
1. Local SQLite delete + `SyncMetadata` record created
2. FCM data-only message broadcast to all other registered devices
3. Each device receives silent push, processes sync payload
4. Notification cancellation triggered locally without user interaction

Example FCM payload:
```json
{
  "action": "dismiss_notification",
  "reminderId": "uuid-123",
  "notificationId": "notif-456",
  "operation": "delete",
  "timestamp": "2024-01-15T10:30:00Z",
  "sourceDevice": "device-A"
}
```

### 3. RevenueCat Integration
- Single purchase unlocks "Pro" across both iOS and Android
- Firebase UID used as customer ID for cross-platform recognition
- Automatic entitlement sync when users switch devices

### 4. Notification Reliability

**Android**:
- `AlarmManager.setExactAndAllowWhileIdle()` ensures delivery even in Doze
- `WorkManager` fallback for API <31
- Custom `FirebaseMessagingService` for silent push handling

**iOS**:
- `UNUserNotificationCenter` with `contentIntent` custom actions
- `UNTextInputNotificationAction` for snooze reason capture
- Background app refresh for sync when device unlocks

### 5. Minimalist "Stock+" Design

**Android** (Jetpack Compose):
- Material You dynamic colors
- Card-based layout
- Smooth spring animations

**iOS** (SwiftUI):
- Glassmorphism (frosted glass surfaces)
- Liquid Glass smoothness: `f(t) = e^{-ζω_n t} cos(ω_d t + φ)`
- SF Symbols throughout

## Getting Started

### Prerequisites

- **macOS** with Xcode 15+ (for iOS builds)
- **Android Studio** with KMP plugin support
- **Kotlin** 1.9.22+
- **Java** 11+

### Setup

```bash
# Clone repo
git clone <repo-url>
cd aura

# Android
./gradlew android:build

# iOS (requires Podfile setup)
cd ios
pod install
open Aura.xcodeproj
```

### Database Setup

SQLDelight handles schema migrations automatically:
```bash
# Generate database code
./gradlew shared:generateAuraDatabase
```

## Implementation Roadmap

### Phase 1: Core Scaffolding ✅
- [x] KMP project structure
- [x] Reminder data model + RRule RFC 5545 support
- [x] SQLDelight schema + migrations
- [x] Repository & use case layers
- [x] Firebase/FCM interfaces

### Phase 2: Platform Implementations (In Progress)
- [ ] Android Jetpack Compose UI
- [ ] Android notification receivers + AlarmManager
- [ ] iOS SwiftUI UI
- [ ] iOS UNTextInputNotificationAction + snooze logic
- [ ] Firebase Auth integration

### Phase 3: Advanced Features
- [ ] RevenueCat integration
- [ ] Cross-device FCM sync
- [ ] RRule calculation engine refinement
- [ ] Offline-first sync queue

### Phase 4: Polish & Deployment
- [ ] Performance optimization (animation smoothness)
- [ ] Comprehensive testing (unit, integration, E2E)
- [ ] App Store / Play Store submission

## Testing

```bash
# Unit tests
./gradlew shared:test

# Android tests
./gradlew android:test

# iOS tests (Xcode)
Product > Test (⌘U)
```

## References

- **RFC 5545 (iCalendar)**: https://tools.ietf.org/html/rfc5545
- **Android Notifications**: https://developer.android.com/develop/ui/views/notifications
- **iOS UNTextInputNotificationAction**: https://developer.apple.com/documentation/usernotifications/untextinputnotificationaction
- **Kotlin Multiplatform**: https://kotlinlang.org/docs/multiplatform.html
- **SQLDelight**: https://cashapp.github.io/sqldelight/
- **Firebase Cloud Messaging**: https://firebase.google.com/docs/cloud-messaging
- **RevenueCat**: https://www.revenuecat.com/docs

## License

Proprietary – Aura 2024