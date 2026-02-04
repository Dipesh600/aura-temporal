import SwiftUI

/// Screen for creating a new reminder with Glassmorphism design.
struct CreateReminderView: View {
    
    @EnvironmentObject var viewModel: ReminderViewModel
    @Binding var isPresented: Bool
    
    @State private var title: String = ""
    @State private var description: String = ""
    @State private var dueDate: Date = Date().addingTimeInterval(3600)
    @State private var priority: Priority = .normal
    @State private var rrule: String = ""
    @State private var tagsInput: String = ""
    @State private var showingRRuleHelp = false
    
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
                    VStack(spacing: 20) {
                        // Title Field
                        GlassTextField(
                            title: "Title",
                            text: $title,
                            icon: "pencil",
                            isRequired: true
                        )
                        
                        // Description Field
                        GlassTextEditor(
                            title: "Description",
                            text: $description,
                            icon: "text.alignleft"
                        )
                        
                        // Date & Time Picker
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Due Date & Time", systemImage: "calendar.badge.clock")
                                .font(.subheadline.bold())
                                .foregroundColor(.white.opacity(0.9))
                            
                            DatePicker(
                                "",
                                selection: $dueDate,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            .datePickerStyle(.graphical)
                            .colorScheme(.dark)
                            .padding()
                            .background(GlassmorphismBackground())
                        }
                        
                        // Priority Selection
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Priority", systemImage: "flag")
                                .font(.subheadline.bold())
                                .foregroundColor(.white.opacity(0.9))
                            
                            HStack(spacing: 8) {
                                ForEach(Priority.allCases, id: \.self) { p in
                                    PriorityButton(
                                        priority: p,
                                        isSelected: priority == p
                                    ) {
                                        priority = p
                                    }
                                }
                            }
                        }
                        
                        // Recurrence Rule
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("Recurrence (RFC 5545)", systemImage: "repeat")
                                    .font(.subheadline.bold())
                                    .foregroundColor(.white.opacity(0.9))
                                
                                Spacer()
                                
                                Button {
                                    showingRRuleHelp = true
                                } label: {
                                    Image(systemName: "questionmark.circle")
                                        .foregroundColor(.white.opacity(0.7))
                                }
                            }
                            
                            GlassTextField(
                                title: "",
                                text: $rrule,
                                placeholder: "FREQ=DAILY;INTERVAL=1",
                                icon: "arrow.clockwise"
                            )
                            
                            // Quick presets
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    RRulePreset(label: "Daily", rule: "FREQ=DAILY;INTERVAL=1") {
                                        rrule = "FREQ=DAILY;INTERVAL=1"
                                    }
                                    RRulePreset(label: "Weekly", rule: "FREQ=WEEKLY;INTERVAL=1") {
                                        rrule = "FREQ=WEEKLY;INTERVAL=1"
                                    }
                                    RRulePreset(label: "M/W/F", rule: "FREQ=WEEKLY;BYDAY=MO,WE,FR") {
                                        rrule = "FREQ=WEEKLY;BYDAY=MO,WE,FR"
                                    }
                                    RRulePreset(label: "Monthly", rule: "FREQ=MONTHLY;INTERVAL=1") {
                                        rrule = "FREQ=MONTHLY;INTERVAL=1"
                                    }
                                    RRulePreset(label: "7 days after", rule: "FREQ=CUSTOM_DAYS_AFTER_COMPLETION;INTERVAL=7") {
                                        rrule = "FREQ=CUSTOM_DAYS_AFTER_COMPLETION;INTERVAL=7"
                                    }
                                }
                            }
                        }
                        
                        // Tags
                        GlassTextField(
                            title: "Tags",
                            text: $tagsInput,
                            placeholder: "work, personal, urgent (comma-separated)",
                            icon: "tag"
                        )
                        
                        Spacer(minLength: 100)
                    }
                    .padding()
                }
            }
            .navigationTitle("New Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresented = false
                    }
                    .foregroundColor(.white)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        saveReminder()
                    }
                    .font(.headline)
                    .foregroundColor(.white)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $showingRRuleHelp) {
                RRuleHelpView()
            }
        }
    }
    
    private func saveReminder() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespaces)
        guard !trimmedTitle.isEmpty else { return }
        
        let tags = tagsInput
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        
        Task {
            await viewModel.createReminder(
                title: trimmedTitle,
                description: description.isEmpty ? nil : description,
                dueAt: dueDate,
                rrule: rrule.isEmpty ? nil : rrule,
                priority: priority,
                tags: tags
            )
            
            isPresented = false
        }
    }
}

// MARK: - Glass Text Field

struct GlassTextField: View {
    let title: String
    @Binding var text: String
    var placeholder: String = ""
    var icon: String = ""
    var isRequired: Bool = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                HStack {
                    if !icon.isEmpty {
                        Image(systemName: icon)
                    }
                    Text(title)
                    if isRequired {
                        Text("*")
                            .foregroundColor(.red)
                    }
                }
                .font(.subheadline.bold())
                .foregroundColor(.white.opacity(0.9))
            }
            
            HStack {
                if !icon.isEmpty && title.isEmpty {
                    Image(systemName: icon)
                        .foregroundColor(.white.opacity(0.6))
                }
                
                TextField(placeholder.isEmpty ? title : placeholder, text: $text)
                    .foregroundColor(.white)
                    .placeholder(when: text.isEmpty) {
                        Text(placeholder.isEmpty ? title : placeholder)
                            .foregroundColor(.white.opacity(0.5))
                    }
            }
            .padding()
            .background(GlassmorphismBackground())
        }
    }
}

// MARK: - Glass Text Editor

struct GlassTextEditor: View {
    let title: String
    @Binding var text: String
    var icon: String = ""
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if !icon.isEmpty {
                    Image(systemName: icon)
                }
                Text(title)
            }
            .font(.subheadline.bold())
            .foregroundColor(.white.opacity(0.9))
            
            TextEditor(text: $text)
                .frame(minHeight: 100, maxHeight: 150)
                .foregroundColor(.white)
                .scrollContentBackground(.hidden)
                .padding()
                .background(GlassmorphismBackground())
        }
    }
}

// MARK: - Priority Button

struct PriorityButton: View {
    let priority: Priority
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(priority.displayName)
                .font(.caption.bold())
                .foregroundColor(isSelected ? .white : priority.textColor)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isSelected ? priority.color : priority.color.opacity(0.3))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(
                            isSelected ? Color.white.opacity(0.5) : Color.clear,
                            lineWidth: 2
                        )
                )
        }
        .animation(.spring(), value: isSelected)
    }
}

// MARK: - RRule Preset

struct RRulePreset: View {
    let label: String
    let rule: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption)
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(0.2))
                )
        }
    }
}

// MARK: - RRule Help View

struct RRuleHelpView: View {
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "1a1a2e").ignoresSafeArea()
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("RFC 5545 RRULE Examples")
                            .font(.title2.bold())
                            .foregroundColor(.white)
                        
                        VStack(alignment: .leading, spacing: 16) {
                            rruleExample(
                                "FREQ=DAILY;INTERVAL=1",
                                description: "Every day"
                            )
                            rruleExample(
                                "FREQ=DAILY;INTERVAL=3",
                                description: "Every 3 days"
                            )
                            rruleExample(
                                "FREQ=WEEKLY;BYDAY=MO,WE,FR",
                                description: "Monday, Wednesday, Friday"
                            )
                            rruleExample(
                                "FREQ=WEEKLY;INTERVAL=2",
                                description: "Every 2 weeks"
                            )
                            rruleExample(
                                "FREQ=MONTHLY;BYMONTHDAY=15",
                                description: "15th of each month"
                            )
                            rruleExample(
                                "FREQ=DAILY;COUNT=10",
                                description: "Daily for 10 occurrences"
                            )
                            rruleExample(
                                "FREQ=CUSTOM_DAYS_AFTER_COMPLETION;INTERVAL=7",
                                description: "7 days after you complete the task"
                            )
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("RRULE Help")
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
    }
    
    private func rruleExample(_ rule: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(description)
                .font(.subheadline.bold())
                .foregroundColor(.white)
            
            Text(rule)
                .font(.caption)
                .foregroundColor(.white.opacity(0.7))
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.1))
                )
        }
    }
}

// MARK: - Preview

struct CreateReminderView_Previews: PreviewProvider {
    static var previews: some View {
        CreateReminderView(isPresented: .constant(true))
            .environmentObject(ReminderViewModel())
    }
}