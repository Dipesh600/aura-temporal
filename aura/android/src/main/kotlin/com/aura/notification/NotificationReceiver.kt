package com.aura.notification

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.RemoteInput

/**
 * BroadcastReceiver triggered by AlarmManager for notification display.
 * Handles notification display with RemoteInput for "Sam Beckman Snooze" feature.
 */
class NotificationReceiver : BroadcastReceiver() {
    
    companion object {
        private const val TAG = "NotificationReceiver"
        private const val CHANNEL_ID = "aura_reminders"
        private const val SNOOZE_DURATION_KEY = "snooze_duration"
    }
    
    override fun onReceive(context: Context, intent: Intent) {
        val notificationId = intent.getStringExtra("notificationId") ?: return
        val reminderId = intent.getStringExtra("reminderId") ?: return
        val title = intent.getStringExtra("title") ?: ""
        val description = intent.getStringExtra("description")
        val allowSnoozeInput = intent.getBooleanExtra("allowSnoozeInput", true)
        val priority = intent.getIntExtra("priority", 0)
        val hapticEnabled = intent.getBooleanExtra("hapticEnabled", true)
        
        Log.d(TAG, "Displaying notification: $notificationId - $title")
        
        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) 
            as NotificationManager
        
        // Ensure notification channel exists (Android 8+)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = android.app.NotificationChannel(
                CHANNEL_ID,
                "Aura Reminders",
                NotificationManager.IMPORTANCE_HIGH
            )
            notificationManager.createNotificationChannel(channel)
        }
        
        // Build notification with Material Design
        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(description ?: "Time for: $title")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setVibrate(if (hapticEnabled) longArrayOf(0, 250, 250, 250) else longArrayOf())
        
        // Intent for when notification is tapped
        val openAppIntent = Intent(context, Class.forName("com.aura.MainActivity")).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("reminderId", reminderId)
        }
        
        val openAppPendingIntent = android.app.PendingIntent.getActivity(
            context,
            reminderId.hashCode(),
            openAppIntent,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        )
        
        builder.setContentIntent(openAppPendingIntent)
        
        // Add snooze action with RemoteInput (Sam Beckman Snooze)
        if (allowSnoozeInput) {
            val snoozeInput = RemoteInput.Builder(SNOOZE_DURATION_KEY)
                .setLabel("Snooze for (minutes)")
                .setAllowFreeFormInput(true)
                .build()
            
            val snoozeIntent = Intent(context, SnoozeActionReceiver::class.java).apply {
                putExtra("notificationId", notificationId)
                putExtra("reminderId", reminderId)
            }
            
            val snoozePendingIntent = android.app.PendingIntent.getBroadcast(
                context,
                (notificationId.hashCode() + 1),
                snoozeIntent,
                android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_MUTABLE
            )
            
            val snoozeAction = NotificationCompat.Action.Builder(
                android.R.drawable.ic_dialog_info,
                "Snooze",
                snoozePendingIntent
            ).addRemoteInput(snoozeInput)
                .build()
            
            builder.addAction(snoozeAction)
        }
        
        // Add dismiss action
        val dismissIntent = Intent(context, DismissActionReceiver::class.java).apply {
            putExtra("notificationId", notificationId)
            putExtra("reminderId", reminderId)
        }
        
        val dismissPendingIntent = android.app.PendingIntent.getBroadcast(
            context,
            (notificationId.hashCode() + 2),
            dismissIntent,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        )
        
        builder.addAction(
            NotificationCompat.Action(
                android.R.drawable.ic_menu_close_clear_cancel,
                "Dismiss",
                dismissPendingIntent
            )
        )
        
        // Add complete action
        val completeIntent = Intent(context, CompleteActionReceiver::class.java).apply {
            putExtra("notificationId", notificationId)
            putExtra("reminderId", reminderId)
        }
        
        val completePendingIntent = android.app.PendingIntent.getBroadcast(
            context,
            (notificationId.hashCode() + 3),
            completeIntent,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        )
        
        builder.addAction(
            NotificationCompat.Action(
                android.R.drawable.ic_dialog_info,
                "Done",
                completePendingIntent
            )
        )
        
        // Show notification
        notificationManager.notify(notificationId.hashCode(), builder.build())
        
        Log.d(TAG, "Notification shown: $notificationId")
    }
}

/**
 * Handles snooze action with custom duration from RemoteInput.
 */
class SnoozeActionReceiver : BroadcastReceiver() {
    
    companion object {
        private const val TAG = "SnoozeActionReceiver"
        private const val SNOOZE_DURATION_KEY = "snooze_duration"
    }
    
    override fun onReceive(context: Context, intent: Intent) {
        val notificationId = intent.getStringExtra("notificationId") ?: return
        val reminderId = intent.getStringExtra("reminderId") ?: return
        
        // Extract custom snooze duration from RemoteInput
        val remoteInput = RemoteInput.getResultsFromIntent(intent)
        val customDuration = remoteInput?.getCharSequence(SNOOZE_DURATION_KEY)?.toString() ?: "30"
        
        Log.d(TAG, "Snooze action received: $customDuration minutes for reminder $reminderId")
        
        // Broadcast to app for processing
        val broadcastIntent = Intent("com.aura.ACTION_SNOOZE").apply {
            putExtra("notificationId", notificationId)
            putExtra("reminderId", reminderId)
            putExtra("duration", customDuration.toLongOrNull() ?: 30L)
            setPackage(context.packageName)
        }
        
        context.sendBroadcast(broadcastIntent)
        
        // Cancel notification
        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.cancel(notificationId.hashCode())
    }
}

/**
 * Handles dismiss action.
 */
class DismissActionReceiver : BroadcastReceiver() {
    
    companion object {
        private const val TAG = "DismissActionReceiver"
    }
    
    override fun onReceive(context: Context, intent: Intent) {
        val notificationId = intent.getStringExtra("notificationId") ?: return
        val reminderId = intent.getStringExtra("reminderId") ?: return
        
        Log.d(TAG, "Dismiss action received for reminder $reminderId")
        
        // Broadcast to app for processing
        val broadcastIntent = Intent("com.aura.ACTION_DISMISS").apply {
            putExtra("notificationId", notificationId)
            putExtra("reminderId", reminderId)
            setPackage(context.packageName)
        }
        
        context.sendBroadcast(broadcastIntent)
        
        // Cancel notification
        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.cancel(notificationId.hashCode())
    }
}

/**
 * Handles complete action.
 */
class CompleteActionReceiver : BroadcastReceiver() {
    
    companion object {
        private const val TAG = "CompleteActionReceiver"
    }
    
    override fun onReceive(context: Context, intent: Intent) {
        val notificationId = intent.getStringExtra("notificationId") ?: return
        val reminderId = intent.getStringExtra("reminderId") ?: return
        
        Log.d(TAG, "Complete action received for reminder $reminderId")
        
        // Broadcast to app for processing
        val broadcastIntent = Intent("com.aura.ACTION_COMPLETE").apply {
            putExtra("notificationId", notificationId)
            putExtra("reminderId", reminderId)
            setPackage(context.packageName)
        }
        
        context.sendBroadcast(broadcastIntent)
        
        // Cancel notification
        val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.cancel(notificationId.hashCode())
    }
}