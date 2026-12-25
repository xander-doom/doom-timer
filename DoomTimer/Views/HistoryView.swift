import SwiftUI
import SwiftData
import DoomTimerCore

/// Completed workouts, newest first, grouped by day.
struct HistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutLog.completedAt, order: .reverse) private var logs: [WorkoutLog]

    var body: some View {
        NavigationStack {
            Group {
                if logs.isEmpty {
                    ContentUnavailableView("No workouts yet", systemImage: "clock.arrow.circlepath",
                                           description: Text("Finished workouts show up here."))
                } else {
                    List {
                        ForEach(days, id: \.self) { day in
                            Section(LogFormat.dayTitle(day)) {
                                ForEach(logs(on: day)) { log in
                                    NavigationLink { LogDetailView(log: log) } label: { LogRow(log: log) }
                                        .listRowBackground(Color(hex: 0x111113))
                                }
                                .onDelete { offsets in delete(logs(on: day), at: offsets) }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Color.black)
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var days: [Date] {
        var seen = Set<Date>()
        return logs.map { Calendar.current.startOfDay(for: $0.completedAt) }.filter { seen.insert($0).inserted }
    }

    private func logs(on day: Date) -> [WorkoutLog] {
        logs.filter { Calendar.current.isDate($0.completedAt, inSameDayAs: day) }
    }

    private func delete(_ items: [WorkoutLog], at offsets: IndexSet) {
        for i in offsets { context.delete(items[i]) }
        try? context.save()
    }
}

private struct LogRow: View {
    let log: WorkoutLog

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(log.timerName).font(.headline).foregroundStyle(.white)
                Spacer()
                Text(log.shortResult ?? formatClock(log.activeSeconds)).monospacedDigit().foregroundStyle(.white)
            }
            Text(log.completedAt.formatted(date: .omitted, time: .shortened))
                .font(.footnote).foregroundStyle(PhasePalette.muted)
            if !log.notes.isEmpty {
                Text(log.notes)
                    .font(.footnote)
                    .foregroundStyle(PhasePalette.faint)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

/// One logged workout: when, how long, what the timer was, and editable notes.
struct LogDetailView: View {
    @Bindable var log: WorkoutLog
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Finished", value: log.completedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Duration", value: formatClock(log.activeSeconds))
                VStack(alignment: .leading, spacing: 10) {
                    LabeledContent("Timer", value: log.spec.summary)
                    SegmentTimeline(segments: log.spec.compile(), height: 5, spacing: 2)
                }
                .padding(.vertical, 2)
            }

            if log.rounds != nil {
                Section("Result") {
                    LabeledContent("Result", value: log.resultText ?? "")
                    if log.resultSeconds == nil || log.capped {
                        Stepper("Extra reps: \(log.extraReps)", value: $log.extraReps, in: 0...999)
                    }
                    ForEach(Array(log.roundSplits.enumerated()), id: \.offset) { i, split in
                        LabeledContent("Round \(i + 1)", value: formatClock(split))
                            .monospacedDigit()
                    }
                }
            }

            Section("Notes") {
                NotesField(text: $log.notes)
            }

            Section {
                Button("Delete workout", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle(log.timerName)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { try? context.save() }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(log)
                try? context.save()
                dismiss()
            }
        }
    }
}

/// Notes for a just-finished workout, opened from the finish screen. Saving also closes the workout.
struct WorkoutNotesView: View {
    @Bindable var log: WorkoutLog
    var onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(log.timerName, value: formatClock(log.activeSeconds))
                } footer: {
                    Text(log.completedAt.formatted(date: .abbreviated, time: .shortened))
                }
                Section("Notes") {
                    NotesField(text: $draft)
                        .focused($focused)
                }
            }
            .navigationTitle("Workout notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        log.notes = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        try? log.modelContext?.save()
                        dismiss()
                        onSave()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                draft = log.notes
                focused = true
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct NotesField: View {
    @Binding var text: String

    var body: some View {
        TextField("Notes…", text: $text, axis: .vertical)
            .lineLimit(6...)
    }
}

enum LogFormat {
    static func dayTitle(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        let sameYear = cal.isDate(day, equalTo: Date(), toGranularity: .year)
        return day.formatted(sameYear ? .dateTime.weekday(.wide).month(.wide).day() : .dateTime.month(.wide).day().year())
    }
}
