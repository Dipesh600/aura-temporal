import SwiftUI

/// Main reminder list screen with Glassmorphism design.
struct ReminderListView: View {
    
    @EnvironmentObject var viewModel: ReminderViewModel
    
    var onCreateNew: () -> Void
    var onReminderSelected: (Reminder) -> Void
    
    @State private var showingMenu = false
    
    var body: some View {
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
            
            VStack(spacing: 0) {
                // Header
                headerView
                
                // Search Bar
                SearchBar(text: $viewModel.searchQuery)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                
                // Content
                if viewModel.isLoading && viewModel.reminders.isEmpty {
                    loadingView
                } else if viewModel.reminders.isEmpty {
                    emptyStateView
                } else {
                    remindersList
                }
            }
        }
        .navigationBarHidden(true)
        .overlay(
            // FAB
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    createButton
                }
            }
            .padding()
        )
        .alert("Error", isPresented: .constant(viewModel.errorMessage != nil)) {
            Button("OK") {
                viewModel.clearError()
            }
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
    
    // MARK: - Header
    
    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Aura")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(.white)
                
                Text("Your temporal companion")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.8))
            }
            
            Spacer()
            
            Button {
                showingMenu.toggle()
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.title2)
                    .foregroundColor(.white)
            }
        }
        .padding()
    }
    
    // MARK: - Content Views
    
    private var remindersList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                // Pinned Section
                if !viewModel.pinnedReminders.isEmpty {
                    Section {
                        ForEach(viewModel.pinnedReminders) { reminder in
                            ReminderCard(
                                reminder: reminder,
                                onTap: { onReminderSelected(reminder) },
                                onComplete: { completeReminder(reminder) },
                                onSnooze: { duration in snoozeReminder(reminder, duration: duration) },
                                onDelete: { deleteReminder(reminder) }
                            )
                        }
                    } header: {
                        sectionHeader("Pinned")
                    }
                }
                
                // Active Reminders Section
                if !viewModel.activeReminders.isEmpty {
                    Section {
                        ForEach(viewModel.activeReminders.filter { !$0.isPinned }) { reminder in
                            ReminderCard(
                                reminder: reminder,
                                onTap: { onReminderSelected(reminder) },
                                onComplete: { completeReminder(reminder) },
                                onSnooze: { duration in snoozeReminder(reminder, duration: duration) },
                                onDelete: { deleteReminder(reminder) }
                            )
                        }
                    } header: {
                        sectionHeader("Upcoming")
                    }
                }
                
                // Completed Section
                if !viewModel.completedReminders.isEmpty {
                    Section {
                        ForEach(viewModel.completedReminders.prefix(5)) { reminder in
                            ReminderCard(
                                reminder: reminder,
                                onTap: { onReminderSelected(reminder) },
                                onComplete: {},
                                onSnooze: { _ in },
                                onDelete: { deleteReminder(reminder) }
                            )
                            .opacity(0.6)
                        }
                    } header: {
                        sectionHeader("Completed")
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 100)
        }
    }
    
    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.headline)
                .foregroundColor(.white.opacity(0.9))
            
            Spacer()
        }
        .padding(.top, 16)
        .padding(.bottom, 8)
    }
    
    private var loadingView: some View {
        VStack {
            Spacer()
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                .scaleEffect(1.5)
            Spacer()
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "bell.badge")
                .font(.system(size: 60))
                .foregroundColor(.white.opacity(0.6))
            
            Text("No reminders yet")
                .font(.title2.bold())
                .foregroundColor(.white)
            
            Text("Tap + to create your first reminder")
                .font(.body)
                .foregroundColor(.white.opacity(0.8))
            
            Spacer()
        }
    }
    
    // MARK: - FAB
    
    private var createButton: some View {
        Button(action: onCreateNew) {
            Image(systemName: "plus")
                .font(.title2.bold())
                .foregroundColor(.white)
                .frame(width: 60, height: 60)
                .background(
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "FF6B6B"), Color(hex: "FF8E53")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 5)
                )
        }
    }
    
    // MARK: - Actions
    
    private func completeReminder(_ reminder: Reminder) {
        Task {
            await viewModel.completeReminder(id: reminder.id)
        }
    }
    
    private func snoozeReminder(_ reminder: Reminder, duration: Int) {
        Task {
            await viewModel.snoozeReminder(id: reminder.id, durationMinutes: duration)
        }
    }
    
    private func deleteReminder(_ reminder: Reminder) {
        Task {
            await viewModel.deleteReminder(id: reminder.id)
        }
    }
}

// MARK: - Search Bar

struct SearchBar: View {
    @Binding var text: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.white.opacity(0.6))
            
            TextField("Search reminders...", text: $text)
                .foregroundColor(.white)
                .placeholder(when: text.isEmpty) {
                    Text("Search reminders...")
                        .foregroundColor(.white.opacity(0.6))
                }
            
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.white.opacity(0.6))
                }
            }
        }
        .padding(12)
        .background(
            GlassmorphismBackground()
        )
    }
}

// MARK: - Reminder Card

struct ReminderCard: View {
    let reminder: Reminder
    let onTap: () -> Void
    let onComplete: () -> Void
    let onSnooze: (Int) -> Void
    let onDelete: () -> Void
    
    @State private var showingActions = false
    
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header Row
            HStack {
                // Title & Priority
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(reminder.title)
                            .font(.headline)
                            .foregroundColor(.white)
                            .strikethrough(reminder.isDone)
                        
                        if reminder.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption)
                                .foregroundColor(.yellow)
                        }
                    }
                    
                    if let description = reminder.description, !description.isEmpty {
                        Text(description)
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(2)
                    }
                }
                
                Spacer()
                
                // More button
                Button {
                    withAnimation(.spring()) {
                        showingActions.toggle()
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.white.opacity(0.6))
                        .padding(8)
                }
            }
            
            // Info Row
            HStack(spacing: 12) {
                // Priority Badge
                PriorityBadge(priority: reminder.priority)
                
                // Due Date
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.caption)
                    Text(dateFormatter.string(from: reminder.dueAt))
                        .font(.caption)
                }
                .foregroundColor(reminder.isOverdue && !reminder.isDone ? .red : .white.opacity(0.7))
                
                // Tags
                if !reminder.tags.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "tag")
                            .font(.caption)
                        Text(reminder.tags.prefix(2).joined(separator: ", "))
                            .font(.caption)
                            .lineLimit(1)
                    }
                    .foregroundColor(.white.opacity(0.7))
                }
            }
            
            // Actions Row
            if showingActions && !reminder.isDone {
                HStack(spacing: 12) {
                    ActionChip(title: "Complete", icon: "checkmark") {
                        onComplete()
                    }
                    
                    ActionChip(title: "Snooze 30m", icon: "clock.arrow.circlepath") {
                        onSnooze(30)
                    }
                    
                    ActionChip(title: "Delete", icon: "trash", isDestructive: true) {
                        onDelete()
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding()
        .background(
            GlassmorphismBackground()
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

// MARK: - Priority Badge

struct PriorityBadge: View {
    let priority: Priority
    
    var body: some View {
        Text(priority.displayName)
            .font(.caption2.bold())
            .foregroundColor(priority.textColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(priority.color.opacity(0.9))
            .clipShape(Capsule())
    }
}

// MARK: - Action Chip

struct ActionChip: View {
    let title: String
    let icon: String
    var isDestructive: Bool = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption)
                Text(title)
                    .font(.caption)
            }
            .foregroundColor(isDestructive ? .red : .white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(isDestructive ? Color.red.opacity(0.2) : Color.white.opacity(0.15))
            )
        }
    }
}

// MARK: - Glassmorphism Background

struct GlassmorphismBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(.ultraThinMaterial)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white.opacity(0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
            )
    }
}

// MARK: - Placeholder Extension

extension View {
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content
    ) -> some View {
        ZStack(alignment: alignment) {
            placeholder().opacity(shouldShow ? 1 : 0)
            self
        }
    }
}

// MARK: - Preview

struct ReminderListView_Previews: PreviewProvider {
    static var previews: some View {
        ReminderListView(
            onCreateNew: {},
            onReminderSelected: { _ in }
        )
        .environmentObject(ReminderViewModel())
    }
}