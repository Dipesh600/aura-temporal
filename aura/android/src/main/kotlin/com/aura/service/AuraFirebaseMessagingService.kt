package com.aura.service

import android.content.Context
import android.util.Log
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.aura.data.repository.AndroidReminderRepository
import com.aura.data.remote.FCMSyncPayload
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.datetime.Clock

/**
 * Firebase Cloud Messaging service for Aura.
 * Receives silent (data-only) push messages for cross-device sync.
 */
class AuraFirebaseMessagingService : FirebaseMessagingService() {
    
    companion object {
        private const val TAG = "AuraFCM"
    }
    
    private val scope = CoroutineScope(Dispatchers.IO)
    
    override fun onMessageReceived(message: RemoteMessage) {
        super.onMessageReceived(message)
        
        Log.d(TAG, "Message received from: ${message.from}")
        
        // Handle data message (silent push)
        if (message.data.isNotEmpty()) {
            Log.d(TAG, "Data payload: ${message.data}")
            handleDataMessage(message.data)
        }
        
        // Handle notification message (if any)
        if (message.notification != null) {
            Log.d(TAG, "Notification: ${message.notification?.title}")
        }
    }
    
    override fun onNewToken(token: String) {
        super.onNewToken(token)
        
        Log.d(TAG, "New FCM token: $token")
        
        // TODO: Send token to server for device registration
        // In production, this would call a backend API to register/update device
        scope.launch {
            registerDeviceWithBackend(token)
        }
    }
    
    /**
     * Handle incoming data message (silent push for sync).
     */
    private fun handleDataMessage(data: Map<String, String>) {
        val payload = FCMSyncPayload.fromMap(data) ?: run {
            Log.w(TAG, "Invalid FCM payload: $data")
            return
        }
        
        Log.d(TAG, "Processing sync action: ${payload.action} for reminder ${payload.reminderId}")
        
        scope.launch {
            try {
                processSyncPayload(payload)
            } catch (e: Exception) {
                Log.e(TAG, "Error processing sync payload", e)
            }
        }
    }
    
    /**
     * Process incoming sync payload and update local database.
     */
    private suspend fun processSyncPayload(payload: FCMSyncPayload) {
        val repository = AndroidReminderRepository(this@AuraFirebaseMessagingService)
        
        when (payload.action) {
            "dismiss_notification" -> {
                // Cancel local notification if pending
                payload.notificationId?.let { notificationId ->
                    Log.d(TAG, "Dismissing notification: $notificationId")
                    repository.markNotificationDismissed(
                        notificationId = notificationId,
                        dismissedAt = Clock.System.now()
                    ).onFailure { error ->
                        Log.e(TAG, "Failed to dismiss notification", error)
                    }
                }
            }
            
            "sync_reminder" -> {
                // Update reminder based on operation
                payload.reminderId?.let { reminderId ->
                    when (payload.operation) {
                        "delete" -> {
                            Log.d(TAG, "Deleting reminder: $reminderId")
                            repository.deleteReminder(reminderId).onFailure { error ->
                                Log.e(TAG, "Failed to delete reminder", error)
                            }
                        }
                        
                        "update" -> {
                            Log.d(TAG, "Reminder marked as updated: $reminderId")
                            // In a real app, we'd fetch the updated reminder from server
                            // and update local database
                        }
                        
                        "complete" -> {
                            Log.d(TAG, "Marking reminder as complete: $reminderId")
                            repository.completeReminder(
                                reminderId,
                                Clock.System.now()
                            ).onFailure { error ->
                                Log.e(TAG, "Failed to complete reminder", error)
                            }
                        }
                    }
                }
            }
            
            else -> {
                Log.w(TAG, "Unknown action: ${payload.action}")
            }
        }
    }
    
    /**
     * Register device with backend for future FCM targeting.
     */
    private suspend fun registerDeviceWithBackend(fcmToken: String) {
        try {
            val deviceId = android.provider.Settings.Secure.getString(
                contentResolver,
                android.provider.Settings.Secure.ANDROID_ID
            )
            
            val deviceName = android.os.Build.MODEL
            val osVersion = android.os.Build.VERSION.RELEASE
            
            // TODO: Make HTTP call to register device
            // val response = apiClient.registerDevice(
            //     deviceId = deviceId,
            //     deviceName = deviceName,
            //     fcmToken = fcmToken,
            //     platform = "android",
            //     osVersion = osVersion,
            //     appVersion = BuildConfig.VERSION_NAME
            // )
            
            Log.d(TAG, "Device registered: $deviceId")
            
        } catch (e: Exception) {
            Log.e(TAG, "Failed to register device", e)
        }
    }
}