package com.aura.data.repository

import com.aura.domain.model.Reminder
import com.aura.domain.model.NotificationInstance
import kotlinx.datetime.Instant
import kotlinx.coroutines.flow.Flow

/**
 * Repository interface for Reminder data access layer.
 * Abstracts SQLDelight and sync operations.
 */
interface ReminderRepository {
    
    // --- Reminder CRUD ---
    
    /**
     * Insert or update a reminder.
     */
    suspend fun upsertReminder(reminder: Reminder): Result<Unit>
    
    /**
     * Get reminder by ID.
     */
    suspend fun getReminderById(id: String): Result<Reminder?>
    
    /**
     * Get all reminders for the current device.
     */
    fun getAllReminders(): Flow<List<Reminder>>
    
    /**
     * Get active (non-completed) reminders.
     */
    fun getActiveReminders(): Flow<List<Reminder>>
    
    /**
     * Get completed reminders for review/history.
     */
    fun getCompletedReminders(): Flow<List<Reminder>>
    
    /**
     * Get reminders due within a date range.
     */
    fun getRemindersDueInRange(start: Instant, end: Instant): Flow<List<Reminder>>
    
    /**
     * Get pinned reminders (high priority, sticky).
     */
    fun getPinnedReminders(): Flow<List<Reminder>>
    
    /**
     * Search reminders by title/description/tags.
     */
    fun searchReminders(query: String): Flow<List<Reminder>>
    
    /**
     * Delete reminder by ID.
     */
    suspend fun deleteReminder(id: String): Result<Unit>
    
    /**
     * Soft-delete (archive) a reminder.
     */
    suspend fun archiveReminder(id: String): Result<Unit>
    
    /**
     * Mark reminder as completed.
     */
    suspend fun completeReminder(id: String, completedAt: Instant): Result<Unit>
    
    /**
     * Pin/unpin reminder.
     */
    suspend fun setPinned(id: String, isPinned: Boolean): Result<Unit>
    
    /**
     * Update custom snooze duration for a reminder.
     */
    suspend fun setCustomSnoozeDuration(id: String, minutes: Long): Result<Unit>
    
    // --- Notification Instance Management ---
    
    /**
     * Record a scheduled notification.
     */
    suspend fun insertNotificationInstance(instance: NotificationInstance): Result<Unit>
    
    /**
     * Get all pending notifications for a reminder.
     */
    suspend fun getPendingNotificationsForReminder(reminderId: String): Result<List<NotificationInstance>>
    
    /**
     * Mark notification as sent.
     */
    suspend fun markNotificationSent(notificationId: String, sentAt: Instant): Result<Unit>
    
    /**
     * Mark notification as dismissed.
     */
    suspend fun markNotificationDismissed(notificationId: String, dismissedAt: Instant): Result<Unit>
    
    /**
     * Mark notification as snoozed with reason.
     */
    suspend fun markNotificationSnoozed(
        notificationId: String,
        snoozedAt: Instant,
        duration: Long?,
        reason: String?
    ): Result<Unit>
    
    /**
     * Delete notification instance.
     */
    suspend fun deleteNotificationInstance(notificationId: String): Result<Unit>
    
    // --- Batch Operations ---
    
    /**
     * Bulk upsert reminders (for sync operations).
     */
    suspend fun bulkUpsertReminders(reminders: List<Reminder>): Result<Unit>
    
    /**
     * Clear all completed reminders older than specified date.
     */
    suspend fun clearOldCompletedReminders(beforeDate: Instant): Result<Unit>
}

/**
 * Repository for sync and device management.
 */
interface SyncRepository {
    
    /**
     * Register or update this device.
     * Called on first launch and when FCM token refreshes.
     */
    suspend fun registerDevice(
        deviceId: String,
        deviceName: String,
        fcmToken: String,
        platform: String, // "ios" or "android"
        osVersion: String,
        appVersion: String
    ): Result<Unit>
    
    /**
     * Mark a reminder as synced to specific devices.
     */
    suspend fun markSynced(
        entityType: String,
        entityId: String,
        syncedToDevices: List<String>
    ): Result<Unit>
    
    /**
     * Get pending sync items (for push to cloud).
     */
    fun getPendingSyncItems(): Flow<List<SyncItem>>
    
    /**
     * Mark sync item as successfully sent to server.
     */
    suspend fun markSyncItemSent(syncId: String): Result<Unit>
}

/**
 * Data class representing a sync operation.
 */
data class SyncItem(
    val id: String,
    val entityType: String, // "reminder", "notification"
    val entityId: String,
    val operation: String, // "create", "update", "delete"
    val syncedAt: Instant,
    val syncedToDevices: List<String>,
    val localOnly: Boolean,
    val syncStatus: String // "pending", "synced", "failed"
)