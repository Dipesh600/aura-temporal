import SwiftUI

/// Detail view for a reminder with edit and action capabilities.
struct ReminderDetailView: View {
    
    @EnvironmentObject var viewModel: ReminderViewModel
    @Environment(\.dismiss) var dismiss
    
    let reminder: Reminder
    
    @State private var showingSnoozeSheet = false
    @State private var customSnoozeDuration: String = "30"
    @State private var showingDeleteConfirmation = false
    
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        return formatter
    }()
    
    var body: some View {
        NavigationView {
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [
                        Color(hex: "667EEA"),
                        Color(hex: "764BA2")
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        // Header Card
                        headerCard
                        
                        // Details Card
                        detailsCard
                        
                        // Actions Card
                        if !reminder.isDone {
                            actionsCard
                        }
                        
                        // Recurrence Info
                        if reminder.recurrenceRule != nil {
                            recurrenceCard
                        }
                        
                        // Delete Button
                        deleteButton
                    }
                    .padding()
                }
            }
            .navigationTitle("Reminder Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
        .sheet(isPresented: $showingSnoozeSheet) {
            snoozeSheet
        }
        .confirmationDialog(
            "Delete Reminder",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task {
                    await viewModel.deleteReminder(id: reminder.id)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This action cannot be undone.")
        }
    }
    
    // MARK: - Header Card
    
    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(reminder.title)
                    .font(.title2.bold())
                    .foregroundColor(.white)
                    .strikethrough(reminder.isDone)
                
                Spacer()
                
                if reminder.isPinned {
                    Image(systemName: "pin.fill")
                        .foregroundColor(.yellow)
                }
            }
            
            if let description = reminder.description, !description.isEmpty {
                Text(description)
                    .font(.body)
                    .foregroundColor(.white.opacity(0.9))
            }
            
            HStack(spacing: 12) {
                PriorityBadge(priority: reminder.priority)
                
                if reminder.isDone {
                    StatusBadge(text: "Completed", color: .green)
                } else if reminder.isOverdue {
                    StatusBadge(text: "Overdue", color: .red)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GlassmorphismBackground())
    }
    
    // MARK: - Details Card
    
    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Details")
                .font(.headline)
                .foregroundColor(.white)
            
            DetailRow(
                icon: "calendar",
                label: "Due Date",
                value: dateFormatter.string(from: reminder.dueAt)
            )
            
            DetailRow(
                icon: "clock",
                label: "Created",
                value: dateFormatter.string(from: reminder.createdAt)
            )
            
            if let completedAt = reminder.completedAt {
                DetailRow(
                    icon: "checkmark.circle",
                    label: "Completed",
                    value: dateFormatter.string(from: completedAt)
                )
            }
            
            if !reminder.tags.isEmpty {
                DetailRow(
                    icon: "tag",
                    label: "Tags",
                    value: reminder.tags.joined(separator: ", ")
                )
            }
            
            if let snooze = reminder.customSnoozeDuration {
                DetailRow(
                    icon: "clock.arrow.circlepath",
                    label: "Last Snooze",
                    value: "\(snooze) minutes"
                )
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GlassmorphismBackground())
    }
    
    // MARK: - Actions Card
    
    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Actions")
                .font(.headline)
                .foregroundColor(.white)
            
            HStack(spacing: 12) {
                ActionButton(
                    title: "Complete",
                    icon: "checkmark.circle.fill",
                    color: .green
                ) {
                    Task {
                        await viewModel.completeReminder(id: reminder.id)
                        dismiss()
                    }
                }
                
                ActionButton(
                    title: "Snooze",
                    icon: "clock.arrow.circlepath",
                    color: .orange
                ) {
                    showingSnoozeSheet = true
                }
            }
            
            HStack(spacing: 12) {
                ActionButton(
                    title: reminder.isPinned ? "Unpin" : "Pin",
                    icon: reminder.isPinned ? "pin.slash.fill" : "pin.fill",
                    color: .yellow
                ) {
                    Task {
                        await viewModel.setPinned(id: reminder.id, isPinned: !reminder.isPinned)
                    }
                }
                
                ActionButton(
                    title: "Archive",
                    icon: "archivebox.fill",
                    color: .gray
                ) {
                    Task {
                        await viewModel.archiveReminder(id: reminder.id)
                        dismiss()
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GlassmorphismBackground())
    }
    
    // MARK: - Recurrence Card
    
    private var recurrenceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recurrence")
                .font(.headline)
                .foregroundColor(.white)
            
            if let rule = reminder.recurrenceRule {
                HStack {
                    Image(systemName: "repeat")
                        .foregroundColor(.white.opacity(0.7))
                    
                    Text(formatRRule(rule))
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.9))
                }
                
                Text(rule.ruleString)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.6))
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.white.opacity(0.1))
                    )
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GlassmorphismBackground())
    }
    
    // MARK: - Delete Button
    
    private var deleteButton: some View {
        Button {
            showingDeleteConfirmation = true
        } label: {
            HStack {
                Image(systemName: "trash.fill")
                Text("Delete Reminder")
            }
            .font(.headline)
            .foregroundColor(.red)
            .frame(maxWidth: .infinity)
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.red.opacity(0.2))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.red.opacity(0.5), lineWidth: 1)
                    )
            )
        }
    }
    
    // MARK: - Snooze Sheet
    
    private var snoozeSheet: some View {
        NavigationView {
            ZStack {
                Color(hex: "1a1a2e").ignoresSafeArea()
                
                VStack(spacing: 24) {
                    Text("Snooze Reminder")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    
                    Text("Enter duration in minutes")
                        .foregroundColor(.white.opacity(0.7))
                    
                    TextField("30", text: $customSnoozeDuration)
                        .font(.system(size: 48, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .keyboardType(.numberPad)
                        .padding()
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.white.opacity(0.1))
                        )
                        .frame(width: 150)
                    
                    // Quick presets
                    HStack(spacing: 16) {
                        SnoozePreset(minutes: 15) { customSnoozeDuration = "15" }
                        SnoozePreset(minutes: 30) { customSnoozeDuration = "30" }
                        SnoozePreset(minutes: 60) { customSnoozeDuration = "60" }
                    }
                    
                    Button {
                        if let duration = Int(customSnoozeDuration), duration > 0 {
                            Task {
                                await viewModel.snoozeReminder(id: reminder.id, durationMinutes: duration)
                                showingSnoozeSheet = false
                                dismiss()
                            }
                        }
                    } label: {
                        Text("Snooze")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.orange)
                            )
                    }
                    .padding(.horizontal)
                    
                    Spacer()
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        showingSnoozeSheet = false
                    }
                    .foregroundColor(.white)
                }
            }
        }
    }
    
    // MARK: - Helpers
    
    private func formatRRule(_ rule: RecurrenceRule) -> String {
        var parts: [String] = []
        
        switch rule.frequency {
        case .hourly: parts.append("Hourly")
        case .daily: parts.append("Daily")
        case .weekly: parts.append("Weekly")
        case .monthly: parts.append("Monthly")
        case .yearly: parts.append("Yearly")
        }
        
        if rule.interval > 1 {
            parts[0] = "Every \(rule.interval) \(rule.frequency.rawValue.lowercased())s"
        }
        
        if let count = rule.count {
            parts.append("for \(count) times")
        }
        
        if let until = rule.untilDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            parts.append("until \(formatter.string(from: until))")
        }
        
        return parts.joined(separator: ", ")
    }
}

// MARK: - Detail Row

struct DetailRow: View {
    let icon: String
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.white.opacity(0.7))
                .frame(width: 24)
            
            Text(label)
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.7))
            
            Spacer()
            
            Text(value)
                .font(.subheadline)
                .foregroundColor(.white)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - Status Badge

struct StatusBadge: View {
    let text: String
    let color: Color
    
    var body: some View {
        Text(text)
            .font(.caption2.bold())
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.9))
            .clipShape(Capsule())
    }
}

// MARK: - Action Button

struct ActionButton: View {
    let title: String
    let icon: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                Text(title)
                    .font(.caption.bold())
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(color.opacity(0.3))
            )
        }
    }
}

// MARK: - Snooze Preset

struct SnoozePreset: View {
    let minutes: Int
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text("\(minutes)m")
                .font(.headline)
                .foregroundColor(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white.opacity(0.2))
                )
        }
    }
}

// MARK: - Preview

struct ReminderDetailView_Previews: PreviewProvider {
    static var previews: some View {
        ReminderDetailView(
            reminder: Reminder(
                title: "Sample Reminder",
                description: "This is a test reminder",
                dueAt: Date().addingTimeInterval(3600),
                priority: .high,
                tags: ["work", "important"]
            )
        )
        .environmentObject(ReminderViewModel())
    }
}