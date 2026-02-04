import Foundation
import Combine

/// ViewModel for subscription management.
/// Wraps RevenueCatManager and provides UI-friendly state.
@MainActor
final class SubscriptionViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    @Published private(set) var subscriptionStatus: SubscriptionStatus = .free
    @Published private(set) var offerings: SubscriptionOffering?
    @Published private(set) var isLoading: Bool = false
    
    @Published var showPaywall: Bool = false
    @Published var showUpgradePrompt: Bool = false
    @Published var upgradePromptFeature: Feature?
    
    // MARK: - Private Properties
    
    private let revenueCat = RevenueCatManager.shared
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Computed Properties
    
    var isPro: Bool {
        subscriptionStatus.isPro
    }
    
    var tier: SubscriptionTier {
        subscriptionStatus.tier
    }
    
    var featureLimits: FeatureLimits {
        revenueCat.getFeatureLimits()
    }
    
    // MARK: - Initialization
    
    init() {
        setupBindings()
        
        // Fetch offerings on init
        Task {
            try? await revenueCat.fetchOfferings()
        }
    }
    
    private func setupBindings() {
        // Bind to RevenueCat state
        revenueCat.$subscriptionStatus
            .receive(on: DispatchQueue.main)
            .assign(to: &$subscriptionStatus)
        
        revenueCat.$offerings
            .receive(on: DispatchQueue.main)
            .assign(to: &$offerings)
        
        revenueCat.$isLoading
            .receive(on: DispatchQueue.main)
            .assign(to: &$isLoading)
    }
    
    // MARK: - Authentication
    
    /// Login user after Firebase authentication.
    func loginUser(userId: String) async throws -> SubscriptionStatus {
        return try await revenueCat.login(userId: userId)
    }
    
    /// Logout user.
    func logoutUser() async throws {
        try await revenueCat.logout()
    }
    
    // MARK: - Feature Access
    
    /// Check if feature is available, show upgrade prompt if not.
    func checkFeatureAccess(_ feature: Feature) -> Bool {
        let hasAccess = revenueCat.hasFeature(feature)
        
        if !hasAccess {
            upgradePromptFeature = feature
            showUpgradePrompt = true
        }
        
        return hasAccess
    }
    
    /// Dismiss upgrade prompt.
    func dismissUpgradePrompt() {
        showUpgradePrompt = false
        upgradePromptFeature = nil
    }
    
    // MARK: - Purchases
    
    /// Purchase a subscription.
    func purchase(product: SubscriptionProduct) async throws -> SubscriptionStatus {
        let status = try await revenueCat.purchase(product: product)
        if status.isActive {
            showPaywall = false
        }
        return status
    }
    
    /// Restore previous purchases.
    func restorePurchases() async throws -> SubscriptionStatus {
        return try await revenueCat.restorePurchases()
    }
    
    /// Refresh subscription status.
    func refreshStatus() async {
        await revenueCat.refreshCustomerInfo()
    }
    
    // MARK: - Limit Checking
    
    /// Get remaining reminder count for free tier.
    func getRemainingReminders(currentCount: Int) -> Int {
        return max(featureLimits.maxReminders - currentCount, 0)
    }
    
    /// Check if user is near reminder limit.
    func isNearReminderLimit(currentCount: Int) -> Bool {
        guard !isPro else { return false }
        let remaining = getRemainingReminders(currentCount: currentCount)
        return remaining <= 5
    }
    
    /// Check if user has exceeded reminder limit.
    func hasExceededReminderLimit(currentCount: Int) -> Bool {
        guard !isPro else { return false }
        return currentCount >= featureLimits.maxReminders
    }
    
    // MARK: - Feature Descriptions
    
    /// Get description for a premium feature.
    func getFeatureDescription(_ feature: Feature) -> String {
        switch feature {
        case .locationReminders:
            return "Location-based reminders let you get notified when you arrive at or leave a specific place."
        case .recurringReminders:
            return "Recurring reminders with advanced scheduling options using standard RRULE patterns."
        case .customSnooze:
            return "Custom snooze durations let you type exactly when you want to be reminded again."
        case .teamSharing:
            return "Share reminders with your team and collaborate on tasks together."
        case .unlimitedReminders:
            return "Create unlimited reminders without any restrictions."
        }
    }
}

// MARK: - Upgrade Prompt View

import SwiftUI

/// A view that prompts users to upgrade for a specific feature.
struct UpgradePromptView: View {
    @ObservedObject var viewModel: SubscriptionViewModel
    
    var body: some View {
        VStack(spacing: 20) {
            // Icon
            Image(systemName: "lock.fill")
                .font(.system(size: 48))
                .foregroundColor(.orange)
            
            // Title
            Text("Pro Feature")
                .font(.title2)
                .fontWeight(.bold)
            
            // Description
            if let feature = viewModel.upgradePromptFeature {
                Text(viewModel.getFeatureDescription(feature))
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            
            // Upgrade button
            Button(action: {
                viewModel.dismissUpgradePrompt()
                viewModel.showPaywall = true
            }) {
                Text("Upgrade to Pro")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color.accentColor)
                    .cornerRadius(12)
            }
            .padding(.horizontal, 40)
            
            // Cancel button
            Button(action: {
                viewModel.dismissUpgradePrompt()
            }) {
                Text("Maybe Later")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 32)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Color(UIColor.systemBackground))
        )
        .padding(.horizontal, 24)
    }
}

// MARK: - Subscription Badge View

/// A badge showing current subscription tier.
struct SubscriptionBadgeView: View {
    let tier: SubscriptionTier
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: tier == .free ? "person.fill" : "star.fill")
                .font(.caption2)
            
            Text(tier.rawValue.capitalized)
                .font(.caption)
                .fontWeight(.medium)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(backgroundColor)
        )
        .foregroundColor(foregroundColor)
    }
    
    private var backgroundColor: Color {
        switch tier {
        case .free:
            return Color.gray.opacity(0.2)
        case .pro:
            return Color.purple.opacity(0.2)
        case .team:
            return Color.blue.opacity(0.2)
        }
    }
    
    private var foregroundColor: Color {
        switch tier {
        case .free:
            return .gray
        case .pro:
            return .purple
        case .team:
            return .blue
        }
    }
}

// MARK: - Limit Warning View

/// A view showing remaining reminders for free tier users.
struct LimitWarningView: View {
    let remainingCount: Int
    let onUpgrade: () -> Void
    
    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            
            if remainingCount <= 0 {
                Text("Reminder limit reached")
                    .font(.subheadline)
            } else {
                Text("\(remainingCount) reminders remaining")
                    .font(.subheadline)
            }
            
            Spacer()
            
            Button("Upgrade") {
                onUpgrade()
            }
            .font(.subheadline)
            .fontWeight(.medium)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.orange.opacity(0.1))
        )
    }
}