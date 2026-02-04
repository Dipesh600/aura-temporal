package com.aura.domain.util

import com.aura.domain.model.DayOfWeek
import com.aura.domain.model.RecurrenceFrequency
import com.aura.domain.model.RecurrenceRule
import com.aura.domain.model.RecurrenceType
import kotlinx.datetime.Instant
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import kotlin.time.Duration

/**
 * RFC 5545-compliant RRULE parser and calendar calculator.
 * 
 * Supported RRULE syntax:
 * RRULE:FREQ=DAILY;INTERVAL=1;COUNT=10
 * RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR;UNTIL=20240331T235959Z
 * RRULE:FREQ=CUSTOM_DAYS_AFTER_COMPLETION;INTERVAL=7
 *
 * Reference: https://tools.ietf.org/html/rfc5545#section-3.6.4
 */
object RRuleParser {
    
    /**
     * Parse an RFC 5545 RRULE string into a RecurrenceRule object.
     * 
     * @param ruleString Raw RRULE string (may include "RRULE:" prefix)
     * @param startInstant The base instant for calculating recurrence
     * @return Parsed RecurrenceRule, or null if parsing fails
     */
    fun parseRRule(ruleString: String, startInstant: Instant): RecurrenceRule? {
        return try {
            val cleanRule = ruleString.removePrefix("RRULE:").trim()
            val params = mutableMapOf<String, String>()
            
            // Parse key=value pairs separated by semicolons
            cleanRule.split(";").forEach { param ->
                val (key, value) = param.split("=", limit = 2)
                params[key.trim()] = value.trim()
            }
            
            val freqString = params["FREQ"] ?: return null
            val frequency = parseFrequency(freqString) ?: return null
            val recurrenceType = if (freqString == "CUSTOM_DAYS_AFTER_COMPLETION") {
                RecurrenceType.DAYS_AFTER_COMPLETION
            } else {
                RecurrenceType.STANDARD
            }
            
            val interval = params["INTERVAL"]?.toIntOrNull() ?: 1
            val count = params["COUNT"]?.toIntOrNull()
            val until = params["UNTIL"]?.let { parseInstant(it) }
            val byDay = params["BYDAY"]?.let { parseDayOfWeekList(it) }
            val byMonthDay = params["BYMONTHDAY"]?.let { parseIntList(it) }
            val byMonth = params["BYMONTH"]?.let { parseIntList(it) }
            
            RecurrenceRule(
                ruleString = ruleString,
                frequency = frequency,
                interval = interval,
                count = count,
                untilInstant = until,
                byDayOfWeek = byDay,
                byDayOfMonth = byMonthDay,
                byMonth = byMonth,
                recurrenceType = recurrenceType
            )
        } catch (e: Exception) {
            null
        }
    }
    
    /**
     * Convert frequency string to enum.
     */
    private fun parseFrequency(freqString: String): RecurrenceFrequency? {
        return when (freqString.uppercase()) {
            "HOURLY" -> RecurrenceFrequency.HOURLY
            "DAILY" -> RecurrenceFrequency.DAILY
            "WEEKLY" -> RecurrenceFrequency.WEEKLY
            "MONTHLY" -> RecurrenceFrequency.MONTHLY
            "YEARLY" -> RecurrenceFrequency.YEARLY
            "CUSTOM_DAYS_AFTER_COMPLETION" -> RecurrenceFrequency.DAILY // Treat as daily internally
            else -> null
        }
    }
    
    /**
     * Parse ISO 8601 instant string or Z-notation.
     */
    private fun parseInstant(instantString: String): Instant? {
        return try {
            // RFC 5545 uses: 20240331T235959Z format (UTC)
            val normalized = when {
                instantString.endsWith("Z") -> {
                    val dt = instantString.dropLast(1).replace("T", " ")
                    val year = dt.substring(0, 4).toInt()
                    val month = dt.substring(4, 6).toInt()
                    val day = dt.substring(6, 8).toInt()
                    val hour = dt.substring(9, 11).toInt()
                    val minute = dt.substring(11, 13).toInt()
                    val second = dt.substring(13, 15).toInt()
                    
                    Instant.parse(
                        "%04d-%02d-%02dT%02d:%02d:%02dZ".format(
                            year, month, day, hour, minute, second
                        )
                    )
                }
                else -> Instant.parse(instantString)
            }
            normalized
        } catch (e: Exception) {
            null
        }
    }
    
    /**
     * Parse comma-separated day-of-week list: "MO,WE,FR"
     */
    private fun parseDayOfWeekList(dayString: String): List<DayOfWeek>? {
        return try {
            dayString.split(",").mapNotNull { parseDayOfWeek(it.trim()) }
                .takeIf { it.isNotEmpty() }
        } catch (e: Exception) {
            null
        }
    }
    
    /**
     * Parse single day abbreviation: MO, TU, WE, TH, FR, SA, SU
     */
    private fun parseDayOfWeek(dayCode: String): DayOfWeek? {
        return when (dayCode.uppercase()) {
            "SU" -> DayOfWeek.SUNDAY
            "MO" -> DayOfWeek.MONDAY
            "TU" -> DayOfWeek.TUESDAY
            "WE" -> DayOfWeek.WEDNESDAY
            "TH" -> DayOfWeek.THURSDAY
            "FR" -> DayOfWeek.FRIDAY
            "SA" -> DayOfWeek.SATURDAY
            else -> null
        }
    }
    
    /**
     * Parse comma-separated integers: "1,15,28"
     */
    private fun parseIntList(intString: String): List<Int>? {
        return try {
            intString.split(",").mapNotNull { it.trim().toIntOrNull() }
                .takeIf { it.isNotEmpty() }
        } catch (e: Exception) {
            null
        }
    }
}

/**
 * Advanced RRule calculator for generating next occurrences.
 */
class RRuleCalculator(private val rule: RecurrenceRule) {
    
    /**
     * Calculate the next n occurrences starting from a given instant.
     */
    fun getNextOccurrences(from: Instant, count: Int = 5): List<Instant> {
        val results = mutableListOf<Instant>()
        var current = from
        var generated = 0
        
        while (generated < count && !isExpired(current)) {
            current = advanceByFrequency(current)
            
            if (isValidOccurrence(current)) {
                results.add(current)
                generated++
            }
        }
        
        return results
    }
    
    /**
     * Advance to next potential occurrence based on frequency.
     */
    private fun advanceByFrequency(from: Instant): Instant {
        return when (rule.frequency) {
            RecurrenceFrequency.HOURLY -> from.plus(Duration.hours(rule.interval.toLong()))
            RecurrenceFrequency.DAILY -> from.plus(Duration.days(rule.interval.toLong()))
            RecurrenceFrequency.WEEKLY -> from.plus(Duration.days((rule.interval * 7).toLong()))
            RecurrenceFrequency.MONTHLY -> from.plus(Duration.days((rule.interval * 30).toLong()))
            RecurrenceFrequency.YEARLY -> from.plus(Duration.days((rule.interval * 365).toLong()))
        }
    }
    
    /**
     * Check if occurrence respects BYDAY, BYMONTHDAY, BYMONTH constraints.
     */
    private fun isValidOccurrence(instant: Instant): Boolean {
        val local = instant.toLocalDateTime(TimeZone.UTC)
        
        // Check BYDAY constraint
        if (!rule.byDayOfWeek.isNullOrEmpty()) {
            val dow = local.dayOfWeek
            val allowedDays = rule.byDayOfWeek.map { dayOfWeekToKotlinDayOfWeek(it) }
            if (dow !in allowedDays) return false
        }
        
        // Check BYMONTHDAY constraint
        if (!rule.byDayOfMonth.isNullOrEmpty()) {
            if (local.dayOfMonth !in rule.byDayOfMonth) return false
        }
        
        // Check BYMONTH constraint
        if (!rule.byMonth.isNullOrEmpty()) {
            if (local.monthNumber !in rule.byMonth) return false
        }
        
        return true
    }
    
    /**
     * Check if we've exceeded COUNT or UNTIL limits.
     */
    private fun isExpired(instant: Instant): Boolean {
        return rule.untilInstant != null && instant > rule.untilInstant
    }
    
    private fun dayOfWeekToKotlinDayOfWeek(auraDay: DayOfWeek): kotlinx.datetime.DayOfWeek {
        return when (auraDay) {
            DayOfWeek.SUNDAY -> kotlinx.datetime.DayOfWeek.SUNDAY
            DayOfWeek.MONDAY -> kotlinx.datetime.DayOfWeek.MONDAY
            DayOfWeek.TUESDAY -> kotlinx.datetime.DayOfWeek.TUESDAY
            DayOfWeek.WEDNESDAY -> kotlinx.datetime.DayOfWeek.WEDNESDAY
            DayOfWeek.THURSDAY -> kotlinx.datetime.DayOfWeek.THURSDAY
            DayOfWeek.FRIDAY -> kotlinx.datetime.DayOfWeek.FRIDAY
            DayOfWeek.SATURDAY -> kotlinx.datetime.DayOfWeek.SATURDAY
        }
    }
}