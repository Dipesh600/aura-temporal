# Phase 3 Complete: Firebase Cloud Functions Backend

## Overview

Phase 3 implements the complete Firebase backend for the Aura Temporal Management System, providing:

- **User Authentication & Profile Management**
- **Reminder CRUD with Server-Side Validation**
- **Cross-Device Synchronization via FCM**
- **RevenueCat Subscription Webhooks**
- **Firestore Security Rules & Indexes**

## Files Created

### Cloud Functions (`/functions/src/handlers/`)

| File | Functions | Description |
|------|-----------|-------------|
| `auth.ts` | 7 | User lifecycle, profile management, GDPR export |
| `reminders.ts` | 10 | CRUD, Sam Beckman Snooze, categories |
| `webhooks.ts` | 3 | RevenueCat subscription management |
| `device.ts` | 4 | FCM device registration (existing) |
| `sync.ts` | 3 | Cross-device broadcast (existing) |
| `notifications.ts` | 5 | Push notification scheduling (existing) |

### Configuration Files

| File | Purpose |
|------|---------|
| `firestore.rules` | Security rules with user data isolation |
| `firestore.indexes.json` | 13 composite indexes for queries |
| `firebase.json` | Project configuration + emulators |
| `storage.rules` | Storage security for attachments |

## API Reference

### Authentication (`auth.ts`)

```typescript
// Triggered automatically on Firebase Auth events
onUserCreated(user)           // Creates user profile
onUserDeleted(user)           // Cleans up all user data

// Callable functions
getUserProfile()              // Get current user's profile
updateUserSettings({ settings }) // Update app settings
updateUserProfile({ displayName, photoURL })
recordLogin()                 // Record login activity
exportUserData()              // GDPR data export
```

### Reminders (`reminders.ts`)

```typescript
// CRUD Operations
createReminder({
  title: string,
  notes?: string,
  dueAt: string,              // ISO 8601
  priority?: 'low' | 'normal' | 'urgent',
  recurrenceRule?: string,    // RFC 5545 RRULE
  categoryId?: string,
  tags?: string[],
  location?: ReminderLocation,
  deviceId?: string
})

updateReminder({ reminderId, updates, deviceId })
deleteReminder({ reminderId, permanent?: boolean })
getReminder({ reminderId })
getReminders({ 
  includeCompleted?: boolean,
  includeArchived?: boolean,
  categoryId?: string,
  limit?: number,
  startAfter?: string 
})

// Actions
completeReminder({ reminderId, deviceId })
snoozeReminder({ 
  reminderId, 
  durationMinutes?: number,
  customInput?: string,       // Sam Beckman Snooze: "2h", "30m", "1d"
  deviceId?: string 
})

// Categories
createCategory({ name, color, icon? })
getCategories()
deleteCategory({ categoryId })
```

### Subscription Limits

| Feature | Free | Pro | Team |
|---------|------|-----|------|
| Max Reminders | 50 | 1,000 | 10,000 |
| Max Categories | 5 | 50 | 500 |
| Location Reminders | No | Yes | Yes |
| Recurring (RRULE) | No | Yes | Yes |
| Device Sync | 2 | 10 | 50 |

### Webhooks (`webhooks.ts`)

```typescript
// HTTP endpoint for RevenueCat
POST /revenueCatWebhook

// Callable function
verifySubscription()          // Validate subscription status
getSubscriptionFeatures()     // Get current tier features
```

#### Handled RevenueCat Events

- `INITIAL_PURCHASE` - New subscription
- `RENEWAL` - Subscription renewed
- `CANCELLATION` - User cancelled
- `EXPIRATION` - Subscription expired
- `BILLING_ISSUE` - Payment failed
- `PRODUCT_CHANGE` - Upgrade/downgrade
- `TRANSFER` - Subscription transferred
- `SUBSCRIPTION_PAUSED` - Play Store pause

## Firestore Data Model

```
/users/{userId}
  ├── id: string
  ├── email: string
  ├── displayName: string
  ├── photoURL: string
  ├── createdAt: Timestamp
  ├── updatedAt: Timestamp
  ├── lastLoginAt: Timestamp
  ├── settings: {
  │     timezone: string
  │     defaultReminderPriority: string
  │     defaultSnoozeDuration: number
  │     notificationsEnabled: boolean
  │     quietHoursEnabled: boolean
  │     quietHoursStart: string
  │     quietHoursEnd: string
  │     weekStartDay: number
  │   }
  ├── subscription: {
  │     tier: 'free' | 'pro' | 'team'
  │     isActive: boolean
  │     expiresAt: Timestamp
  │     revenueCatId: string
  │   }
  │
  ├── /devices/{deviceId}
  │     ├── id, fcmToken, platform, osVersion
  │     ├── isActive, lastActiveAt
  │
  ├── /reminders/{reminderId}
  │     ├── id, title, notes, dueAt, priority
  │     ├── recurrenceRule, categoryId, tags
  │     ├── location, isCompleted, completedAt
  │     ├── isArchived, isSnoozed, snoozedUntil
  │     ├── snoozeCount, createdAt, updatedAt
  │
  ├── /categories/{categoryId}
  │     ├── id, name, color, icon, sortOrder
  │
  ├── /scheduledNotifications/{notificationId}
  │     ├── id, reminderId, title, body
  │     ├── scheduledAt, sent, cancelled
  │
  └── /syncEvents/{eventId}
        ├── reminderId, operation, timestamp

/webhookEvents/{eventId}
  ├── source, eventId, eventType, userId
  ├── rawEvent, receivedAt
```

## Security Rules Summary

1. **User Isolation**: Each user can only access their own data
2. **Field Protection**: Subscription cannot be modified by client
3. **Input Validation**: Title length, priority values validated
4. **Subcollection Control**: Devices/notifications managed by functions only
5. **Admin-Only Collections**: webhookEvents inaccessible to clients

## Deployment

```bash
# Install dependencies
cd functions && npm install

# Set RevenueCat webhook secret
firebase functions:config:set revenuecat.webhook_secret="your-secret"

# Deploy everything
firebase deploy

# Deploy only functions
firebase deploy --only functions

# Deploy only rules
firebase deploy --only firestore:rules

# Run emulators for local development
firebase emulators:start
```

## Environment Configuration

```bash
# Set config values
firebase functions:config:set revenuecat.webhook_secret="whsec_..."

# View current config
firebase functions:config:get
```

## Sam Beckman Snooze Parsing

The backend supports natural language snooze durations:

| Input | Duration |
|-------|----------|
| `30` | 30 minutes |
| `30m` | 30 minutes |
| `2h` | 2 hours |
| `2 hours` | 2 hours |
| `1d` | 1 day |
| `1 day` | 1 day |

Maximum snooze: 7 days

## Cross-Device Sync Flow

```
[Device A] ─── snoozeReminder() ───> [Cloud Function]
                                           │
                   ┌───────────────────────┴───────────────────────┐
                   │                                               │
                   v                                               v
            [Update Firestore]                      [broadcastReminderChange()]
                                                           │
                                    ┌──────────────────────┴──────────────────────┐
                                    │                                             │
                                    v                                             v
                            [Device B FCM]                                [Device C FCM]
                                    │                                             │
                                    v                                             v
                         [Update Local SQLite]                        [Update Local JSON]
```

## Total Lines of Code

| Component | Lines |
|-----------|-------|
| auth.ts | ~350 |
| reminders.ts | ~650 |
| webhooks.ts | ~450 |
| firestore.rules | ~130 |
| firestore.indexes.json | ~100 |
| firebase.json | ~60 |
| storage.rules | ~50 |
| **Phase 3 Total** | **~1,790** |

## Cumulative Project Statistics

| Phase | Description | Lines |
|-------|-------------|-------|
| Phase 1 | Android + KMP Shared | ~3,500 |
| Phase 2 | iOS SwiftUI | ~3,700 |
| Phase 3 | Firebase Backend | ~1,790 |
| **Total** | | **~9,000** |

## Next Steps

1. **Testing**: Write unit tests for Cloud Functions
2. **Rate Limiting**: Add Firebase App Check for abuse prevention
3. **Analytics**: Integrate Firebase Analytics events
4. **Crash Reporting**: Add Crashlytics to mobile apps
5. **CI/CD**: Set up GitHub Actions for deployment

## RevenueCat Setup

1. Create RevenueCat account at https://www.revenuecat.com
2. Add iOS and Android apps
3. Configure products: `com.aura.pro.monthly`, `com.aura.pro.yearly`, etc.
4. Set webhook URL: `https://<region>-<project>.cloudfunctions.net/revenueCatWebhook`
5. Copy webhook secret to Firebase config

---

**Phase 3 Status: COMPLETE**

All backend functionality is implemented and ready for deployment.