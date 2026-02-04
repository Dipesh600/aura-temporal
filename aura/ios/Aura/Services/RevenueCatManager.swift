import Foundation
import Combine
import RevenueCat

/// Subscription tier levels matching backend.
enum SubscriptionTier: String, Codable {
    case free = "free"
    case pro = "pro"
    case team = "team"
}

/// Billing period for subscriptions.
enum BillingPeriod: String, Codable {
    case monthly = "monthly"
    case yearly = "yearly"
    case lifetime = "lifetime"
}

/// Subscription status for a user.
struct SubscriptionStatus: Equatable {
    let tier: SubscriptionTier
    let isActive: Bool
    let expiresAt: Date?
    let hasBillingIssue: Bool
    let willRenew: Bool
    let productId: String?
    
    var isPro: Bool {
        isActive && (tier == .pro || tier == .team)
    }
    
    var isTeam: Bool {
        isActive && tier == .team
    }
    
    static let free = SubscriptionStatus(
        tier: .free,
        isActive: false,
        expiresAt: nil,
        hasBillingIssue: false,
        willRenew: false,
        productId: nil
    )
}

/// Subscription product offering.
struct SubscriptionProduct: Identifiable {
    let id: String
    let title: String
    let description: String
    let price: String
    let pricePerMonth: String
    let billingPeriod: BillingPeriod
    let tier: SubscriptionTier
    let hasFreeTrial: Bool
    let freeTrialDays: Int
    let package: Package?
}

/// Subscription offering with available products.
struct SubscriptionOffering {
    let id: String
    let products: [SubscriptionProduct]
}

/// Feature limits based on subscription tier.
struct FeatureLimits {
    let maxReminders: Int
    let maxCategories: Int
    let maxDevices: Int
    let allowLocationReminders: Bool
    let allowRecurringReminders: Bool
    let allowCustomSnooze: Bool
    let allowTeamSharing: Bool
    
    static func forTier(_ tier: SubscriptionTier) -> FeatureLimits {
        switch tier {
        case .free:
            return FeatureLimits(
                maxReminders: 50,
                maxCategories: 5,
                maxDevices: 2,
                allowLocationReminders: false,
                allowRecurringReminders: false,
                allowCustomSnooze: false,
                allowTeamSharing: false
            )
        case .pro:
            return FeatureLimits(
                maxReminders: 1000,
                maxCategories: 50,
                maxDevices: 10,
                allowLocationReminders: true,
                allowRecurringReminders: true,
                allowCustomSnooze: true,
                allowTeamSharing: false
            )
        case .team:
            return FeatureLimits(
                maxReminders: 10000,
                maxCategories: 500,
                maxDevices: 50,
                allowLocationReminders: true,
                allowRecurringReminders: true,
                allowCustomSnooze: true,
                allowTeamSharing: true
            )
        }
    }
}

/// Available premium features.
enum Feature {
    case locationReminders
    case recurringReminders
    case customSnooze
    case teamSharing
    case unlimitedReminders
}

/// Product identifiers for RevenueCat.
enum ProductIds {
    static let proMonthly = "com.aura.pro.monthly"
    static let proYearly = "com.aura.pro.yearly"
    static let teamMonthly = "com.aura.team.monthly"
    static let teamYearly = "com.aura.team.yearly"
    
    static let allProducts = [proMonthly, proYearly, teamMonthly, teamYearly]
    
    static func tierForProduct(_ productId: String) -> SubscriptionTier {
        switch productId {
        case proMonthly, proYearly:
            return .pro
        case teamMonthly, teamYearly:
            return .team
        default:
            return .free
        }
    }
}

/// Entitlement identifiers for RevenueCat.
enum EntitlementIds {
    static let pro = "pro"
    static let team = "team"
}

/// RevenueCat manager for iOS.
/// Handles subscription purchases, restoration, and entitlement checking.
@MainActor
final class RevenueCatManager: NSObject, ObservableObject {
    
    // MARK: - Singleton
    
    static let shared = RevenueCatManager()
    
    // MARK: - Published Properties
    
    @Published private(set) var subscriptionStatus: SubscriptionStatus = .free
    @Published private(set) var offerings: SubscriptionOffering?
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var error: String?
    
    // MARK: - Private Properties
    
    // TODO: Replace with your RevenueCat API key from dashboard
    private static let revenueCatAPIKey = "your_revenuecat_ios_api_key"
    private var isConfigured = false
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Initialization
    
    private override init() {
        super.init()
    }
    
    // MARK: - Configuration
    
    /// Initialize RevenueCat SDK.
    /// Call this in AppDelegate or App.init()
    func configure(userId: String? = nil) {
        guard !isConfigured else {
            print("[RevenueCat] Already configured")
            return
        }
        
        #if DEBUG
        Purchases.logLevel = .debug
        #endif
        
        if let userId = userId {
            Purchases.configure(withAPIKey: Self.revenueCatAPIKey, appUserID: userId)
        } else {
            Purchases.configure(withAPIKey: Self.revenueCatAPIKey)
        }
        
        Purchases.shared.delegate = self
        isConfigured = true
        
        print("[RevenueCat] Configured successfully")
        
        // Fetch initial customer info
        Task {
            await refreshCustomerInfo()
        }
    }
    
    // MARK: - Authentication
    
    /// Login user with Firebase Auth UID.
    /// Call this after Firebase authentication.
    func login(userId: String) async throws -> SubscriptionStatus {
        guard isConfigured else {
            throw RevenueCatError.notConfigured
        }
        
        do {
            let (customerInfo, _) = try await Purchases.shared.logIn(userId)
            let status = parseCustomerInfo(customerInfo)
            self.subscriptionStatus = status
            return status
        } catch {
            print("[RevenueCat] Login failed: \(error)")
            throw error
        }
    }
    
    /// Logout current user.
    func logout() async throws {
        guard isConfigured else { return }
        
        do {
            let _ = try await Purchases.shared.logOut()
            self.subscriptionStatus = .free
        } catch {
            print("[RevenueCat] Logout failed: \(error)")
            throw error
        }
    }
    
    // MARK: - Customer Info
    
    /// Refresh customer info from RevenueCat.
    func refreshCustomerInfo() async {
        guard isConfigured else { return }
        
        do {
            let customerInfo = try await Purchases.shared.customerInfo()
            let status = parseCustomerInfo(customerInfo)
            self.subscriptionStatus = status
            print("[RevenueCat] Customer info refreshed: tier=\(status.tier), active=\(status.isActive)")
        } catch {
            print("[RevenueCat] Failed to get customer info: \(error)")
            self.error = error.localizedDescription
        }
    }
    
    // MARK: - Offerings
    
    /// Fetch available offerings from RevenueCat.
    func fetchOfferings() async throws -> SubscriptionOffering {
        guard isConfigured else {
            throw RevenueCatError.notConfigured
        }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            let offerings = try await Purchases.shared.offerings()
            
            guard let currentOffering = offerings.current else {
                throw RevenueCatError.noOfferingsAvailable
            }
            
            let offering = parseOffering(currentOffering)
            self.offerings = offering
            return offering
        } catch {
            print("[RevenueCat] Failed to fetch offerings: \(error)")
            self.error = error.localizedDescription
            throw error
        }
    }
    
    // MARK: - Purchases
    
    /// Purchase a subscription package.
    func purchase(product: SubscriptionProduct) async throws -> SubscriptionStatus {
        guard isConfigured else {
            throw RevenueCatError.notConfigured
        }
        
        guard let package = product.package else {
            throw RevenueCatError.packageNotFound
        }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            let result = try await Purchases.shared.purchase(package: package)
            
            if !result.userCancelled {
                let status = parseCustomerInfo(result.customerInfo)
                self.subscriptionStatus = status
                print("[RevenueCat] Purchase completed: \(product.id)")
                return status
            } else {
                throw RevenueCatError.purchaseCancelled
            }
        } catch {
            if let purchasesError = error as? RevenueCat.ErrorCode, 
               purchasesError == .purchaseCancelledError {
                throw RevenueCatError.purchaseCancelled
            }
            print("[RevenueCat] Purchase failed: \(error)")
            self.error = error.localizedDescription
            throw error
        }
    }
    
    /// Restore previous purchases.
    func restorePurchases() async throws -> SubscriptionStatus {
        guard isConfigured else {
            throw RevenueCatError.notConfigured
        }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            let customerInfo = try await Purchases.shared.restorePurchases()
            let status = parseCustomerInfo(customerInfo)
            self.subscriptionStatus = status
            
            if status.isActive {
                print("[RevenueCat] Purchases restored: tier=\(status.tier)")
            } else {
                print("[RevenueCat] No active purchases to restore")
            }
            
            return status
        } catch {
            print("[RevenueCat] Restore failed: \(error)")
            self.error = error.localizedDescription
            throw error
        }
    }
    
    // MARK: - Feature Checking
    
    /// Check if a specific feature is available for current subscription.
    func hasFeature(_ feature: Feature) -> Bool {
        let limits = FeatureLimits.forTier(subscriptionStatus.tier)
        switch feature {
        case .locationReminders:
            return limits.allowLocationReminders
        case .recurringReminders:
            return limits.allowRecurringReminders
        case .customSnooze:
            return limits.allowCustomSnooze
        case .teamSharing:
            return limits.allowTeamSharing
        case .unlimitedReminders:
            return subscriptionStatus.isPro
        }
    }
    
    /// Get feature limits for current subscription.
    func getFeatureLimits() -> FeatureLimits {
        return FeatureLimits.forTier(subscriptionStatus.tier)
    }
    
    // MARK: - Error Handling
    
    /// Clear error state.
    func clearError() {
        error = nil
    }
    
    // MARK: - Private Helpers
    
    private func parseCustomerInfo(_ customerInfo: CustomerInfo) -> SubscriptionStatus {
        // Check team first (higher tier)
        if let teamEntitlement = customerInfo.entitlements[EntitlementIds.team],
           teamEntitlement.isActive {
            return SubscriptionStatus(
                tier: .team,
                isActive: true,
                expiresAt: teamEntitlement.expirationDate,
                hasBillingIssue: teamEntitlement.billingIssueDetectedAt != nil,
                willRenew: teamEntitlement.willRenew,
                productId: teamEntitlement.productIdentifier
            )
        }
        
        // Check pro
        if let proEntitlement = customerInfo.entitlements[EntitlementIds.pro],
           proEntitlement.isActive {
            return SubscriptionStatus(
                tier: .pro,
                isActive: true,
                expiresAt: proEntitlement.expirationDate,
                hasBillingIssue: proEntitlement.billingIssueDetectedAt != nil,
                willRenew: proEntitlement.willRenew,
                productId: proEntitlement.productIdentifier
            )
        }
        
        // Default to free
        return .free
    }
    
    private func parseOffering(_ offering: Offering) -> SubscriptionOffering {
        let products = offering.availablePackages.compactMap { package -> SubscriptionProduct? in
            parsePackage(package)
        }
        
        return SubscriptionOffering(
            id: offering.identifier,
            products: products
        )
    }
    
    private func parsePackage(_ package: Package) -> SubscriptionProduct? {
        let product = package.storeProduct
        let productId = product.productIdentifier
        
        let tier = ProductIds.tierForProduct(productId)
        guard tier != .free else { return nil }
        
        let billingPeriod: BillingPeriod
        if productId.contains("monthly") {
            billingPeriod = .monthly
        } else if productId.contains("yearly") {
            billingPeriod = .yearly
        } else {
            billingPeriod = .monthly
        }
        
        let pricePerMonth: String
        if billingPeriod == .yearly {
            let monthlyPrice = product.price as Decimal / 12
            let formatter = NumberFormatter()
            formatter.numberStyle = .currency
            formatter.currencyCode = product.currencyCode ?? "USD"
            pricePerMonth = formatter.string(from: monthlyPrice as NSDecimalNumber) ?? product.localizedPriceString
        } else {
            pricePerMonth = product.localizedPriceString
        }
        
        // Check for free trial
        let hasFreeTrial = product.introductoryDiscount?.paymentMode == .freeTrial
        let freeTrialDays: Int
        if hasFreeTrial, let intro = product.introductoryDiscount {
            switch intro.subscriptionPeriod.unit {
            case .day:
                freeTrialDays = intro.subscriptionPeriod.value
            case .week:
                freeTrialDays = intro.subscriptionPeriod.value * 7
            case .month:
                freeTrialDays = intro.subscriptionPeriod.value * 30
            case .year:
                freeTrialDays = intro.subscriptionPeriod.value * 365
            @unknown default:
                freeTrialDays = 0
            }
        } else {
            freeTrialDays = 0
        }
        
        return SubscriptionProduct(
            id: productId,
            title: product.localizedTitle,
            description: product.localizedDescription,
            price: product.localizedPriceString,
            pricePerMonth: pricePerMonth,
            billingPeriod: billingPeriod,
            tier: tier,
            hasFreeTrial: hasFreeTrial,
            freeTrialDays: freeTrialDays,
            package: package
        )
    }
}

// MARK: - PurchasesDelegate

extension RevenueCatManager: PurchasesDelegate {
    nonisolated func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        Task { @MainActor in
            let status = parseCustomerInfo(customerInfo)
            self.subscriptionStatus = status
            print("[RevenueCat] Customer info updated: tier=\(status.tier), active=\(status.isActive)")
        }
    }
}

// MARK: - Errors

enum RevenueCatError: LocalizedError {
    case notConfigured
    case noOfferingsAvailable
    case packageNotFound
    case purchaseCancelled
    
    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "RevenueCat is not configured"
        case .noOfferingsAvailable:
            return "No subscription offerings available"
        case .packageNotFound:
            return "Product package not found"
        case .purchaseCancelled:
            return "Purchase was cancelled"
        }
    }
}