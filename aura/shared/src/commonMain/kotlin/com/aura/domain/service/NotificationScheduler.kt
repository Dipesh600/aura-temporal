package com.aura.domain.service

import com.aura.data.repository.ReminderRepository
import com.aura.domain.model.Reminder
import com.aura.domain.model.NotificationInstance
import kotlinx.datetime.Clock
import kotlinx.datetime.Instant
import kotlin.uuid.Uuid

/**
 * Platform-agnostic notification scheduling logic.
 * Coordinates with iOS/Android-specific notification managers.
 *
 * For iOS: Delegates to UNUserNotificationCenter via Swift bridge
 * For Android: Delegates to AlarmManager via Kotlin code
 */
interface NotificationScheduler {
    
    /**
     * Schedule notifications for a reminder based on its settings.
     * Creates NotificationInstance records and delegates to platform layer.
     */
    suspend fun scheduleNotifications(reminder: Reminder): Result<List<NotificationInstance>>
    
    /**
     * Cancel all pending notifications for a reminder.
     */
    suspend fun cancelNotifications(reminderId: String): Result<Unit>
    
    /**
     * Cancel a specific notification instance.
     */
    suspend fun cancelNotification(notificationId: String): Result<Unit>
    
    /**
     * Reschedule a notification with a custom snooze duration.
     * Implements "Sam Beckman Snooze" via text input.
     */
    suspend fun snoozeNotification(
        notificationId: String,
        durationMinutes: Long,
        customReason: String? = null
    ): Result<Unit>
}

/**
 * Default notification scheduler implementation.
 * Orchestrates notification lifecycle and database persistence.
 */
class DefaultNotificationScheduler(
    private val reminderRepository: ReminderRepository,
    private val platformNotificationManager: PlatformNotificationManager
) : NotificationScheduler {
    
    override suspend fun scheduleNotifications(reminder: Reminder): Result<List<NotificationInstance>> =
        runCatching {
            val notificationInstances = mutableListOf<NotificationInstance>()
            val now = Clock.System.now()
            val settings = reminder.notificationSettings
            
            // Skip if notifications disabled
            if (!settings.enableNotifications) {
                return@runCatching notificationInstances
            }
            
            // Skip if in do-not-disturb window
            if (isInDND(settings.doNotDisturbHours)) {
                return@runCatching notificationInstances
            }
            
            // For each notification timing, create and schedule
            for (minutesBefore in settings.notifyBeforeMinutes) {
                val scheduledAt = reminder.dueAt.minus(
                    kotlin.time.Duration.minutes(minutesBefore.toLong())
                )
                
                // Only schedule if in the future
                if (scheduledAt > now) {
                    val instance = NotificationInstance(
                        id = Uuid.random().toString(),
                        reminderId = reminder.id,
                        scheduledAt = scheduledAt,
                        deviceId = reminder.deviceId
                    )
                    
                    // Persist to database
                    reminderRepository.insertNotificationInstance(instance).getOrThrow()
                    
                    // Delegate to platform layer for actual scheduling
                    platformNotificationManager.scheduleNotification(
                        notificationId = instance.id,
                        reminderId = reminder.id,
                        title = reminder.title,
                        description = reminder.description,
                        scheduledAt = scheduledAt,
                        priority = reminder.priority.ordinal,
                        soundUri = settings.soundUri,
                        hapticEnabled = settings.hapticEnabled,
                        allowSnoozeInput = settings.allowSnoozeInput
                    ).getOrThrow()
                    
                    notificationInstances.add(instance)
                }
            }
            
            notificationInstances
        }
    
    override suspend fun cancelNotifications(reminderId: String): Result<Unit> =
        runCatching {
            val instances = reminderRepository
                .getPendingNotificationsForReminder(reminderId)
                .getOrThrow()
            
            for (instance in instances) {
                platformNotificationManager.cancelNotification(instance.id).getOrThrow()
                reminderRepository.deleteNotificationInstance(instance.id).getOrThrow()
            }
        }
    
    override suspend fun cancelNotification(notificationId: String): Result<Unit> =
        runCatching {
            platformNotificationManager.cancelNotification(notificationId).getOrThrow()
            reminderRepository.deleteNotificationInstance(notificationId).getOrThrow()
        }
    
    override suspend fun snoozeNotification(
        notificationId: String,
        durationMinutes: Long,
        customReason: String?
    ): Result<Unit> = runCatching {
        val now = Clock.System.now()
        
        // Mark as snoozed in database
        reminderRepository.markNotificationSnoozed(
            notificationId = notificationId,
            snoozedAt = now,
            duration = durationMinutes,
            reason = customReason
        ).getOrThrow()
        
        // Reschedule notification at new time
        val newScheduledAt = now.plus(
            kotlin.time.Duration.minutes(durationMinutes)
        )
        
        platformNotificationManager.snoozeNotification(
            notificationId = notificationId,
            newScheduleTime = newScheduledAt
        ).getOrThrow()
    }
    
    private fun isInDND(dndHours: Pair<Int, Int>?): Boolean {
        if (dndHours == null) return false
        
        val now = Clock.System.now()
        val hour = now.toEpochMilliseconds() / (3600 * 1000) % 24
        
        val (startHour, endHour) = dndHours
        return if (startHour < endHour) {
            hour in startHour until endHour
        } else {
            hour >= startHour || hour < endHour
        }
    }
}

/**
 * Platform-specific notification manager.
 * Implemented on iOS (via Swift) and Android (native Kotlin).
 */
interface PlatformNotificationManager {
    
    /**
     * Schedule a notification at the specified time.
     * 
     * iOS: Uses UNUserNotificationCenter.add(UNNotificationRequest)
     *      with UNTextInputNotificationAction for snooze input
     * 
     * Android: Uses AlarmManager.setExactAndAllowWhileIdle for 100% reliability
     *          with RemoteInput for custom snooze duration capture
     */
    suspend fun scheduleNotification(
        notificationId: String,
        reminderId: String,
        title: String,
        description: String?,
        scheduledAt: Instant,
        priority: Int,
        soundUri: String?,
        hapticEnabled: Boolean,
        allowSnoozeInput: Boolean
    ): Result<Unit>
    
    /**
     * Cancel a scheduled notification.
     */
    suspend fun cancelNotification(notificationId: String): Result<Unit>
    
    /**
     * Snooze (reschedule) a notification.
     * Used by "Sam Beckman Snooze" feature.
     */
    suspend fun snoozeNotification(
        notificationId: String,
        newScheduleTime: Instant
    ): Result<Unit>
    
    /**
     * Handle notification action (dismiss, snooze, etc).
     * Called from notification action handlers on both platforms.
     */
    suspend fun handleNotificationAction(
        notificationId: String,
        action: String, // "dismiss", "snooze", "open_app"
        customSnoozeInput: String? = null // Custom duration from user input
    ): Result<Unit>
}

/**
 * Notification action types.
 */
enum class NotificationAction {
    DISMISS,        // User dismissed notification
    SNOOZE,         // User snoozed (with custom duration from text input)
    OPEN_APP,       // User tapped notification to open app
    COMPLETE        // User marked task complete from notification
}