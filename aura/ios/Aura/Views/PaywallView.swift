import SwiftUI

/// Paywall view for subscription purchases.
/// Displays available plans with Glassmorphism design.
struct PaywallView: View {
    
    @Environment(\.dismiss) private var dismiss
    @StateObject private var revenueCat = RevenueCatManager.shared
    
    @State private var selectedTier: SubscriptionTier = .pro
    @State private var selectedPeriod: BillingPeriod = .yearly
    @State private var showingAlert = false
    @State private var alertMessage = ""
    
    var onPurchaseComplete: (() -> Void)?
    
    private var products: [SubscriptionProduct] {
        revenueCat.offerings?.products.filter { $0.tier == selectedTier } ?? []
    }
    
    private var selectedProduct: SubscriptionProduct? {
        products.first { $0.billingPeriod == selectedPeriod } ?? products.first
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [
                        Color.purple.opacity(0.3),
                        Color.blue.opacity(0.2),
                        Color(UIColor.systemBackground)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        // Header
                        PaywallHeader()
                        
                        // Tier selector
                        TierSelector(selectedTier: $selectedTier)
                        
                        // Features list
                        FeaturesList(tier: selectedTier)
                        
                        // Plan cards
                        if !products.isEmpty {
                            PlanCards(
                                products: products,
                                selectedPeriod: $selectedPeriod
                            )
                        }
                        
                        // Purchase button
                        PurchaseButton(
                            product: selectedProduct,
                            isLoading: revenueCat.isLoading,
                            onPurchase: purchaseSelected
                        )
                        
                        // Legal text
                        LegalText()
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                }
                
                // Loading overlay
                if revenueCat.isLoading {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                    
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.white)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .foregroundColor(.primary)
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Restore") {
                        restorePurchases()
                    }
                }
            }
        }
        .task {
            do {
                _ = try await revenueCat.fetchOfferings()
            } catch {
                alertMessage = error.localizedDescription
                showingAlert = true
            }
        }
        .alert("Notice", isPresented: $showingAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(alertMessage)
        }
        .onChange(of: revenueCat.error) { _, error in
            if let error = error {
                alertMessage = error
                showingAlert = true
                revenueCat.clearError()
            }
        }
    }
    
    private func purchaseSelected() {
        guard let product = selectedProduct else { return }
        
        Task {
            do {
                let status = try await revenueCat.purchase(product: product)
                if status.isActive {
                    onPurchaseComplete?()
                    dismiss()
                }
            } catch RevenueCatError.purchaseCancelled {
                // User cancelled, do nothing
            } catch {
                alertMessage = error.localizedDescription
                showingAlert = true
            }
        }
    }
    
    private func restorePurchases() {
        Task {
            do {
                let status = try await revenueCat.restorePurchases()
                if status.isActive {
                    alertMessage = "Purchases restored successfully!"
                    showingAlert = true
                    onPurchaseComplete?()
                } else {
                    alertMessage = "No active subscription found"
                    showingAlert = true
                }
            } catch {
                alertMessage = error.localizedDescription
                showingAlert = true
            }
        }
    }
}

// MARK: - Subviews

private struct PaywallHeader: View {
    var body: some View {
        VStack(spacing: 16) {
            // Icon with gradient background
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.purple, .blue],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 80, height: 80)
                
                Image(systemName: "star.fill")
                    .font(.system(size: 36))
                    .foregroundColor(.white)
            }
            
            Text("Unlock Aura Pro")
                .font(.title)
                .fontWeight(.bold)
            
            Text("Supercharge your productivity with premium features")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

private struct TierSelector: View {
    @Binding var selectedTier: SubscriptionTier
    
    var body: some View {
        HStack(spacing: 0) {
            TierTab(
                title: "Pro",
                isSelected: selectedTier == .pro,
                action: { selectedTier = .pro }
            )
            
            TierTab(
                title: "Team",
                isSelected: selectedTier == .team,
                action: { selectedTier = .team }
            )
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(UIColor.secondarySystemBackground))
        )
        .padding(.horizontal, 4)
    }
}

private struct TierTab: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(isSelected ? .bold : .medium)
                .foregroundColor(isSelected ? .white : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    Group {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.accentColor)
                        }
                    }
                )
        }
        .buttonStyle(.plain)
    }
}

private struct FeaturesList: View {
    let tier: SubscriptionTier
    
    private var features: [(String, Bool)] {
        switch tier {
        case .pro:
            return [
                ("Unlimited reminders", true),
                ("Location-based reminders", true),
                ("Recurring reminders (RRULE)", true),
                ("Custom snooze durations", true),
                ("10 device sync", true),
                ("Priority support", true)
            ]
        case .team:
            return [
                ("Everything in Pro", true),
                ("Team collaboration", true),
                ("Shared reminders", true),
                ("Admin controls", true),
                ("API access", true),
                ("50 device sync", true)
            ]
        case .free:
            return []
        }
    }
    
    var body: some View {
        VStack(spacing: 12) {
            ForEach(features, id: \.0) { feature, included in
                HStack {
                    Image(systemName: included ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundColor(included ? .green : .red)
                    
                    Text(feature)
                        .font(.subheadline)
                    
                    Spacer()
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
        )
    }
}

private struct PlanCards: View {
    let products: [SubscriptionProduct]
    @Binding var selectedPeriod: BillingPeriod
    
    var body: some View {
        HStack(spacing: 12) {
            ForEach(products) { product in
                PlanCard(
                    product: product,
                    isSelected: product.billingPeriod == selectedPeriod,
                    action: { selectedPeriod = product.billingPeriod }
                )
            }
        }
    }
}

private struct PlanCard: View {
    let product: SubscriptionProduct
    let isSelected: Bool
    let action: () -> Void
    
    private var isYearly: Bool {
        product.billingPeriod == .yearly
    }
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                // Savings badge
                if isYearly {
                    Text("Save 33%")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.orange)
                        .cornerRadius(4)
                } else {
                    Spacer()
                        .frame(height: 18)
                }
                
                Text(isYearly ? "Yearly" : "Monthly")
                    .font(.headline)
                    .fontWeight(.bold)
                
                Text(product.price)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.accentColor)
                
                Text(isYearly ? "/year" : "/month")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                if isYearly {
                    Text("\(product.pricePerMonth)/mo")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                if product.hasFreeTrial {
                    Text("\(product.freeTrialDays)-day free trial")
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundColor(.orange)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isSelected ? Color.accentColor.opacity(0.1) : Color(UIColor.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
            .scaleEffect(isSelected ? 1.02 : 1.0)
            .animation(.spring(response: 0.3), value: isSelected)
        }
        .buttonStyle(.plain)
    }
}

private struct PurchaseButton: View {
    let product: SubscriptionProduct?
    let isLoading: Bool
    let onPurchase: () -> Void
    
    private var buttonText: String {
        if let product = product, product.hasFreeTrial {
            return "Start \(product.freeTrialDays)-Day Free Trial"
        }
        return "Subscribe Now"
    }
    
    var body: some View {
        Button(action: onPurchase) {
            HStack {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text(buttonText)
                        .font(.headline)
                        .fontWeight(.bold)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.accentColor)
            )
            .foregroundColor(.white)
        }
        .disabled(product == nil || isLoading)
        .opacity(product == nil ? 0.5 : 1)
    }
}

private struct LegalText: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("Cancel anytime. Subscription automatically renews unless cancelled at least 24 hours before the end of the current period.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            HStack {
                Button("Terms of Service") {
                    // Open terms
                }
                .font(.caption)
                
                Text("|")
                    .foregroundColor(.secondary)
                
                Button("Privacy Policy") {
                    // Open privacy
                }
                .font(.caption)
            }
        }
    }
}

// MARK: - Preview

#Preview {
    PaywallView()
}