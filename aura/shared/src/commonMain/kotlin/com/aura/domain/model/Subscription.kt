package com.aura.domain.model

import kotlinx.serialization.Serializable

/**
 * Subscription tier levels.
 */
enum class SubscriptionTier {
    FREE,
    PRO,
    TEAM
}

/**
 * Subscription status for a user.
 */
@Serializable
data class SubscriptionStatus(
    val tier: SubscriptionTier = SubscriptionTier.FREE,
    val isActive: Boolean = false,
    val expiresAt: Long? = null,
    val hasBillingIssue: Boolean = false,
    val willRenew: Boolean = true,
    val productId: String? = null
) {
    val isPro: Boolean
        get() = isActive && (tier == SubscriptionTier.PRO || tier == SubscriptionTier.TEAM)
    
    val isTeam: Boolean
        get() = isActive && tier == SubscriptionTier.TEAM
}

/**
 * Subscription product offering.
 */
@Serializable
data class SubscriptionProduct(
    val id: String,
    val title: String,
    val description: String,
    val price: String,
    val pricePerMonth: String,
    val currencyCode: String,
    val billingPeriod: BillingPeriod,
    val tier: SubscriptionTier,
    val hasFreeTrial: Boolean = false,
    val freeTrialDays: Int = 0
)

/**
 * Billing period for subscriptions.
 */
enum class BillingPeriod {
    MONTHLY,
    YEARLY,
    LIFETIME
}

/**
 * Subscription offering with available products.
 */
@Serializable
data class SubscriptionOffering(
    val id: String,
    val products: List<SubscriptionProduct>,
    val metadata: Map<String, String> = emptyMap()
)

/**
 * Feature limits based on subscription tier.
 */
data class FeatureLimits(
    val maxReminders: Int,
    val maxCategories: Int,
    val maxDevices: Int,
    val allowLocationReminders: Boolean,
    val allowRecurringReminders: Boolean,
    val allowCustomSnooze: Boolean,
    val allowTeamSharing: Boolean
) {
    companion object {
        fun forTier(tier: SubscriptionTier): FeatureLimits = when (tier) {
            SubscriptionTier.FREE -> FeatureLimits(
                maxReminders = 50,
                maxCategories = 5,
                maxDevices = 2,
                allowLocationReminders = false,
                allowRecurringReminders = false,
                allowCustomSnooze = false,
                allowTeamSharing = false
            )
            SubscriptionTier.PRO -> FeatureLimits(
                maxReminders = 1000,
                maxCategories = 50,
                maxDevices = 10,
                allowLocationReminders = true,
                allowRecurringReminders = true,
                allowCustomSnooze = true,
                allowTeamSharing = false
            )
            SubscriptionTier.TEAM -> FeatureLimits(
                maxReminders = 10000,
                maxCategories = 500,
                maxDevices = 50,
                allowLocationReminders = true,
                allowRecurringReminders = true,
                allowCustomSnooze = true,
                allowTeamSharing = true
            )
        }
    }
}

/**
 * Product identifiers for RevenueCat.
 */
object ProductIds {
    const val PRO_MONTHLY = "com.aura.pro.monthly"
    const val PRO_YEARLY = "com.aura.pro.yearly"
    const val TEAM_MONTHLY = "com.aura.team.monthly"
    const val TEAM_YEARLY = "com.aura.team.yearly"
    
    val allProducts = listOf(PRO_MONTHLY, PRO_YEARLY, TEAM_MONTHLY, TEAM_YEARLY)
    
    fun tierForProduct(productId: String): SubscriptionTier = when (productId) {
        PRO_MONTHLY, PRO_YEARLY -> SubscriptionTier.PRO
        TEAM_MONTHLY, TEAM_YEARLY -> SubscriptionTier.TEAM
        else -> SubscriptionTier.FREE
    }
}

/**
 * Entitlement identifiers for RevenueCat.
 */
object EntitlementIds {
    const val PRO = "pro"
    const val TEAM = "team"
}