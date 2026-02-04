package com.aura.ui.viewmodel

import android.app.Activity
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.aura.billing.Feature
import com.aura.billing.PurchaseCancelledException
import com.aura.billing.RevenueCatManager
import com.aura.domain.model.FeatureLimits
import com.aura.domain.model.SubscriptionOffering
import com.aura.domain.model.SubscriptionStatus
import com.aura.domain.model.SubscriptionTier
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * ViewModel for subscription management.
 * Wraps RevenueCatManager and provides UI-friendly state.
 */
class SubscriptionViewModel : ViewModel() {
    
    private val revenueCat = RevenueCatManager.getInstance()
    
    // Subscription state from RevenueCat
    val subscriptionStatus: StateFlow<SubscriptionStatus> = revenueCat.subscriptionStatus
    val offerings: StateFlow<SubscriptionOffering?> = revenueCat.offerings
    val isLoading: StateFlow<Boolean> = revenueCat.isLoading
    
    // UI state
    private val _showPaywall = MutableStateFlow(false)
    val showPaywall: StateFlow<Boolean> = _showPaywall.asStateFlow()
    
    private val _showUpgradePrompt = MutableStateFlow(false)
    val showUpgradePrompt: StateFlow<Boolean> = _showUpgradePrompt.asStateFlow()
    
    private val _upgradePromptFeature = MutableStateFlow<Feature?>(null)
    val upgradePromptFeature: StateFlow<Feature?> = _upgradePromptFeature.asStateFlow()
    
    // Events
    private val _events = MutableSharedFlow<SubscriptionEvent>()
    val events: SharedFlow<SubscriptionEvent> = _events.asSharedFlow()
    
    // Computed properties
    val isPro: Boolean
        get() = subscriptionStatus.value.isPro
    
    val tier: SubscriptionTier
        get() = subscriptionStatus.value.tier
    
    val featureLimits: FeatureLimits
        get() = revenueCat.getFeatureLimits()
    
    init {
        // Fetch offerings on init
        viewModelScope.launch {
            revenueCat.fetchOfferings()
        }
    }
    
    /**
     * Login user after Firebase authentication.
     */
    fun loginUser(userId: String) {
        viewModelScope.launch {
            val result = revenueCat.login(userId)
            result.onSuccess { status ->
                _events.emit(SubscriptionEvent.LoginSuccess(status))
            }.onFailure { error ->
                _events.emit(SubscriptionEvent.Error(error.message ?: "Login failed"))
            }
        }
    }
    
    /**
     * Logout user.
     */
    fun logoutUser() {
        viewModelScope.launch {
            revenueCat.logout()
        }
    }
    
    /**
     * Show paywall screen.
     */
    fun showPaywall() {
        _showPaywall.value = true
    }
    
    /**
     * Hide paywall screen.
     */
    fun hidePaywall() {
        _showPaywall.value = false
    }
    
    /**
     * Check if feature is available, show upgrade prompt if not.
     */
    fun checkFeatureAccess(feature: Feature): Boolean {
        val hasAccess = revenueCat.hasFeature(feature)
        
        if (!hasAccess) {
            _upgradePromptFeature.value = feature
            _showUpgradePrompt.value = true
        }
        
        return hasAccess
    }
    
    /**
     * Dismiss upgrade prompt.
     */
    fun dismissUpgradePrompt() {
        _showUpgradePrompt.value = false
        _upgradePromptFeature.value = null
    }
    
    /**
     * Purchase a subscription.
     */
    fun purchase(activity: Activity, productId: String) {
        viewModelScope.launch {
            val result = revenueCat.purchase(activity, productId)
            
            result.onSuccess { status ->
                _events.emit(SubscriptionEvent.PurchaseSuccess(status))
                hidePaywall()
            }.onFailure { error ->
                if (error !is PurchaseCancelledException) {
                    _events.emit(SubscriptionEvent.Error(error.message ?: "Purchase failed"))
                }
            }
        }
    }
    
    /**
     * Restore previous purchases.
     */
    fun restorePurchases() {
        viewModelScope.launch {
            val result = revenueCat.restorePurchases()
            
            result.onSuccess { status ->
                if (status.isActive) {
                    _events.emit(SubscriptionEvent.RestoreSuccess(status))
                } else {
                    _events.emit(SubscriptionEvent.NoPurchasesToRestore)
                }
            }.onFailure { error ->
                _events.emit(SubscriptionEvent.Error(error.message ?: "Restore failed"))
            }
        }
    }
    
    /**
     * Refresh subscription status.
     */
    fun refreshStatus() {
        revenueCat.refreshCustomerInfo()
    }
    
    /**
     * Get remaining reminder count for free tier.
     */
    fun getRemainingReminders(currentCount: Int): Int {
        return (featureLimits.maxReminders - currentCount).coerceAtLeast(0)
    }
    
    /**
     * Check if user is near reminder limit.
     */
    fun isNearReminderLimit(currentCount: Int): Boolean {
        if (isPro) return false
        val remaining = getRemainingReminders(currentCount)
        return remaining <= 5
    }
    
    /**
     * Check if user has exceeded reminder limit.
     */
    fun hasExceededReminderLimit(currentCount: Int): Boolean {
        if (isPro) return false
        return currentCount >= featureLimits.maxReminders
    }
    
    /**
     * Get description for a premium feature.
     */
    fun getFeatureDescription(feature: Feature): String {
        return when (feature) {
            Feature.LOCATION_REMINDERS -> "Location-based reminders let you get notified when you arrive at or leave a specific place."
            Feature.RECURRING_REMINDERS -> "Recurring reminders with advanced scheduling options using standard RRULE patterns."
            Feature.CUSTOM_SNOOZE -> "Custom snooze durations let you type exactly when you want to be reminded again."
            Feature.TEAM_SHARING -> "Share reminders with your team and collaborate on tasks together."
            Feature.UNLIMITED_REMINDERS -> "Create unlimited reminders without any restrictions."
        }
    }
}

/**
 * Subscription-related events.
 */
sealed class SubscriptionEvent {
    data class LoginSuccess(val status: SubscriptionStatus) : SubscriptionEvent()
    data class PurchaseSuccess(val status: SubscriptionStatus) : SubscriptionEvent()
    data class RestoreSuccess(val status: SubscriptionStatus) : SubscriptionEvent()
    data object NoPurchasesToRestore : SubscriptionEvent()
    data class Error(val message: String) : SubscriptionEvent()
}