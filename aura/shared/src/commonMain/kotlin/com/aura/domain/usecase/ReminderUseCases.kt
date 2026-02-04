package com.aura.domain.usecase

import com.aura.data.repository.ReminderRepository
import com.aura.data.repository.SyncRepository
import com.aura.domain.model.Reminder
import com.aura.domain.model.RecurrenceRule
import com.aura.domain.util.RRuleCalculator
import com.aura.domain.util.RRuleParser
import kotlinx.datetime.Clock
import kotlinx.datetime.Instant
import kotlin.uuid.Uuid

/**
 * Core use cases for Reminder management.
 * Orchestrates repository operations and business logic.
 */
class CreateReminderUseCase(
    private val reminderRepository: ReminderRepository,
    private val syncRepository: SyncRepository,
    private val deviceId: String
) {
    suspend operator fun invoke(
        title: String,
        description: String? = null,
        dueAt: Instant,
        recurrenceRuleString: String? = null,
        priority: com.aura.domain.model.Priority = com.aura.domain.model.Priority.NORMAL,
        tags: List<String> = emptyList(),
        isPinned: Boolean = false
    ): Result<Reminder> = runCatching {
        val reminder = Reminder(
            id = Uuid.random().toString(),
            title = title,
            description = description,
            createdAt = Clock.System.now(),
            dueAt = dueAt,
            priority = priority,
            recurrenceRule = recurrenceRuleString?.let {
                RRuleParser.parseRRule(it, dueAt)
            },
            tags = tags,
            deviceId = deviceId,
            isPinned = isPinned
        )
        
        reminderRepository.upsertReminder(reminder).getOrThrow()
        syncRepository.markSynced("reminder", reminder.id, emptyList())
        
        reminder
    }
}

/**
 * Complete a reminder and optionally schedule next recurrence.
 */
class CompleteReminderUseCase(
    private val reminderRepository: ReminderRepository,
    private val syncRepository: SyncRepository
) {
    suspend operator fun invoke(
        reminderId: String,
        createRecurrence: Boolean = true
    ): Result<Reminder?> = runCatching {
        val now = Clock.System.now()
        
        reminderRepository.completeReminder(reminderId, now).getOrThrow()
        
        val reminder = reminderRepository.getReminderById(reminderId).getOrThrow()
        
        // If recurring and user wants auto-recurrence, create next occurrence
        if (createRecurrence && reminder != null && reminder.recurrenceRule != null) {
            val nextOccurrence = reminder.recurrenceRule.getNextOccurrence(now)
            if (nextOccurrence != null) {
                val nextReminder = reminder.copy(
                    id = Uuid.random().toString(),
                    createdAt = now,
                    dueAt = nextOccurrence,
                    completedAt = null,
                    syncedAt = null
                )
                reminderRepository.upsertReminder(nextReminder).getOrThrow()
                syncRepository.markSynced("reminder", nextReminder.id, emptyList())
            }
        }
        
        reminder
    }
}

/**
 * Snooze a reminder by custom duration.
 * Implements "Sam Beckman Snooze" pattern.
 */
class SnoozeReminderUseCase(
    private val reminderRepository: ReminderRepository
) {
    suspend operator fun invoke(
        reminderId: String,
        durationMinutes: Long,
        reason: String? = null
    ): Result<Reminder?> = runCatching {
        val reminder = reminderRepository.getReminderById(reminderId).getOrThrow()
        
        if (reminder != null) {
            val newDueAt = reminder.dueAt.plus(
                kotlin.time.Duration.minutes(durationMinutes)
            )
            
            val updated = reminder.copy(
                dueAt = newDueAt,
                customSnoozeDuration = durationMinutes,
                syncedAt = null
            )
            
            reminderRepository.upsertReminder(updated).getOrThrow()
        }
        
        reminder
    }
}

/**
 * Get all reminders due soon, sorted by priority and time.
 */
class GetUpcomingRemindersUseCase(
    private val reminderRepository: ReminderRepository
) {
    operator fun invoke() = reminderRepository.getActiveReminders()
}

/**
 * Sync a reminder change across devices via FCM.
 */
class SyncReminderChangeUseCase(
    private val syncRepository: SyncRepository
) {
    suspend operator fun invoke(
        entityType: String,
        entityId: String,
        operation: String,
        targetDevices: List<String>
    ): Result<Unit> = runCatching {
        syncRepository.markSynced(entityType, entityId, targetDevices)
    }
}

/**
 * Calculate next occurrences for an RRule.
 */
class GetNextOccurrencesUseCase {
    operator fun invoke(
        recurrenceRule: RecurrenceRule,
        from: Instant,
        count: Int = 5
    ): List<Instant> {
        val calculator = RRuleCalculator(recurrenceRule)
        return calculator.getNextOccurrences(from, count)
    }
}

/**
 * Archive a reminder (soft delete).
 */
class ArchiveReminderUseCase(
    private val reminderRepository: ReminderRepository
) {
    suspend operator fun invoke(reminderId: String): Result<Unit> =
        reminderRepository.archiveReminder(reminderId)
}

/**
 * Delete a reminder permanently.
 */
class DeleteReminderUseCase(
    private val reminderRepository: ReminderRepository,
    private val syncRepository: SyncRepository
) {
    suspend operator fun invoke(reminderId: String): Result<Unit> = runCatching {
        reminderRepository.deleteReminder(reminderId).getOrThrow()
        syncRepository.markSynced("reminder", reminderId, emptyList())
    }
}

/**
 * Pin/unpin reminder for quick access.
 */
class SetReminderPinnedUseCase(
    private val reminderRepository: ReminderRepository
) {
    suspend operator fun invoke(reminderId: String, isPinned: Boolean): Result<Unit> =
        reminderRepository.setPinned(reminderId, isPinned)
}

/**
 * Search reminders by query.
 */
class SearchRemindersUseCase(
    private val reminderRepository: ReminderRepository
) {
    operator fun invoke(query: String) = reminderRepository.searchReminders(query)
}

/**
 * Get reminders due within a specific time window.
 */
class GetRemindersByTimeWindowUseCase(
    private val reminderRepository: ReminderRepository
) {
    operator fun invoke(start: Instant, end: Instant) =
        reminderRepository.getRemindersDueInRange(start, end)
}