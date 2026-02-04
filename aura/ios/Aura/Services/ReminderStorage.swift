import Foundation

/// Local storage for reminders using UserDefaults and file-based persistence.
/// In production, this would be replaced with SQLite via KMP bridge.
actor ReminderStorage {
    
    static let shared = ReminderStorage()
    
    private let fileManager = FileManager.default
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    
    private var remindersFileURL: URL {
        let documentsDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documentsDirectory.appendingPathComponent("reminders.json")
    }
    
    private var notificationsFileURL: URL {
        let documentsDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documentsDirectory.appendingPathComponent("notifications.json")
    }
    
    // MARK: - Reminder Operations
    
    /// Load all reminders from storage.
    func loadReminders() async throws -> [Reminder] {
        guard fileManager.fileExists(atPath: remindersFileURL.path) else {
            return []
        }
        
        let data = try Data(contentsOf: remindersFileURL)
        return try decoder.decode([Reminder].self, from: data)
    }
    
    /// Save a reminder (create or update).
    func saveReminder(_ reminder: Reminder) async throws {
        var reminders = try await loadReminders()
        
        if let index = reminders.firstIndex(where: { $0.id == reminder.id }) {
            reminders[index] = reminder
        } else {
            reminders.append(reminder)
        }
        
        let data = try encoder.encode(reminders)
        try data.write(to: remindersFileURL)
    }
    
    /// Delete a reminder by ID.
    func deleteReminder(id: String) async throws {
        var reminders = try await loadReminders()
        reminders.removeAll { $0.id == id }
        
        let data = try encoder.encode(reminders)
        try data.write(to: remindersFileURL)
    }
    
    /// Save multiple reminders (bulk operation).
    func saveReminders(_ reminders: [Reminder]) async throws {
        let data = try encoder.encode(reminders)
        try data.write(to: remindersFileURL)
    }
    
    /// Get reminder by ID.
    func getReminder(id: String) async throws -> Reminder? {
        let reminders = try await loadReminders()
        return reminders.first { $0.id == id }
    }
    
    /// Search reminders by query.
    func searchReminders(query: String) async throws -> [Reminder] {
        let reminders = try await loadReminders()
        let lowercaseQuery = query.lowercased()
        
        return reminders.filter {
            !$0.isArchived &&
            ($0.title.lowercased().contains(lowercaseQuery) ||
             ($0.description?.lowercased().contains(lowercaseQuery) ?? false))
        }
    }
    
    /// Get active (non-completed) reminders.
    func getActiveReminders() async throws -> [Reminder] {
        let reminders = try await loadReminders()
        return reminders.filter { !$0.isArchived && $0.completedAt == nil }
            .sorted { $0.dueAt < $1.dueAt }
    }
    
    /// Get completed reminders.
    func getCompletedReminders() async throws -> [Reminder] {
        let reminders = try await loadReminders()
        return reminders.filter { $0.completedAt != nil }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }
    
    /// Get pinned reminders.
    func getPinnedReminders() async throws -> [Reminder] {
        let reminders = try await loadReminders()
        return reminders.filter { !$0.isArchived && $0.isPinned }
            .sorted { $0.dueAt < $1.dueAt }
    }
    
    /// Get reminders due in range.
    func getRemindersDueInRange(start: Date, end: Date) async throws -> [Reminder] {
        let reminders = try await loadReminders()
        return reminders.filter {
            !$0.isArchived &&
            $0.dueAt >= start &&
            $0.dueAt <= end
        }.sorted { $0.dueAt < $1.dueAt }
    }
    
    /// Clear old completed reminders.
    func clearOldCompletedReminders(before date: Date) async throws {
        var reminders = try await loadReminders()
        reminders.removeAll {
            guard let completedAt = $0.completedAt else { return false }
            return completedAt < date
        }
        
        try await saveReminders(reminders)
    }
    
    // MARK: - Notification Instance Operations
    
    /// Load all notification instances.
    func loadNotificationInstances() async throws -> [NotificationInstance] {
        guard fileManager.fileExists(atPath: notificationsFileURL.path) else {
            return []
        }
        
        let data = try Data(contentsOf: notificationsFileURL)
        return try decoder.decode([NotificationInstance].self, from: data)
    }
    
    /// Save a notification instance.
    func saveNotificationInstance(_ instance: NotificationInstance) async throws {
        var instances = try await loadNotificationInstances()
        
        if let index = instances.firstIndex(where: { $0.id == instance.id }) {
            instances[index] = instance
        } else {
            instances.append(instance)
        }
        
        let data = try encoder.encode(instances)
        try data.write(to: notificationsFileURL)
    }
    
    /// Get pending notifications for a reminder.
    func getPendingNotifications(for reminderId: String) async throws -> [NotificationInstance] {
        let instances = try await loadNotificationInstances()
        return instances.filter { $0.reminderId == reminderId && $0.dismissedAt == nil }
    }
}