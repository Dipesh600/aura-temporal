package com.aura.data.repository

import android.content.Context
import app.cash.sqldelight.driver.android.AndroidSqliteDriver
import com.aura.db.AuraDatabase
import com.aura.domain.model.Reminder
import com.aura.domain.model.NotificationInstance
import com.aura.domain.model.Priority
import com.aura.domain.model.RecurrenceRule
import com.aura.domain.model.NotificationSettings
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.datetime.Instant
import kotlinx.serialization.json.Json
import kotlin.uuid.Uuid

/**
 * Android-specific implementation of ReminderRepository using SQLDelight.
 */
class AndroidReminderRepository(
    context: Context
) : ReminderRepository {
    
    private val database = AuraDatabase(
        driver = AndroidSqliteDriver(
            schema = AuraDatabase.Schema,
            context = context,
            name = "aura.db"
        )
    )
    
    override suspend fun upsertReminder(reminder: Reminder): Result<Unit> = runCatching {
        database.reminderQueries.transaction {
            database.reminderQueries.upsertReminder(
                id = reminder.id,
                title = reminder.title,
                description = reminder.description,
                created_at = reminder.createdAt.toEpochMilliseconds(),
                due_at = reminder.dueAt.toEpochMilliseconds(),
                completed_at = reminder.completedAt?.toEpochMilliseconds(),
                priority = reminder.priority.name,
                recurrence_rule_json = reminder.recurrenceRule?.let { Json.encodeToString(it) },
                notification_settings_json = Json.encodeToString(reminder.notificationSettings),
                tags = reminder.tags.joinToString(","),
                device_id = reminder.deviceId,
                synced_at = reminder.syncedAt?.toEpochMilliseconds(),
                is_archived = if (reminder.isArchived) 1L else 0L,
                is_pinned = if (reminder.isPinned) 1L else 0L,
                custom_snooze_duration = reminder.customSnoozeDuration,
                updated_at = Instant.now().toEpochMilliseconds()
            )
        }
    }
    
    override suspend fun getReminderById(id: String): Result<Reminder?> = runCatching {
        database.reminderQueries.selectById(id).executeAsOneOrNull()?.toDomain()
    }
    
    override fun getAllReminders(): Flow<List<Reminder>> {
        return database.reminderQueries
            .selectAll()
            .asFlow()
            .mapToList()
            .map { reminders -> reminders.map { it.toDomain() } }
    }
    
    override fun getActiveReminders(): Flow<List<Reminder>> {
        return database.reminderQueries
            .selectActive()
            .asFlow()
            .mapToList()
            .map { reminders -> reminders.map { it.toDomain() } }
    }
    
    override fun getCompletedReminders(): Flow<List<Reminder>> {
        return database.reminderQueries
            .selectCompleted()
            .asFlow()
            .mapToList()
            .map { reminders -> reminders.map { it.toDomain() } }
    }
    
    override fun getRemindersDueInRange(start: Instant, end: Instant): Flow<List<Reminder>> {
        return database.reminderQueries
            .selectDueInRange(start.toEpochMilliseconds(), end.toEpochMilliseconds())
            .asFlow()
            .mapToList()
            .map { reminders -> reminders.map { it.toDomain() } }
    }
    
    override fun getPinnedReminders(): Flow<List<Reminder>> {
        return database.reminderQueries
            .selectPinned()
            .asFlow()
            .mapToList()
            .map { reminders -> reminders.map { it.toDomain() } }
    }
    
    override fun searchReminders(query: String): Flow<List<Reminder>> {
        val pattern = "%$query%"
        return database.reminderQueries
            .searchByTitleOrDescription(pattern)
            .asFlow()
            .mapToList()
            .map { reminders -> reminders.map { it.toDomain() } }
    }
    
    override suspend fun deleteReminder(id: String): Result<Unit> = runCatching {
        database.reminderQueries.deleteById(id)
    }
    
    override suspend fun archiveReminder(id: String): Result<Unit> = runCatching {
        database.reminderQueries.updateArchived(is_archived = 1L, id = id)
    }
    
    override suspend fun completeReminder(id: String, completedAt: Instant): Result<Unit> = runCatching {
        database.reminderQueries.updateCompleted(
            completed_at = completedAt.toEpochMilliseconds(),
            id = id
        )
    }
    
    override suspend fun setPinned(id: String, isPinned: Boolean): Result<Unit> = runCatching {
        database.reminderQueries.updatePinned(
            is_pinned = if (isPinned) 1L else 0L,
            id = id
        )
    }
    
    override suspend fun setCustomSnoozeDuration(id: String, minutes: Long): Result<Unit> = runCatching {
        database.reminderQueries.updateSnooze(
            custom_snooze_duration = minutes,
            id = id
        )
    }
    
    override suspend fun insertNotificationInstance(instance: NotificationInstance): Result<Unit> = runCatching {
        database.notificationInstanceQueries.insertNotification(
            id = instance.id,
            reminder_id = instance.reminderId,
            scheduled_at = instance.scheduledAt.toEpochMilliseconds(),
            sent_at = instance.sentAt?.toEpochMilliseconds(),
            dismissed_at = instance.dismissedAt?.toEpochMilliseconds(),
            snoozed_at = instance.snoozedAt?.toEpochMilliseconds(),
            snooze_duration = instance.snoozeDuration,
            snooze_reason = instance.snoozeReason,
            device_id = instance.deviceId
        )
    }
    
    override suspend fun getPendingNotificationsForReminder(reminderId: String): Result<List<NotificationInstance>> = runCatching {
        database.notificationInstanceQueries
            .selectByReminderAndNotDismissed(reminderId)
            .executeAsList()
            .map { it.toDomain() }
    }
    
    override suspend fun markNotificationSent(notificationId: String, sentAt: Instant): Result<Unit> = runCatching {
        database.notificationInstanceQueries.updateSent(
            sent_at = sentAt.toEpochMilliseconds(),
            id = notificationId
        )
    }
    
    override suspend fun markNotificationDismissed(notificationId: String, dismissedAt: Instant): Result<Unit> = runCatching {
        database.notificationInstanceQueries.updateDismissed(
            dismissed_at = dismissedAt.toEpochMilliseconds(),
            id = notificationId
        )
    }
    
    override suspend fun markNotificationSnoozed(
        notificationId: String,
        snoozedAt: Instant,
        duration: Long?,
        reason: String?
    ): Result<Unit> = runCatching {
        database.notificationInstanceQueries.updateSnoozed(
            snoozed_at = snoozedAt.toEpochMilliseconds(),
            snooze_duration = duration,
            snooze_reason = reason,
            id = notificationId
        )
    }
    
    override suspend fun deleteNotificationInstance(notificationId: String): Result<Unit> = runCatching {
        database.notificationInstanceQueries.deleteNotificationById(notificationId)
    }
    
    override suspend fun bulkUpsertReminders(reminders: List<Reminder>): Result<Unit> = runCatching {
        database.reminderQueries.transaction {
            reminders.forEach { reminder ->
                database.reminderQueries.upsertReminder(
                    id = reminder.id,
                    title = reminder.title,
                    description = reminder.description,
                    created_at = reminder.createdAt.toEpochMilliseconds(),
                    due_at = reminder.dueAt.toEpochMilliseconds(),
                    completed_at = reminder.completedAt?.toEpochMilliseconds(),
                    priority = reminder.priority.name,
                    recurrence_rule_json = reminder.recurrenceRule?.let { Json.encodeToString(it) },
                    notification_settings_json = Json.encodeToString(reminder.notificationSettings),
                    tags = reminder.tags.joinToString(","),
                    device_id = reminder.deviceId,
                    synced_at = reminder.syncedAt?.toEpochMilliseconds(),
                    is_archived = if (reminder.isArchived) 1L else 0L,
                    is_pinned = if (reminder.isPinned) 1L else 0L,
                    custom_snooze_duration = reminder.customSnoozeDuration,
                    updated_at = Instant.now().toEpochMilliseconds()
                )
            }
        }
    }
    
    override suspend fun clearOldCompletedReminders(beforeDate: Instant): Result<Unit> = runCatching {
        database.reminderQueries.deleteCompletedBefore(beforeDate.toEpochMilliseconds())
    }
    
    // Extension functions for domain mapping
    private fun com.aura.db.Reminder.toDomain(): Reminder {
        return Reminder(
            id = this.id,
            title = this.title,
            description = this.description,
            createdAt = Instant.fromEpochMilliseconds(this.created_at),
            dueAt = Instant.fromEpochMilliseconds(this.due_at),
            completedAt = this.completed_at?.let { Instant.fromEpochMilliseconds(it) },
            priority = Priority.valueOf(this.priority),
            recurrenceRule = this.recurrence_rule_json?.let { 
                Json.decodeFromString<RecurrenceRule>(it) 
            },
            notificationSettings = Json.decodeFromString(this.notification_settings_json),
            tags = if (this.tags.isNullOrEmpty()) emptyList() else this.tags.split(","),
            deviceId = this.device_id,
            syncedAt = this.synced_at?.let { Instant.fromEpochMilliseconds(it) },
            isArchived = this.is_archived == 1L,
            isPinned = this.is_pinned == 1L,
            customSnoozeDuration = this.custom_snooze_duration
        )
    }
    
    private fun com.aura.db.NotificationInstance.toDomain(): NotificationInstance {
        return NotificationInstance(
            id = this.id,
            reminderId = this.reminder_id,
            scheduledAt = Instant.fromEpochMilliseconds(this.scheduled_at),
            sentAt = this.sent_at?.let { Instant.fromEpochMilliseconds(it) },
            dismissedAt = this.dismissed_at?.let { Instant.fromEpochMilliseconds(it) },
            snoozedAt = this.snoozed_at?.let { Instant.fromEpochMilliseconds(it) },
            snoozeDuration = this.snooze_duration,
            snoozeReason = this.snooze_reason,
            deviceId = this.device_id
        )
    }
}