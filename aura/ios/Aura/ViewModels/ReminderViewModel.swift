import Foundation
import Combine
import SwiftUI

/// ViewModel for Reminder management in SwiftUI.
/// Uses Combine for reactive state management.
@MainActor
class ReminderViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var reminders: [Reminder] = []
    @Published var activeReminders: [Reminder] = []
    @Published var completedReminders: [Reminder] = []
    @Published var pinnedReminders: [Reminder] = []
    
    @Published var selectedReminder: Reminder?
    @Published var searchQuery: String = ""
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    
    // MARK: - Private Properties
    
    private var allReminders: [Reminder] = []
    private var cancellables = Set<AnyCancellable>()
    private let reminderStorage = ReminderStorage.shared
    private let notificationManager = NotificationManager.shared
    
    // MARK: - Initialization
    
    init() {
        setupSearchObserver()
        setupNotificationObservers()
        loadReminders()
    }
    
    // MARK: - Setup
    
    private func setupSearchObserver() {
        $searchQuery
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] query in
                self?.filterReminders(query: query)
            }
            .store(in: &cancellables)
    }
    
    private func setupNotificationObservers() {
        NotificationCenter.default.publisher(for: .reminderSnoozed)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let reminderId = notification.userInfo?["reminderId"] as? String,
                      let duration = notification.userInfo?["duration"] as? Int else { return }
                Task {
                    await self?.snoozeReminder(id: reminderId, durationMinutes: duration)
                }
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .reminderDismissed)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let reminderId = notification.userInfo?["reminderId"] as? String else { return }
                print("[ViewModel] Reminder dismissed: \(reminderId)")
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .reminderCompleted)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard let reminderId = notification.userInfo?["reminderId"] as? String else { return }
                Task {
                    await self?.completeReminder(id: reminderId)
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - CRUD Operations
    
    /// Load all reminders from storage.
    func loadReminders() {
        isLoading = true
        
        Task {
            do {
                allReminders = try await reminderStorage.loadReminders()
                updateFilteredReminders()
                isLoading = false
            } catch {
                errorMessage = "Failed to load reminders: \(error.localizedDescription)"
                isLoading = false
            }
        }
    }
    
    /// Create a new reminder.
    func createReminder(
        title: String,
        description: String? = nil,
        dueAt: Date,
        rrule: String? = nil,
        priority: Priority = .normal,
        tags: [String] = []
    ) async {
        isLoading = true
        
        let reminder = Reminder(
            title: title,
            description: description,
            dueAt: dueAt,
            priority: priority,
            recurrenceRule: rrule.flatMap { RRuleParser.parse($0, startDate: dueAt) },
            tags: tags
        )
        
        do {
            try await reminderStorage.saveReminder(reminder)
            allReminders.append(reminder)
            updateFilteredReminders()
            
            // Schedule notification
            try await notificationManager.scheduleNotification(for: reminder)
            
            errorMessage = nil
            isLoading = false
        } catch {
            errorMessage = "Failed to create reminder: \(error.localizedDescription)"
            isLoading = false
        }
    }
    
    /// Complete a reminder and optionally schedule next recurrence.
    func completeReminder(id: String) async {
        guard let index = allReminders.firstIndex(where: { $0.id == id }) else { return }
        
        var reminder = allReminders[index]
        reminder.completedAt = Date()
        allReminders[index] = reminder
        
        do {
            try await reminderStorage.saveReminder(reminder)
            
            // Cancel pending notifications
            await notificationManager.cancelNotifications(for: id)
            
            // Create next occurrence if recurring
            if let nextDate = reminder.nextOccurrenceAfterCompletion() {
                var nextReminder = reminder
                nextReminder = Reminder(
                    title: reminder.title,
                    description: reminder.description,
                    dueAt: nextDate,
                    priority: reminder.priority,
                    recurrenceRule: reminder.recurrenceRule,
                    tags: reminder.tags
                )
                
                try await reminderStorage.saveReminder(nextReminder)
                allReminders.append(nextReminder)
                try await notificationManager.scheduleNotification(for: nextReminder)
            }
            
            updateFilteredReminders()
            errorMessage = nil
        } catch {
            errorMessage = "Failed to complete reminder: \(error.localizedDescription)"
        }
    }
    
    /// Snooze a reminder by custom duration.
    func snoozeReminder(id: String, durationMinutes: Int) async {
        guard let index = allReminders.firstIndex(where: { $0.id == id }) else { return }
        
        var reminder = allReminders[index]
        reminder.dueAt = Date().addingTimeInterval(Double(durationMinutes * 60))
        reminder.customSnoozeDuration = Int64(durationMinutes)
        allReminders[index] = reminder
        
        do {
            try await reminderStorage.saveReminder(reminder)
            try await notificationManager.scheduleNotification(for: reminder)
            
            updateFilteredReminders()
            errorMessage = nil
        } catch {
            errorMessage = "Failed to snooze reminder: \(error.localizedDescription)"
        }
    }
    
    /// Delete a reminder permanently.
    func deleteReminder(id: String) async {
        guard let index = allReminders.firstIndex(where: { $0.id == id }) else { return }
        
        let reminder = allReminders[index]
        allReminders.remove(at: index)
        
        do {
            try await reminderStorage.deleteReminder(id: id)
            await notificationManager.cancelNotifications(for: id)
            
            updateFilteredReminders()
            errorMessage = nil
        } catch {
            errorMessage = "Failed to delete reminder: \(error.localizedDescription)"
        }
    }
    
    /// Archive a reminder (soft delete).
    func archiveReminder(id: String) async {
        guard let index = allReminders.firstIndex(where: { $0.id == id }) else { return }
        
        var reminder = allReminders[index]
        reminder.isArchived = true
        allReminders[index] = reminder
        
        do {
            try await reminderStorage.saveReminder(reminder)
            await notificationManager.cancelNotifications(for: id)
            
            updateFilteredReminders()
            errorMessage = nil
        } catch {
            errorMessage = "Failed to archive reminder: \(error.localizedDescription)"
        }
    }
    
    /// Pin/unpin a reminder.
    func setPinned(id: String, isPinned: Bool) async {
        guard let index = allReminders.firstIndex(where: { $0.id == id }) else { return }
        
        var reminder = allReminders[index]
        reminder.isPinned = isPinned
        allReminders[index] = reminder
        
        do {
            try await reminderStorage.saveReminder(reminder)
            updateFilteredReminders()
            errorMessage = nil
        } catch {
            errorMessage = "Failed to update reminder: \(error.localizedDescription)"
        }
    }
    
    // MARK: - Filtering
    
    private func filterReminders(query: String) {
        if query.isEmpty {
            updateFilteredReminders()
        } else {
            let lowercaseQuery = query.lowercased()
            reminders = allReminders.filter {
                !$0.isArchived &&
                ($0.title.lowercased().contains(lowercaseQuery) ||
                 ($0.description?.lowercased().contains(lowercaseQuery) ?? false) ||
                 $0.tags.contains { $0.lowercased().contains(lowercaseQuery) })
            }
        }
    }
    
    private func updateFilteredReminders() {
        let nonArchived = allReminders.filter { !$0.isArchived }
        
        reminders = nonArchived.sorted { $0.dueAt < $1.dueAt }
        activeReminders = nonArchived.filter { $0.completedAt == nil }.sorted { $0.dueAt < $1.dueAt }
        completedReminders = nonArchived.filter { $0.completedAt != nil }.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        pinnedReminders = nonArchived.filter { $0.isPinned }.sorted { $0.dueAt < $1.dueAt }
    }
    
    // MARK: - Helpers
    
    func clearError() {
        errorMessage = nil
    }
}

// MARK: - RRule Parser

/// Simple RFC 5545 RRule parser for iOS.
struct RRuleParser {
    static func parse(_ ruleString: String, startDate: Date) -> RecurrenceRule? {
        let cleanRule = ruleString.replacingOccurrences(of: "RRULE:", with: "").trimmingCharacters(in: .whitespaces)
        
        var params: [String: String] = [:]
        for part in cleanRule.split(separator: ";") {
            let keyValue = part.split(separator: "=", maxSplits: 1)
            if keyValue.count == 2 {
                params[String(keyValue[0])] = String(keyValue[1])
            }
        }
        
        guard let freqString = params["FREQ"],
              let frequency = parseFrequency(freqString) else {
            return nil
        }
        
        let interval = Int(params["INTERVAL"] ?? "1") ?? 1
        let count = params["COUNT"].flatMap { Int($0) }
        let until = params["UNTIL"].flatMap { parseDate($0) }
        
        let recurrenceType: RecurrenceType = freqString == "CUSTOM_DAYS_AFTER_COMPLETION"
            ? .daysAfterCompletion
            : .standard
        
        return RecurrenceRule(
            ruleString: ruleString,
            frequency: frequency,
            interval: interval,
            count: count,
            untilDate: until,
            recurrenceType: recurrenceType
        )
    }
    
    private static func parseFrequency(_ string: String) -> RecurrenceFrequency? {
        switch string.uppercased() {
        case "HOURLY": return .hourly
        case "DAILY", "CUSTOM_DAYS_AFTER_COMPLETION": return .daily
        case "WEEKLY": return .weekly
        case "MONTHLY": return .monthly
        case "YEARLY": return .yearly
        default: return nil
        }
    }
    
    private static func parseDate(_ string: String) -> Date? {
        // Parse YYYYMMDDTHHMMSSZ format
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.date(from: string)
    }
}