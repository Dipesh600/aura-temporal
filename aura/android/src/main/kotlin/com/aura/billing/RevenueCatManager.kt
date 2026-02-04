package com.aura.billing

import android.app.Activity
import android.app.Application
import android.util.Log
import com.aura.BuildConfig
import com.aura.domain.model.BillingPeriod
import com.aura.domain.model.EntitlementIds
import com.aura.domain.model.FeatureLimits
import com.aura.domain.model.ProductIds
import com.aura.domain.model.SubscriptionOffering
import com.aura.domain.model.SubscriptionProduct
import com.aura.domain.model.SubscriptionStatus
import com.aura.domain.model.SubscriptionTier
import com.revenuecat.purchases.CustomerInfo
import com.revenuecat.purchases.LogLevel
import com.revenuecat.purchases.Offering
import com.revenuecat.purchases.Offerings
import com.revenuecat.purchases.Package
import com.revenuecat.purchases.PurchaseParams
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesConfiguration
import com.revenuecat.purchases.PurchasesError
import com.revenuecat.purchases.getOfferingsWith
import com.revenuecat.purchases.interfaces.PurchaseCallback
import com.revenuecat.purchases.interfaces.ReceiveCustomerInfoCallback
import com.revenuecat.purchases.interfaces.UpdatedCustomerInfoListener
import com.revenuecat.purchases.models.StoreProduct
import com.revenuecat.purchases.models.StoreTransaction
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.suspendCancellableCoroutine
import java.text.NumberFormat
import java.util.Currency
import kotlin.coroutines.resume

/**
 * RevenueCat manager for Android.
 * Handles subscription purchases, restoration, and entitlement checking.
 */
class RevenueCatManager private constructor() : UpdatedCustomerInfoListener {
    
    companion object {
        private const val TAG = "RevenueCat"
        
        // TODO: Replace with your RevenueCat API key from dashboard
        private const val REVENUECAT_API_KEY = "your_revenuecat_android_api_key"
        
        @Volatile
        private var instance: RevenueCatManager? = null
        
        fun getInstance(): RevenueCatManager {
            return instance ?: synchronized(this) {
                instance ?: RevenueCatManager().also { instance = it }
            }
        }
    }
    
    private val _subscriptionStatus = MutableStateFlow(SubscriptionStatus())
    val subscriptionStatus: StateFlow<SubscriptionStatus> = _subscriptionStatus.asStateFlow()
    
    private val _offerings = MutableStateFlow<SubscriptionOffering?>(null)
    val offerings: StateFlow<SubscriptionOffering?> = _offerings.asStateFlow()
    
    private val _isLoading = MutableStateFlow(false)
    val isLoading: StateFlow<Boolean> = _isLoading.asStateFlow()
    
    private val _error = MutableStateFlow<String?>(null)
    val error: StateFlow<String?> = _error.asStateFlow()
    
    private var isConfigured = false
    
    /**
     * Initialize RevenueCat SDK.
     * Call this in Application.onCreate()
     */
    fun configure(application: Application, userId: String? = null) {
        if (isConfigured) {
            Log.d(TAG, "RevenueCat already configured")
            return
        }
        
        try {
            val configBuilder = PurchasesConfiguration.Builder(application, REVENUECAT_API_KEY)
            
            // Set user ID if available (Firebase Auth UID)
            userId?.let { configBuilder.appUserID(it) }
            
            // Enable debug logs in debug builds
            if (BuildConfig.DEBUG) {
                Purchases.logLevel = LogLevel.DEBUG
            }
            
            Purchases.configure(configBuilder.build())
            Purchases.sharedInstance.updatedCustomerInfoListener = this
            
            isConfigured = true
            Log.i(TAG, "RevenueCat configured successfully")
            
            // Fetch initial customer info
            refreshCustomerInfo()
            
        } catch (e: Exception) {
            Log.e(TAG, "Failed to configure RevenueCat", e)
            _error.value = "Failed to initialize billing: ${e.message}"
        }
    }
    
    /**
     * Login user with Firebase Auth UID.
     * Call this after Firebase authentication.
     */
    suspend fun login(userId: String): Result<SubscriptionStatus> = suspendCancellableCoroutine { cont ->
        if (!isConfigured) {
            cont.resume(Result.failure(IllegalStateException("RevenueCat not configured")))
            return@suspendCancellableCoroutine
        }
        
        Purchases.sharedInstance.logIn(userId,
            onError = { error ->
                Log.e(TAG, "Login failed: ${error.message}")
                cont.resume(Result.failure(Exception(error.message)))
            },
            onSuccess = { customerInfo, _ ->
                val status = parseCustomerInfo(customerInfo)
                _subscriptionStatus.value = status
                cont.resume(Result.success(status))
            }
        )
    }
    
    /**
     * Logout current user.
     */
    suspend fun logout(): Result<Unit> = suspendCancellableCoroutine { cont ->
        if (!isConfigured) {
            cont.resume(Result.success(Unit))
            return@suspendCancellableCoroutine
        }
        
        Purchases.sharedInstance.logOut(
            onError = { error ->
                Log.e(TAG, "Logout failed: ${error.message}")
                cont.resume(Result.failure(Exception(error.message)))
            },
            onSuccess = { _ ->
                _subscriptionStatus.value = SubscriptionStatus()
                cont.resume(Result.success(Unit))
            }
        )
    }
    
    /**
     * Refresh customer info from RevenueCat.
     */
    fun refreshCustomerInfo() {
        if (!isConfigured) return
        
        Purchases.sharedInstance.getCustomerInfo(object : ReceiveCustomerInfoCallback {
            override fun onReceived(customerInfo: CustomerInfo) {
                val status = parseCustomerInfo(customerInfo)
                _subscriptionStatus.value = status
                Log.d(TAG, "Customer info refreshed: tier=${status.tier}, active=${status.isActive}")
            }
            
            override fun onError(error: PurchasesError) {
                Log.e(TAG, "Failed to get customer info: ${error.message}")
                _error.value = error.message
            }
        })
    }
    
    /**
     * Fetch available offerings from RevenueCat.
     */
    suspend fun fetchOfferings(): Result<SubscriptionOffering> = suspendCancellableCoroutine { cont ->
        if (!isConfigured) {
            cont.resume(Result.failure(IllegalStateException("RevenueCat not configured")))
            return@suspendCancellableCoroutine
        }
        
        _isLoading.value = true
        
        Purchases.sharedInstance.getOfferingsWith(
            onError = { error ->
                _isLoading.value = false
                Log.e(TAG, "Failed to fetch offerings: ${error.message}")
                _error.value = error.message
                cont.resume(Result.failure(Exception(error.message)))
            },
            onSuccess = { offerings ->
                _isLoading.value = false
                
                val currentOffering = offerings.current
                if (currentOffering != null) {
                    val offering = parseOffering(currentOffering)
                    _offerings.value = offering
                    cont.resume(Result.success(offering))
                } else {
                    Log.w(TAG, "No current offering available")
                    cont.resume(Result.failure(Exception("No offerings available")))
                }
            }
        )
    }
    
    /**
     * Purchase a subscription package.
     */
    suspend fun purchase(
        activity: Activity,
        productId: String
    ): Result<SubscriptionStatus> = suspendCancellableCoroutine { cont ->
        if (!isConfigured) {
            cont.resume(Result.failure(IllegalStateException("RevenueCat not configured")))
            return@suspendCancellableCoroutine
        }
        
        _isLoading.value = true
        
        // First get the package
        Purchases.sharedInstance.getOfferingsWith(
            onError = { error ->
                _isLoading.value = false
                Log.e(TAG, "Failed to get offerings for purchase: ${error.message}")
                cont.resume(Result.failure(Exception(error.message)))
            },
            onSuccess = { offerings ->
                val pkg = findPackageByProductId(offerings, productId)
                
                if (pkg == null) {
                    _isLoading.value = false
                    Log.e(TAG, "Product not found: $productId")
                    cont.resume(Result.failure(Exception("Product not found")))
                    return@getOfferingsWith
                }
                
                val purchaseParams = PurchaseParams.Builder(activity, pkg).build()
                
                Purchases.sharedInstance.purchase(purchaseParams, object : PurchaseCallback {
                    override fun onCompleted(storeTransaction: StoreTransaction, customerInfo: CustomerInfo) {
                        _isLoading.value = false
                        val status = parseCustomerInfo(customerInfo)
                        _subscriptionStatus.value = status
                        Log.i(TAG, "Purchase completed: ${storeTransaction.orderId}")
                        cont.resume(Result.success(status))
                    }
                    
                    override fun onError(error: PurchasesError, userCancelled: Boolean) {
                        _isLoading.value = false
                        
                        if (userCancelled) {
                            Log.d(TAG, "Purchase cancelled by user")
                            cont.resume(Result.failure(PurchaseCancelledException()))
                        } else {
                            Log.e(TAG, "Purchase failed: ${error.message}")
                            _error.value = error.message
                            cont.resume(Result.failure(Exception(error.message)))
                        }
                    }
                })
            }
        )
    }
    
    /**
     * Restore previous purchases.
     */
    suspend fun restorePurchases(): Result<SubscriptionStatus> = suspendCancellableCoroutine { cont ->
        if (!isConfigured) {
            cont.resume(Result.failure(IllegalStateException("RevenueCat not configured")))
            return@suspendCancellableCoroutine
        }
        
        _isLoading.value = true
        
        Purchases.sharedInstance.restorePurchases(object : ReceiveCustomerInfoCallback {
            override fun onReceived(customerInfo: CustomerInfo) {
                _isLoading.value = false
                val status = parseCustomerInfo(customerInfo)
                _subscriptionStatus.value = status
                
                if (status.isActive) {
                    Log.i(TAG, "Purchases restored: tier=${status.tier}")
                } else {
                    Log.d(TAG, "No active purchases to restore")
                }
                
                cont.resume(Result.success(status))
            }
            
            override fun onError(error: PurchasesError) {
                _isLoading.value = false
                Log.e(TAG, "Restore failed: ${error.message}")
                _error.value = error.message
                cont.resume(Result.failure(Exception(error.message)))
            }
        })
    }
    
    /**
     * Check if a specific feature is available for current subscription.
     */
    fun hasFeature(feature: Feature): Boolean {
        val limits = FeatureLimits.forTier(subscriptionStatus.value.tier)
        return when (feature) {
            Feature.LOCATION_REMINDERS -> limits.allowLocationReminders
            Feature.RECURRING_REMINDERS -> limits.allowRecurringReminders
            Feature.CUSTOM_SNOOZE -> limits.allowCustomSnooze
            Feature.TEAM_SHARING -> limits.allowTeamSharing
            Feature.UNLIMITED_REMINDERS -> subscriptionStatus.value.isPro
        }
    }
    
    /**
     * Get feature limits for current subscription.
     */
    fun getFeatureLimits(): FeatureLimits {
        return FeatureLimits.forTier(subscriptionStatus.value.tier)
    }
    
    /**
     * Clear error state.
     */
    fun clearError() {
        _error.value = null
    }
    
    // UpdatedCustomerInfoListener implementation
    override fun onReceived(customerInfo: CustomerInfo) {
        val status = parseCustomerInfo(customerInfo)
        _subscriptionStatus.value = status
        Log.d(TAG, "Customer info updated: tier=${status.tier}, active=${status.isActive}")
    }
    
    // Helper methods
    
    private fun parseCustomerInfo(customerInfo: CustomerInfo): SubscriptionStatus {
        val proEntitlement = customerInfo.entitlements[EntitlementIds.PRO]
        val teamEntitlement = customerInfo.entitlements[EntitlementIds.TEAM]
        
        // Check team first (higher tier)
        if (teamEntitlement?.isActive == true) {
            return SubscriptionStatus(
                tier = SubscriptionTier.TEAM,
                isActive = true,
                expiresAt = teamEntitlement.expirationDate?.time,
                willRenew = teamEntitlement.willRenew,
                hasBillingIssue = teamEntitlement.billingIssueDetectedAt != null,
                productId = teamEntitlement.productIdentifier
            )
        }
        
        // Check pro
        if (proEntitlement?.isActive == true) {
            return SubscriptionStatus(
                tier = SubscriptionTier.PRO,
                isActive = true,
                expiresAt = proEntitlement.expirationDate?.time,
                willRenew = proEntitlement.willRenew,
                hasBillingIssue = proEntitlement.billingIssueDetectedAt != null,
                productId = proEntitlement.productIdentifier
            )
        }
        
        // Default to free
        return SubscriptionStatus(
            tier = SubscriptionTier.FREE,
            isActive = false
        )
    }
    
    private fun parseOffering(offering: Offering): SubscriptionOffering {
        val products = offering.availablePackages.mapNotNull { pkg ->
            parsePackage(pkg)
        }
        
        return SubscriptionOffering(
            id = offering.identifier,
            products = products,
            metadata = offering.metadata
        )
    }
    
    private fun parsePackage(pkg: Package): SubscriptionProduct? {
        val product = pkg.product
        val productId = product.id
        
        val tier = ProductIds.tierForProduct(productId)
        if (tier == SubscriptionTier.FREE) return null
        
        val billingPeriod = when {
            productId.contains("monthly") -> BillingPeriod.MONTHLY
            productId.contains("yearly") -> BillingPeriod.YEARLY
            else -> BillingPeriod.MONTHLY
        }
        
        val pricePerMonth = if (billingPeriod == BillingPeriod.YEARLY) {
            val monthlyPrice = product.price.amountMicros / 12.0 / 1_000_000.0
            formatPrice(monthlyPrice, product.price.currencyCode)
        } else {
            product.price.formatted
        }
        
        return SubscriptionProduct(
            id = productId,
            title = product.title,
            description = product.description,
            price = product.price.formatted,
            pricePerMonth = pricePerMonth,
            currencyCode = product.price.currencyCode,
            billingPeriod = billingPeriod,
            tier = tier,
            hasFreeTrial = product.subscriptionOptions?.freeTrial != null,
            freeTrialDays = product.subscriptionOptions?.freeTrial?.billingPeriod?.let {
                it.value * when (it.unit) {
                    com.revenuecat.purchases.models.Period.Unit.DAY -> 1
                    com.revenuecat.purchases.models.Period.Unit.WEEK -> 7
                    com.revenuecat.purchases.models.Period.Unit.MONTH -> 30
                    com.revenuecat.purchases.models.Period.Unit.YEAR -> 365
                    else -> 0
                }
            } ?: 0
        )
    }
    
    private fun findPackageByProductId(offerings: Offerings, productId: String): Package? {
        return offerings.current?.availablePackages?.find { pkg ->
            pkg.product.id == productId
        }
    }
    
    private fun formatPrice(amount: Double, currencyCode: String): String {
        return try {
            val format = NumberFormat.getCurrencyInstance()
            format.currency = Currency.getInstance(currencyCode)
            format.format(amount)
        } catch (e: Exception) {
            "$${String.format("%.2f", amount)}"
        }
    }
}

/**
 * Available premium features.
 */
enum class Feature {
    LOCATION_REMINDERS,
    RECURRING_REMINDERS,
    CUSTOM_SNOOZE,
    TEAM_SHARING,
    UNLIMITED_REMINDERS
}

/**
 * Exception thrown when user cancels a purchase.
 */
class PurchaseCancelledException : Exception("Purchase cancelled by user")