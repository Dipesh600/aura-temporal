package com.aura.ui.viewmodel

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.aura.data.repository.AndroidReminderRepository
import com.aura.domain.model.Reminder
import com.aura.domain.model.NotificationInstance
import com.aura.domain.model.Priority
import com.aura.domain.usecase.CompleteReminderUseCase
import com.aura.domain.usecase.CreateReminderUseCase
import com.aura.domain.usecase.DeleteReminderUseCase
import com.aura.domain.usecase.GetUpcomingRemindersUseCase
import com.aura.domain.usecase.SearchRemindersUseCase
import com.aura.domain.usecase.SetReminderPinnedUseCase
import com.aura.domain.usecase.SnoozeReminderUseCase
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.datetime.Clock
import kotlinx.datetime.Instant
import kotlin.time.Duration.Companion.days

/**
 * ViewModel for Reminder management in Jetpack Compose.
 * Bridges domain logic with UI state.
 */
class ReminderViewModel(
    context: Context
) : ViewModel() {
    
    private val reminderRepository = AndroidReminderRepository(context)
    
    // Use cases
    private val createReminderUseCase = CreateReminderUseCase(
        reminderRepository = reminderRepository,
        syncRepository = DummySyncRepository(),
        deviceId = android.provider.Settings.Secure.getString(
            context.contentResolver,
            android.provider.Settings.Secure.ANDROID_ID
        )
    )
    
    private val completeReminderUseCase = CompleteReminderUseCase(
        reminderRepository = reminderRepository,
        syncRepository = DummySyncRepository()
    )
    
    private val deleteReminderUseCase = DeleteReminderUseCase(
        reminderRepository = reminderRepository,
        syncRepository = DummySyncRepository()
    )
    
    private val snoozeReminderUseCase = SnoozeReminderUseCase(
        reminderRepository = reminderRepository
    )
    
    private val getUpcomingRemindersUseCase = GetUpcomingRemindersUseCase(
        reminderRepository = reminderRepository
    )
    
    private val searchRemindersUseCase = SearchRemindersUseCase(
        reminderRepository = reminderRepository
    )
    
    private val setPinnedUseCase = SetReminderPinnedUseCase(
        reminderRepository = reminderRepository
    )
    
    // UI State
    private val _reminders = MutableStateFlow<List<Reminder>>(emptyList())
    val reminders: StateFlow<List<Reminder>> = _reminders.asStateFlow()
    
    private val _selectedReminder = MutableStateFlow<Reminder?>(null)
    val selectedReminder: StateFlow<Reminder?> = _selectedReminder.asStateFlow()
    
    private val _isLoading = MutableStateFlow(false)
    val isLoading: StateFlow<Boolean> = _isLoading.asStateFlow()
    
    private val _errorMessage = MutableStateFlow<String?>(null)
    val errorMessage: StateFlow<String?> = _errorMessage.asStateFlow()
    
    private val _searchQuery = MutableStateFlow("")
    val searchQuery: StateFlow<String> = _searchQuery.asStateFlow()
    
    init {
        loadReminders()
    }
    
    fun loadReminders() {
        viewModelScope.launch {
            _isLoading.value = true
            try {
                getUpcomingRemindersUseCase().collect { reminders ->
                    _reminders.value = reminders
                }
            } catch (e: Exception) {
                _errorMessage.value = "Failed to load reminders: ${e.message}"
            } finally {
                _isLoading.value = false
            }
        }
    }
    
    fun createReminder(
        title: String,
        description: String? = null,
        dueAt: Instant,
        rrule: String? = null,
        priority: Priority = Priority.NORMAL,
        tags: List<String> = emptyList()
    ) {
        viewModelScope.launch {
            _isLoading.value = true
            try {
                createReminderUseCase(
                    title = title,
                    description = description,
                    dueAt = dueAt,
                    recurrenceRuleString = rrule,
                    priority = priority,
                    tags = tags
                ).onSuccess { reminder ->
                    _errorMessage.value = null
                    loadReminders()
                }.onFailure { error ->
                    _errorMessage.value = "Failed to create reminder: ${error.message}"
                }
            } finally {
                _isLoading.value = false
            }
        }
    }
    
    fun completeReminder(reminderId: String) {
        viewModelScope.launch {
            try {
                completeReminderUseCase(reminderId).onSuccess {
                    _errorMessage.value = null
                    loadReminders()
                }.onFailure { error ->
                    _errorMessage.value = "Failed to complete reminder: ${error.message}"
                }
            } catch (e: Exception) {
                _errorMessage.value = "Error: ${e.message}"
            }
        }
    }
    
    fun deleteReminder(reminderId: String) {
        viewModelScope.launch {
            try {
                deleteReminderUseCase(reminderId).onSuccess {
                    _errorMessage.value = null
                    loadReminders()
                }.onFailure { error ->
                    _errorMessage.value = "Failed to delete reminder: ${error.message}"
                }
            } catch (e: Exception) {
                _errorMessage.value = "Error: ${e.message}"
            }
        }
    }
    
    fun snoozeReminder(reminderId: String, durationMinutes: Long) {
        viewModelScope.launch {
            try {
                snoozeReminderUseCase(reminderId, durationMinutes).onSuccess {
                    _errorMessage.value = null
                    loadReminders()
                }.onFailure { error ->
                    _errorMessage.value = "Failed to snooze: ${error.message}"
                }
            } catch (e: Exception) {
                _errorMessage.value = "Error: ${e.message}"
            }
        }
    }
    
    fun setPinned(reminderId: String, isPinned: Boolean) {
        viewModelScope.launch {
            try {
                setPinnedUseCase(reminderId, isPinned).onSuccess {
                    _errorMessage.value = null
                    loadReminders()
                }.onFailure { error ->
                    _errorMessage.value = "Failed to update reminder: ${error.message}"
                }
            } catch (e: Exception) {
                _errorMessage.value = "Error: ${e.message}"
            }
        }
    }
    
    fun selectReminder(reminder: Reminder) {
        _selectedReminder.value = reminder
    }
    
    fun clearSelection() {
        _selectedReminder.value = null
    }
    
    fun searchReminders(query: String) {
        _searchQuery.value = query
        viewModelScope.launch {
            if (query.isBlank()) {
                loadReminders()
            } else {
                try {
                    searchRemindersUseCase(query).collect { results ->
                        _reminders.value = results
                    }
                } catch (e: Exception) {
                    _errorMessage.value = "Search failed: ${e.message}"
                }
            }
        }
    }
    
    fun clearError() {
        _errorMessage.value = null
    }
}

/**
 * Dummy SyncRepository implementation for now.
 * Will be replaced with real Firebase implementation.
 */
private class DummySyncRepository : com.aura.data.repository.SyncRepository {
    override suspend fun registerDevice(
        deviceId: String,
        deviceName: String,
        fcmToken: String,
        platform: String,
        osVersion: String,
        appVersion: String
    ): Result<Unit> = Result.success(Unit)
    
    override suspend fun markSynced(
        entityType: String,
        entityId: String,
        syncedToDevices: List<String>
    ): Result<Unit> = Result.success(Unit)
    
    override fun getPendingSyncItems() = kotlinx.coroutines.flow.emptyFlow<com.aura.data.repository.SyncItem>()
    
    override suspend fun markSyncItemSent(syncId: String): Result<Unit> = Result.success(Unit)
}