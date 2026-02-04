package com.aura.data.remote

import com.aura.domain.model.Reminder
import kotlinx.coroutines.flow.Flow

/**
 * Cross-platform Firebase Cloud Messaging (FCM) service.
 * Handles silent pushes for device-to-device sync.
 *
 * Android: Uses FirebaseMessagingService
 * iOS: Uses UNUserNotificationCenter remote notification handler
 *
 * Payload format (data-only, silent):
 * {
 *   "action": "dismiss_notification",
 *   "reminderId": "uuid",
 *   "notificationId": "uuid",
 *   "operation": "create|update|delete",
 *   "timestamp": "2024-01-15T10:30:00Z",
 *   "sourceDevice": "device-uuid"
 * }
 */
interface FirebaseMessagingService {
    
    /**
     * Get or request FCM token for this device.
     * On Android: Uses FirebaseMessaging.getInstance().token
     * On iOS: Token provided via UNUserNotificationCenter delegate
     */
    suspend fun getFCMToken(): String
    
    /**
     * Listen for incoming FCM messages.
     * Returns Flow of RemoteMessage data payloads.
     */
    fun observeIncomingMessages(): Flow<Map<String, String>>
    
    /**
     * Subscribe to topic for group sync (optional advanced feature).
     */
    suspend fun subscribeToTopic(topic: String): Result<Unit>
    
    /**
     * Unsubscribe from topic.
     */
    suspend fun unsubscribeFromTopic(topic: String): Result<Unit>
}

/**
 * Handles incoming FCM messages and triggers appropriate actions.
 */
interface FCMMessageHandler {
    
    /**
     * Process an incoming data-only FCM message.
     * Parses action, reminderId, operation, and triggers local database updates.
     */
    suspend fun handleRemoteMessage(data: Map<String, String>): Result<Unit>
}

/**
 * Encapsulates FCM message payload.
 */
data class FCMSyncPayload(
    val action: String, // "dismiss_notification", "sync_reminder", etc.
    val reminderId: String?,
    val notificationId: String?,
    val operation: String?, // "create", "update", "delete"
    val timestamp: String,
    val sourceDevice: String,
    val extraData: Map<String, String> = emptyMap()
) {
    companion object {
        fun fromMap(data: Map<String, String>): FCMSyncPayload? = try {
            FCMSyncPayload(
                action = data["action"] ?: return null,
                reminderId = data["reminderId"],
                notificationId = data["notificationId"],
                operation = data["operation"],
                timestamp = data["timestamp"] ?: return null,
                sourceDevice = data["sourceDevice"] ?: return null,
                extraData = data.filterKeys { !it.startsWith("_") }
            )
        } catch (e: Exception) {
            null
        }
    }
}

/**
 * Cross-device sync coordinator via FCM.
 * When a reminder is dismissed on Device A, this service:
 * 1. Sends a silent FCM data message to all other registered devices
 * 2. Each device receives and processes the message
 * 3. Cancels the notification locally to maintain sync
 */
interface CrossDeviceSyncService {
    
    /**
     * Broadcast a reminder change to all other devices.
     */
    suspend fun broadcastReminderChange(
        reminderId: String,
        operation: String, // "create", "update", "delete", "complete"
        sourceDeviceId: String,
        targetDeviceIds: List<String>
    ): Result<Unit>
    
    /**
     * Broadcast notification dismissal across devices.
     */
    suspend fun broadcastNotificationDismissal(
        reminderId: String,
        notificationId: String,
        sourceDeviceId: String,
        targetDeviceIds: List<String>
    ): Result<Unit>
    
    /**
     * Handle incoming sync broadcast (called from FCMMessageHandler).
     */
    suspend fun handleSyncBroadcast(payload: FCMSyncPayload): Result<Unit>
}

/**
 * RevenueCat integration for cross-platform monetization.
 * Syncs purchases across iOS and Android via Firebase UID.
 */
interface RevenueCatService {
    
    /**
     * Initialize RevenueCat with Firebase UID.
     * Must be called after Firebase Auth setup.
     */
    suspend fun initialize(firebaseUid: String): Result<Unit>
    
    /**
     * Check if "Pro" entitlement is unlocked on this device.
     */
    suspend fun isProUnlocked(): Boolean
    
    /**
     * Observe Pro entitlement status changes across devices.
     */
    fun observeProStatus(): Flow<Boolean>
    
    /**
     * Get current subscription info.
     */
    suspend fun getSubscriptionInfo(): SubscriptionInfo?
    
    /**
     * Restore purchases from App Store / Google Play.
     */
    suspend fun restorePurchases(): Result<Unit>
}

/**
 * Subscription metadata.
 */
data class SubscriptionInfo(
    val isActive: Boolean,
    val autoRenewing: Boolean,
    val expirationDate: String?,
    val platform: String, // "ios" or "android"
    val productId: String
)

/**
 * Firebase Authentication service skeleton.
 */
interface FirebaseAuthService {
    
    /**
     * Sign in or sign up with email.
     */
    suspend fun signInWithEmail(email: String, password: String): Result<FirebaseUser>
    
    /**
     * Get current authenticated user.
     */
    suspend fun getCurrentUser(): FirebaseUser?
    
    /**
     * Sign out.
     */
    suspend fun signOut(): Result<Unit>
    
    /**
     * Observe authentication state changes.
     */
    fun observeAuthState(): Flow<FirebaseUser?>
}

/**
 * Firebase user info.
 */
data class FirebaseUser(
    val uid: String,
    val email: String?,
    val displayName: String?
)