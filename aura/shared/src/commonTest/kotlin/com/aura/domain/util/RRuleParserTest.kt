package com.aura.domain.util

import com.aura.domain.model.DayOfWeek
import com.aura.domain.model.RecurrenceFrequency
import com.aura.domain.model.RecurrenceType
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlinx.datetime.Instant

class RRuleParserTest {
    
    @Test
    fun testParsingDailyRecurrence() {
        val ruleString = "FREQ=DAILY;INTERVAL=1"
        val baseInstant = Instant.parse("2024-01-15T10:00:00Z")
        
        val rule = RRuleParser.parseRRule(ruleString, baseInstant)
        
        assertNotNull(rule)
        assertEquals(RecurrenceFrequency.DAILY, rule.frequency)
        assertEquals(1, rule.interval)
        assertEquals(RecurrenceType.STANDARD, rule.recurrenceType)
    }
    
    @Test
    fun testParsingWeeklyWithDays() {
        val ruleString = "FREQ=WEEKLY;BYDAY=MO,WE,FR"
        val baseInstant = Instant.parse("2024-01-15T10:00:00Z")
        
        val rule = RRuleParser.parseRRule(ruleString, baseInstant)
        
        assertNotNull(rule)
        assertEquals(RecurrenceFrequency.WEEKLY, rule.frequency)
        assertNotNull(rule.byDayOfWeek)
        assertEquals(3, rule.byDayOfWeek!!.size)
        assertEquals(
            setOf(DayOfWeek.MONDAY, DayOfWeek.WEDNESDAY, DayOfWeek.FRIDAY),
            rule.byDayOfWeek!!.toSet()
        )
    }
    
    @Test
    fun testParsingWithCount() {
        val ruleString = "FREQ=DAILY;COUNT=10"
        val baseInstant = Instant.parse("2024-01-15T10:00:00Z")
        
        val rule = RRuleParser.parseRRule(ruleString, baseInstant)
        
        assertNotNull(rule)
        assertEquals(10, rule.count)
    }
    
    @Test
    fun testParsingWithUntil() {
        val ruleString = "FREQ=DAILY;UNTIL=20240331T235959Z"
        val baseInstant = Instant.parse("2024-01-15T10:00:00Z")
        
        val rule = RRuleParser.parseRRule(ruleString, baseInstant)
        
        assertNotNull(rule)
        assertNotNull(rule.untilInstant)
        assertEquals(Instant.parse("2024-03-31T23:59:59Z"), rule.untilInstant)
    }
    
    @Test
    fun testParsingCustomDaysAfterCompletion() {
        val ruleString = "FREQ=CUSTOM_DAYS_AFTER_COMPLETION;INTERVAL=7"
        val baseInstant = Instant.parse("2024-01-15T10:00:00Z")
        
        val rule = RRuleParser.parseRRule(ruleString, baseInstant)
        
        assertNotNull(rule)
        assertEquals(RecurrenceType.DAYS_AFTER_COMPLETION, rule.recurrenceType)
        assertEquals(7, rule.interval)
    }
    
    @Test
    fun testParsingInvalidRule() {
        val ruleString = "INVALID_RULE"
        val baseInstant = Instant.parse("2024-01-15T10:00:00Z")
        
        val rule = RRuleParser.parseRRule(ruleString, baseInstant)
        
        assertNull(rule)
    }
    
    @Test
    fun testRRuleStringWithPrefix() {
        val ruleString = "RRULE:FREQ=DAILY;INTERVAL=1"
        val baseInstant = Instant.parse("2024-01-15T10:00:00Z")
        
        val rule = RRuleParser.parseRRule(ruleString, baseInstant)
        
        assertNotNull(rule)
        assertEquals(RecurrenceFrequency.DAILY, rule.frequency)
    }
}

class RRuleCalculatorTest {
    
    @Test
    fun testGetNextDailyOccurrences() {
        val rule = RRuleParser.parseRRule(
            "FREQ=DAILY;INTERVAL=1",
            Instant.parse("2024-01-15T10:00:00Z")
        )!!
        
        val calculator = RRuleCalculator(rule)
        val from = Instant.parse("2024-01-15T10:00:00Z")
        
        val next = calculator.getNextOccurrences(from, count = 5)
        
        assertEquals(5, next.size)
        // Each should be 1 day apart
        for (i in 0 until next.size - 1) {
            val duration = next[i + 1].minus(next[i])
            assertEquals(kotlin.time.Duration.days(1), duration)
        }
    }
    
    @Test
    fun testGetNextWeeklyOccurrences() {
        val rule = RRuleParser.parseRRule(
            "FREQ=WEEKLY;INTERVAL=1",
            Instant.parse("2024-01-15T10:00:00Z")
        )!!
        
        val calculator = RRuleCalculator(rule)
        val from = Instant.parse("2024-01-15T10:00:00Z")
        
        val next = calculator.getNextOccurrences(from, count = 3)
        
        assertEquals(3, next.size)
        // Each should be 7 days apart
        for (i in 0 until next.size - 1) {
            val duration = next[i + 1].minus(next[i])
            assertEquals(kotlin.time.Duration.days(7), duration)
        }
    }
}