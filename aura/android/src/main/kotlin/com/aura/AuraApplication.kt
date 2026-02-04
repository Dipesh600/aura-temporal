package com.aura

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.util.Log
import com.aura.billing.RevenueCatManager
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth

/**
 * Application class for Aura.
 * Initializes Firebase, RevenueCat, and notification channels.
 */
class AuraApplication : Application() {
    
    companion object {
        private const val TAG = "AuraApplication"
        
        const val NOTIFICATION_CHANNEL_ID = "aura_reminders"
        const val NOTIFICATION_CHANNEL_NAME = "Reminders"
        const val NOTIFICATION_CHANNEL_DESCRIPTION = "Reminder notifications"
        
        const val URGENT_CHANNEL_ID = "aura_urgent"
        const val URGENT_CHANNEL_NAME = "Urgent Reminders"
        const val URGENT_CHANNEL_DESCRIPTION = "High priority reminder notifications"
    }
    
    override fun onCreate() {
        super.onCreate()
        
        // Initialize Firebase
        initializeFirebase()
        
        // Initialize RevenueCat
        initializeRevenueCat()
        
        // Create notification channels
        createNotificationChannels()
        
        Log.i(TAG, "Aura application initialized")
    }
    
    private fun initializeFirebase() {
        try {
            FirebaseApp.initializeApp(this)
            Log.d(TAG, "Firebase initialized")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to initialize Firebase", e)
        }
    }
    
    private fun initializeRevenueCat() {
        try {
            // Get current Firebase user ID if available
            val userId = FirebaseAuth.getInstance().currentUser?.uid
            
            // Initialize RevenueCat
            RevenueCatManager.getInstance().configure(this, userId)
            
            Log.d(TAG, "RevenueCat initialized with userId: ${userId ?: "anonymous"}")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to initialize RevenueCat", e)
        }
    }
    
    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationManager = getSystemService(NotificationManager::class.java)
            
            // Regular reminders channel
            val reminderChannel = NotificationChannel(
                NOTIFICATION_CHANNEL_ID,
                NOTIFICATION_CHANNEL_NAME,
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = NOTIFICATION_CHANNEL_DESCRIPTION
                enableVibration(true)
                enableLights(true)
            }
            
            // Urgent reminders channel
            val urgentChannel = NotificationChannel(
                URGENT_CHANNEL_ID,
                URGENT_CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = URGENT_CHANNEL_DESCRIPTION
                enableVibration(true)
                enableLights(true)
                setBypassDnd(true)
            }
            
            notificationManager.createNotificationChannels(listOf(reminderChannel, urgentChannel))
            
            Log.d(TAG, "Notification channels created")
        }
    }
}