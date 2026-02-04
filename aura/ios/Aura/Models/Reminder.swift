import Foundation

/// Core Reminder data model for iOS.
/// Mirrors the Kotlin Reminder class for cross-platform compatibility.
struct Reminder: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var description: String?
    let createdAt: Date
    var dueAt: Date
    var completedAt: Date?
    var priority: Priority
    var recurrenceRule: RecurrenceRule?
    var notificationSettings: NotificationSettings
    var tags: [String]
    let deviceId: String
    var syncedAt: Date?
    var isArchived: Bool
    var isPinned: Bool
    var customSnoozeDuration: Int64?
    
    init(
        id: String = UUID().uuidString,
        title: String,
        description: String? = nil,
        createdAt: Date = Date(),
        dueAt: Date,
        completedAt: Date? = nil,
        priority: Priority = .normal,
        recurrenceRule: RecurrenceRule? = nil,
        notificationSettings: NotificationSettings = NotificationSettings(),
        tags: [String] = [],
        deviceId: String = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString,
        syncedAt: Date? = nil,
        isArchived: Bool = false,
        isPinned: Bool = false,
        customSnoozeDuration: Int64? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.createdAt = createdAt
        self.dueAt = dueAt
        self.completedAt = completedAt
        self.priority = priority
        self.recurrenceRule = recurrenceRule
        self.notificationSettings = notificationSettings
        self.tags = tags
        self.deviceId = deviceId
        self.syncedAt = syncedAt
        self.isArchived = isArchived
        self.isPinned = isPinned
        self.customSnoozeDuration = customSnoozeDuration
    }
    
    var isOverdue: Bool {
        guard completedAt == nil else { return false }
        return dueAt < Date()
    }
    
    var isDone: Bool {
        completedAt != nil
    }
    
    /// Calculate next occurrence after completion for recurring reminders.
    func nextOccurrenceAfterCompletion() -> Date? {
        guard let rule = recurrenceRule, let completed = completedAt else {
            return nil
        }
        return rule.getNextOccurrence(from: completed)
    }
}

/// Priority levels for reminders.
enum Priority: String, Codable, CaseIterable {
    case low = "LOW"
    case normal = "NORMAL"
    case high = "HIGH"
    case urgent = "URGENT"
    
    var displayName: String {
        rawValue.capitalized
    }
    
    var color: Color {
        switch self {
        case .low: return Color(hex: "E0E0E0")
        case .normal: return Color(hex: "90CAF9")
        case .high: return Color(hex: "FFB74D")
        case .urgent: return Color(hex: "EF5350")
        }
    }
    
    var textColor: Color {
        switch self {
        case .low: return Color(hex: "616161")
        case .normal: return Color(hex: "0D47A1")
        case .high: return Color(hex: "E65100")
        case .urgent: return Color(hex: "C62828")
        }
    }
}

/// RFC 5545-compliant recurrence rule.
struct RecurrenceRule: Codable, Hashable {
    let ruleString: String
    let frequency: RecurrenceFrequency
    let interval: Int
    let count: Int?
    let untilDate: Date?
    let byDayOfWeek: [DayOfWeek]?
    let byDayOfMonth: [Int]?
    let byMonth: [Int]?
    let recurrenceType: RecurrenceType
    
    init(
        ruleString: String,
        frequency: RecurrenceFrequency,
        interval: Int = 1,
        count: Int? = nil,
        untilDate: Date? = nil,
        byDayOfWeek: [DayOfWeek]? = nil,
        byDayOfMonth: [Int]? = nil,
        byMonth: [Int]? = nil,
        recurrenceType: RecurrenceType = .standard
    ) {
        self.ruleString = ruleString
        self.frequency = frequency
        self.interval = interval
        self.count = count
        self.untilDate = untilDate
        self.byDayOfWeek = byDayOfWeek
        self.byDayOfMonth = byDayOfMonth
        self.byMonth = byMonth
        self.recurrenceType = recurrenceType
    }
    
    /// Calculate next occurrence based on frequency and recurrence type.
    func getNextOccurrence(from date: Date) -> Date? {
        let calendar = Calendar.current
        var nextDate: Date
        
        switch recurrenceType {
        case .standard:
            nextDate = calculateNextStandard(from: date, calendar: calendar)
        case .daysAfterCompletion:
            nextDate = calendar.date(byAdding: .day, value: interval, to: date) ?? date
        }
        
        // Check UNTIL constraint
        if let until = untilDate, nextDate > until {
            return nil
        }
        
        return nextDate
    }
    
    private func calculateNextStandard(from date: Date, calendar: Calendar) -> Date {
        switch frequency {
        case .hourly:
            return calendar.date(byAdding: .hour, value: interval, to: date) ?? date
        case .daily:
            return calendar.date(byAdding: .day, value: interval, to: date) ?? date
        case .weekly:
            return calendar.date(byAdding: .weekOfYear, value: interval, to: date) ?? date
        case .monthly:
            return calendar.date(byAdding: .month, value: interval, to: date) ?? date
        case .yearly:
            return calendar.date(byAdding: .year, value: interval, to: date) ?? date
        }
    }
}

enum RecurrenceFrequency: String, Codable {
    case hourly = "HOURLY"
    case daily = "DAILY"
    case weekly = "WEEKLY"
    case monthly = "MONTHLY"
    case yearly = "YEARLY"
}

enum RecurrenceType: String, Codable {
    case standard = "STANDARD"
    case daysAfterCompletion = "DAYS_AFTER_COMPLETION"
}

enum DayOfWeek: String, Codable {
    case sunday = "SUNDAY"
    case monday = "MONDAY"
    case tuesday = "TUESDAY"
    case wednesday = "WEDNESDAY"
    case thursday = "THURSDAY"
    case friday = "FRIDAY"
    case saturday = "SATURDAY"
}

/// Notification configuration per reminder.
struct NotificationSettings: Codable, Hashable {
    var enableNotifications: Bool
    var notifyBeforeMinutes: [Int]
    var notifyOnCompletion: Bool
    var allowSnoozeInput: Bool
    var soundEnabled: Bool
    var soundUri: String?
    var hapticEnabled: Bool
    var doNotDisturbHours: (Int, Int)?
    
    init(
        enableNotifications: Bool = true,
        notifyBeforeMinutes: [Int] = [0, 10, 1440],
        notifyOnCompletion: Bool = true,
        allowSnoozeInput: Bool = true,
        soundEnabled: Bool = true,
        soundUri: String? = nil,
        hapticEnabled: Bool = true,
        doNotDisturbHours: (Int, Int)? = nil
    ) {
        self.enableNotifications = enableNotifications
        self.notifyBeforeMinutes = notifyBeforeMinutes
        self.notifyOnCompletion = notifyOnCompletion
        self.allowSnoozeInput = allowSnoozeInput
        self.soundEnabled = soundEnabled
        self.soundUri = soundUri
        self.hapticEnabled = hapticEnabled
        self.doNotDisturbHours = doNotDisturbHours
    }
    
    // Custom Codable for tuple
    enum CodingKeys: String, CodingKey {
        case enableNotifications, notifyBeforeMinutes, notifyOnCompletion
        case allowSnoozeInput, soundEnabled, soundUri, hapticEnabled
        case dndStart, dndEnd
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enableNotifications = try container.decode(Bool.self, forKey: .enableNotifications)
        notifyBeforeMinutes = try container.decode([Int].self, forKey: .notifyBeforeMinutes)
        notifyOnCompletion = try container.decode(Bool.self, forKey: .notifyOnCompletion)
        allowSnoozeInput = try container.decode(Bool.self, forKey: .allowSnoozeInput)
        soundEnabled = try container.decode(Bool.self, forKey: .soundEnabled)
        soundUri = try container.decodeIfPresent(String.self, forKey: .soundUri)
        hapticEnabled = try container.decode(Bool.self, forKey: .hapticEnabled)
        
        if let start = try container.decodeIfPresent(Int.self, forKey: .dndStart),
           let end = try container.decodeIfPresent(Int.self, forKey: .dndEnd) {
            doNotDisturbHours = (start, end)
        } else {
            doNotDisturbHours = nil
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(enableNotifications, forKey: .enableNotifications)
        try container.encode(notifyBeforeMinutes, forKey: .notifyBeforeMinutes)
        try container.encode(notifyOnCompletion, forKey: .notifyOnCompletion)
        try container.encode(allowSnoozeInput, forKey: .allowSnoozeInput)
        try container.encode(soundEnabled, forKey: .soundEnabled)
        try container.encodeIfPresent(soundUri, forKey: .soundUri)
        try container.encode(hapticEnabled, forKey: .hapticEnabled)
        
        if let dnd = doNotDisturbHours {
            try container.encode(dnd.0, forKey: .dndStart)
            try container.encode(dnd.1, forKey: .dndEnd)
        }
    }
}

/// Notification instance for audit trail.
struct NotificationInstance: Identifiable, Codable {
    let id: String
    let reminderId: String
    let scheduledAt: Date
    var sentAt: Date?
    var dismissedAt: Date?
    var snoozedAt: Date?
    var snoozeDuration: Int64?
    var snoozeReason: String?
    let deviceId: String
}

// Import SwiftUI for Color
import SwiftUI

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}