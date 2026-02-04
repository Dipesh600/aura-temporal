# Phase 4 Complete: RevenueCat Integration

## Overview

Phase 4 implements cross-platform subscription management using RevenueCat for both iOS and Android, with seamless integration to the Firebase backend webhook system from Phase 3.

## Architecture

```
┌─────────────────┐     ┌─────────────────┐
│   iOS App       │     │  Android App    │
│  (SwiftUI)      │     │  (Compose)      │
└────────┬────────┘     └────────┬────────┘
         │                       │
         │  RevenueCat SDK       │  RevenueCat SDK
         │                       │
         v                       v
┌─────────────────────────────────────────┐
│           RevenueCat Dashboard          │
│  (Products, Entitlements, Offerings)    │
└────────────────────┬────────────────────┘
                     │ Webhooks
                     v
┌─────────────────────────────────────────┐
│     Firebase Cloud Functions            │
│  (revenueCatWebhook handler)            │
└────────────────────┬────────────────────┘
                     │
                     v
┌─────────────────────────────────────────┐
│           Firestore                     │
│  (users/{uid}/subscription)             │
└─────────────────────────────────────────┘
```

## Files Created

### Shared Module

| File | Description |
|------|-------------|
| `shared/src/commonMain/kotlin/com/aura/domain/model/Subscription.kt` | Subscription models, tiers, feature limits |

### Android (`/android/src/main/kotlin/com/aura/`)

| File | Lines | Description |
|------|-------|-------------|
| `AuraApplication.kt` | ~90 | Application class with RevenueCat init |
| `billing/RevenueCatManager.kt` | ~350 | RevenueCat SDK wrapper |
| `ui/screens/PaywallScreen.kt` | ~450 | Material 3 paywall UI |
| `ui/viewmodel/SubscriptionViewModel.kt` | ~180 | Subscription state management |

### iOS (`/ios/Aura/`)

| File | Lines | Description |
|------|-------|-------------|
| `Services/RevenueCatManager.swift` | ~350 | RevenueCat SDK wrapper |
| `Views/PaywallView.swift` | ~350 | SwiftUI paywall with Glassmorphism |
| `ViewModels/SubscriptionViewModel.swift` | ~200 | Subscription state + UI components |

### Configuration Updates

| File | Changes |
|------|---------|
| `android/src/main/AndroidManifest.xml` | Added billing permission, Application class |
| `ios/Podfile` | Updated RevenueCat to v5.0 |

## Subscription Tiers

| Tier | Max Reminders | Max Categories | Devices | Location | Recurring | Team |
|------|---------------|----------------|---------|----------|-----------|------|
| Free | 50 | 5 | 2 | No | No | No |
| Pro | 1,000 | 50 | 10 | Yes | Yes | No |
| Team | 10,000 | 500 | 50 | Yes | Yes | Yes |

## Product IDs

| Product | ID |
|---------|-----|
| Pro Monthly | `com.aura.pro.monthly` |
| Pro Yearly | `com.aura.pro.yearly` |
| Team Monthly | `com.aura.team.monthly` |
| Team Yearly | `com.aura.team.yearly` |

## Entitlements

| Entitlement | Description |
|-------------|-------------|
| `pro` | Unlocks Pro tier features |
| `team` | Unlocks Team tier features (includes Pro) |

## API Reference

### RevenueCatManager (Android/iOS)

```kotlin
// Kotlin
class RevenueCatManager {
    val subscriptionStatus: StateFlow<SubscriptionStatus>
    val offerings: StateFlow<SubscriptionOffering?>
    val isLoading: StateFlow<Boolean>
    
    fun configure(application: Application, userId: String?)
    suspend fun login(userId: String): Result<SubscriptionStatus>
    suspend fun logout(): Result<Unit>
    suspend fun fetchOfferings(): Result<SubscriptionOffering>
    suspend fun purchase(activity: Activity, productId: String): Result<SubscriptionStatus>
    suspend fun restorePurchases(): Result<SubscriptionStatus>
    fun hasFeature(feature: Feature): Boolean
    fun getFeatureLimits(): FeatureLimits
}
```

```swift
// Swift
@MainActor
final class RevenueCatManager: ObservableObject {
    @Published var subscriptionStatus: SubscriptionStatus
    @Published var offerings: SubscriptionOffering?
    @Published var isLoading: Bool
    
    func configure(userId: String?)
    func login(userId: String) async throws -> SubscriptionStatus
    func logout() async throws
    func fetchOfferings() async throws -> SubscriptionOffering
    func purchase(product: SubscriptionProduct) async throws -> SubscriptionStatus
    func restorePurchases() async throws -> SubscriptionStatus
    func hasFeature(_ feature: Feature) -> Bool
    func getFeatureLimits() -> FeatureLimits
}
```

### SubscriptionViewModel (Android/iOS)

```kotlin
// Kotlin
class SubscriptionViewModel : ViewModel() {
    val subscriptionStatus: StateFlow<SubscriptionStatus>
    val showPaywall: StateFlow<Boolean>
    val showUpgradePrompt: StateFlow<Boolean>
    
    fun loginUser(userId: String)
    fun checkFeatureAccess(feature: Feature): Boolean
    fun purchase(activity: Activity, productId: String)
    fun restorePurchases()
    fun getRemainingReminders(currentCount: Int): Int
    fun isNearReminderLimit(currentCount: Int): Boolean
}
```

## Usage Examples

### Android - Show Paywall

```kotlin
@Composable
fun MyScreen(subscriptionViewModel: SubscriptionViewModel) {
    val showPaywall by subscriptionViewModel.showPaywall.collectAsState()
    
    Button(onClick = { subscriptionViewModel.showPaywall() }) {
        Text("Upgrade to Pro")
    }
    
    if (showPaywall) {
        PaywallScreen(
            onDismiss = { subscriptionViewModel.hidePaywall() },
            onPurchaseComplete = { /* Handle success */ }
        )
    }
}
```

### Android - Check Feature Access

```kotlin
fun onLocationReminderClicked() {
    if (subscriptionViewModel.checkFeatureAccess(Feature.LOCATION_REMINDERS)) {
        // Show location picker
    }
    // If false, upgrade prompt is automatically shown
}
```

### iOS - Show Paywall

```swift
struct MyView: View {
    @StateObject var subscriptionVM = SubscriptionViewModel()
    
    var body: some View {
        Button("Upgrade to Pro") {
            subscriptionVM.showPaywall = true
        }
        .sheet(isPresented: $subscriptionVM.showPaywall) {
            PaywallView {
                // Handle purchase complete
            }
        }
    }
}
```

### iOS - Check Feature Access

```swift
func onLocationReminderTapped() {
    guard subscriptionVM.checkFeatureAccess(.locationReminders) else {
        // Upgrade prompt is shown automatically
        return
    }
    // Show location picker
}
```

## RevenueCat Dashboard Setup

### 1. Create Products in App Store Connect / Google Play Console

```
Pro Monthly:  com.aura.pro.monthly   ($4.99/month)
Pro Yearly:   com.aura.pro.yearly    ($39.99/year, ~$3.33/month)
Team Monthly: com.aura.team.monthly  ($9.99/month)
Team Yearly:  com.aura.team.yearly   ($79.99/year, ~$6.67/month)
```

### 2. Configure RevenueCat

1. Create app in RevenueCat dashboard
2. Add products under Products tab
3. Create entitlements: `pro`, `team`
4. Create offering with all packages
5. Configure webhook URL:
   ```
   https://<region>-<project>.cloudfunctions.net/revenueCatWebhook
   ```
6. Copy webhook secret to Firebase config:
   ```bash
   firebase functions:config:set revenuecat.webhook_secret="whsec_..."
   ```

### 3. Add API Keys

**Android** (`RevenueCatManager.kt`):
```kotlin
private const val REVENUECAT_API_KEY = "your_android_api_key"
```

**iOS** (`RevenueCatManager.swift`):
```swift
private static let revenueCatAPIKey = "your_ios_api_key"
```

## Paywall Features

### Android (Material 3)
- Tier selector (Pro/Team tabs)
- Feature list with checkmarks
- Plan cards with pricing
- Free trial badge
- Savings percentage for yearly
- Loading overlay
- Legal text with links

### iOS (Glassmorphism)
- Gradient background
- Ultra-thin material cards
- Animated selection states
- SwiftUI native components
- Haptic feedback ready

## Flow: User Upgrades to Pro

```
1. User taps "Upgrade" or tries Pro feature
                    │
2. PaywallView/PaywallScreen shown
                    │
3. User selects plan and taps "Subscribe"
                    │
4. RevenueCat SDK → App Store / Play Store
                    │
5. User completes purchase
                    │
6. RevenueCat SDK returns CustomerInfo
                    │
7. App updates local SubscriptionStatus
                    │
8. RevenueCat sends webhook to Firebase
                    │
9. Cloud Function updates Firestore
                    │
10. User has Pro access on all devices
```

## Testing

### Sandbox Testing (iOS)
1. Create sandbox tester in App Store Connect
2. Sign out of App Store on device
3. Sign in with sandbox account
4. Purchases are free and renew quickly

### Testing (Android)
1. Add license testers in Play Console
2. Use test card numbers in Play Store
3. Subscriptions can be cancelled immediately

### RevenueCat Debugger
```kotlin
// Android
Purchases.logLevel = LogLevel.DEBUG
```

```swift
// iOS
Purchases.logLevel = .debug
```

## Total Lines of Code

| Component | Lines |
|-----------|-------|
| Subscription.kt (shared) | ~120 |
| AuraApplication.kt | ~90 |
| RevenueCatManager.kt (Android) | ~350 |
| PaywallScreen.kt | ~450 |
| SubscriptionViewModel.kt (Android) | ~180 |
| RevenueCatManager.swift (iOS) | ~350 |
| PaywallView.swift | ~350 |
| SubscriptionViewModel.swift (iOS) | ~200 |
| **Phase 4 Total** | **~2,090** |

## Cumulative Project Statistics

| Phase | Description | Lines |
|-------|-------------|-------|
| Phase 1 | Android + KMP Shared | ~3,500 |
| Phase 2 | iOS SwiftUI | ~3,700 |
| Phase 3 | Firebase Backend | ~1,790 |
| Phase 4 | RevenueCat Integration | ~2,090 |
| **Total** | | **~11,080** |

## Next Steps

1. **A/B Testing**: Use RevenueCat's Experiments for paywall optimization
2. **Promotional Offers**: Implement offer codes and promotional subscriptions
3. **Analytics**: Track conversion funnel with RevenueCat analytics
4. **Customer Portal**: Add subscription management (cancel, change plan)
5. **Promo Codes**: Implement promotional offer redemption

---

**Phase 4 Status: COMPLETE**

Cross-platform subscription management is fully implemented with RevenueCat.