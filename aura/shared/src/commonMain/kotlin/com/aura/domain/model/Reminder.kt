package com.aura.domain.model

import kotlinx.datetime.Instant
import kotlinx.datetime.LocalDateTime
import kotlinx.serialization.Serializable

/**
 * Core Reminder data model with RFC 5545 RRule support.
 * Represents a single temporal task with optional recurrence.
 */
@Serializable
data class Reminder(
    val id: String,
    val title: String,
    val description: String? = null,
    val createdAt: Instant,
    val dueAt: Instant,
    val completedAt: Instant? = null,
    val priority: Priority = Priority.NORMAL,
    val recurrenceRule: RecurrenceRule? = null,
    val notificationSettings: NotificationSettings = NotificationSettings(),
    val tags: List<String> = emptyList(),
    val deviceId: String,
    val syncedAt: Instant? = null,
    val isArchived: Boolean = false,
    val isPinned: Boolean = false,
    val customSnoozeDuration: Long? = null // minutes
) {
    fun isOverdue(): Boolean = !completedAt?.isAfter(dueAt) ?: dueAt < Instant.now()
    
    fun isDone(): Boolean = completedAt != null
    
    fun nextOccurrenceAfterCompletion(): Instant? {
        return if (recurrenceRule != null && completedAt != null) {
            recurrenceRule.getNextOccurrence(completedAt)
        } else {
            null
        }
    }
}

@Serializable
enum class Priority {
    LOW, NORMAL, HIGH, URGENT
}

/**
 * RFC 5545 RRULE representation for complex recurrence patterns.
 * Supports: FREQ (hourly, daily, weekly, monthly, yearly), INTERVAL, COUNT, UNTIL, BYDAY, etc.
 *
 * Example RRULE strings:
 * - "FREQ=DAILY;INTERVAL=1" → Daily at same time
 * - "FREQ=DAILY;INTERVAL=3;UNTIL=20240331T235959Z" → Every 3 days until date
 * - "FREQ=DAILY;COUNT=10" → Daily for 10 occurrences
 * - "FREQ=WEEKLY;BYDAY=MO,WE,FR" → Monday, Wednesday, Friday each week
 * - "FREQ=CUSTOM_DAYS_AFTER_COMPLETION;INTERVAL=7" → 7 days after completion
 */
@Serializable
data class RecurrenceRule(
    val ruleString: String, // RFC 5545 format
    val frequency: RecurrenceFrequency,
    val interval: Int = 1,
    val count: Int? = null,
    val untilInstant: Instant? = null,
    val byDayOfWeek: List<DayOfWeek>? = null,
    val byDayOfMonth: List<Int>? = null,
    val byMonth: List<Int>? = null,
    val recurrenceType: RecurrenceType = RecurrenceType.STANDARD
) {
    /**
     * Calculate next occurrence based on frequency and recurrence type.
     * For CUSTOM_DAYS_AFTER_COMPLETION, compute relative to the given base time.
     */
    fun getNextOccurrence(fromInstant: Instant): Instant? {
        return when (recurrenceType) {
            RecurrenceType.STANDARD -> calculateNextStandardOccurrence(fromInstant)
            RecurrenceType.DAYS_AFTER_COMPLETION -> calculateDaysAfterCompletion(fromInstant)
        }
    }
    
    private fun calculateNextStandardOccurrence(fromInstant: Instant): Instant? {
        // Advanced RRule parsing and calculation
        // This would leverage an RRule engine library or custom implementation
        // For now, basic frequency-based calculation:
        val nextTime = when (frequency) {
            RecurrenceFrequency.HOURLY -> {
                // Add interval hours
                fromInstant.plus(
                    kotlin.time.Duration.hours((interval).toLong())
                )
            }
            RecurrenceFrequency.DAILY -> {
                // Add interval days
                fromInstant.plus(
                    kotlin.time.Duration.days((interval).toLong())
                )
            }
            RecurrenceFrequency.WEEKLY -> {
                // Add interval weeks
                fromInstant.plus(
                    kotlin.time.Duration.days((interval * 7).toLong())
                )
            }
            RecurrenceFrequency.MONTHLY -> {
                // Add interval months (simplified)
                fromInstant.plus(
                    kotlin.time.Duration.days((interval * 30).toLong())
                )
            }
            RecurrenceFrequency.YEARLY -> {
                // Add interval years (simplified)
                fromInstant.plus(
                    kotlin.time.Duration.days((interval * 365).toLong())
                )
            }
        }
        
        // Check COUNT and UNTIL constraints
        return if (count != null && count <= 0) {
            null // No more occurrences
        } else if (untilInstant != null && nextTime > untilInstant) {
            null // Past the UNTIL date
        } else {
            nextTime
        }
    }
    
    private fun calculateDaysAfterCompletion(fromInstant: Instant): Instant {
        // For custom recurrence: n days after completion
        return fromInstant.plus(
            kotlin.time.Duration.days((interval).toLong())
        )
    }
}

@Serializable
enum class RecurrenceFrequency {
    HOURLY, DAILY, WEEKLY, MONTHLY, YEARLY
}

@Serializable
enum class RecurrenceType {
    STANDARD, // Traditional RFC 5545 recurrence
    DAYS_AFTER_COMPLETION // Custom: repeat n days after task completion
}

@Serializable
enum class DayOfWeek {
    SUNDAY, MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY
}

/**
 * Notification configuration per Reminder.
 * Controls iOS UNTextInputNotificationAction and Android RemoteInput behavior.
 */
@Serializable
data class NotificationSettings(
    val enableNotifications: Boolean = true,
    val notifyBeforeMinutes: List<Int> = listOf(0, 10, 1440), // at due time, 10 min before, 1 day before
    val notifyOnCompletion: Boolean = true,
    val allowSnoozeInput: Boolean = true, // Enable "Sam Beckman Snooze" feature
    val soundEnabled: Boolean = true,
    val soundUri: String? = null,
    val hapticEnabled: Boolean = true,
    val doNotDisturbHours: Pair<Int, Int>? = null // 24-hour format (e.g., 22 to 8 = 10 PM to 8 AM)
)

/**
 * Represents a single notification instance for a reminder.
 * Used to track individual notification sends and cancellations.
 */
@Serializable
data class NotificationInstance(
    val id: String, // Unique notification ID
    val reminderId: String,
    val scheduledAt: Instant,
    val sentAt: Instant? = null,
    val dismissedAt: Instant? = null,
    val snoozedAt: Instant? = null,
    val snoozeDuration: Long? = null, // minutes
    val snoozeReason: String? = null, // Custom snooze input from user
    val deviceId: String
)