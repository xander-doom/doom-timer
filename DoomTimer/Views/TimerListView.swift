import SwiftUI
import SwiftData
import DoomTimerCore

struct TimerListView: View {
    @Environment(\.modelContext) private var context
    @Environment(TimerEngine.self) private var engine
    @Query(sort: [SortDescriptor(\SavedTimer.sortIndex), SortDescriptor(\SavedTimer.createdAt)]) private var timers: [SavedTimer]

    @State private var editing: SavedTimer?
    @State private var creating = false
    @State private var showSettings = false
    @State private var showHistory = false
    @Query(sort: \WorkoutLog.completedAt, order: .reverse) private var logs: [WorkoutLog]

    var body: some View {
        NavigationStack {
            List {
                Section {
                ForEach(timers) { timer in
                    Button {
                        engine.start(name: timer.name, spec: timer.spec, sound: timer.sound)
                        moveToTop(timer)
                    } label: {
                        TimerRow(timer: timer)
                    }
                    .listRowBackground(Color(hex: 0x111113))
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { delete(timer) } label: { Label("Delete", systemImage: "trash") }
                        Button { editing = timer } label: { Label("Edit", systemImage: "slider.horizontal.3") }.tint(.gray)
                    }
                    .contextMenu {
                        Button { editing = timer } label: { Label("Edit", systemImage: "slider.horizontal.3") }
                        Button { duplicate(timer) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                        Button(role: .destructive) { delete(timer) } label: { Label("Delete", systemImage: "trash") }
                    }
                }
                .onMove(perform: move)
                }

                Section {
                    Button { showHistory = true } label: { HistoryRow(logs: logs) }
                        .listRowBackground(Color(hex: 0x111113))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .overlay {
                if timers.isEmpty {
                    ContentUnavailableView {
                        Label("No timers yet", systemImage: "timer")
                    } description: {
                        Text("Tap + to make your first timer.")
                    }
                }
            }
            .navigationTitle("Doom Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Custom title, centered between the settings and add buttons.
                ToolbarItem(placement: .principal) {
                    HomeTitle()
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { creating = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("New timer")
                }
            }
            .sheet(isPresented: $creating) { TimerEditorView(existing: nil) }
            .sheet(item: $editing) { TimerEditorView(existing: $0) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showHistory) { HistoryView() }
            #if DEBUG
            .task { debugAutostart() }
            #endif
        }
        .preferredColorScheme(.dark)
    }

    #if DEBUG
    /// Screenshot helper: `-autostart <index>` starts a saved timer, `-autopause` pauses it a moment later.
    private func debugAutostart() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-autosettings") {
            showSettings = true
            return
        }
        if args.contains("-demohistory") {
            DemoData.insertHistory(context, timers: timers)
        }
        if args.contains("-autocreate") {
            creating = true
            return
        }
        if args.contains("-autohistory") {
            showHistory = true
            return
        }
        if args.contains("-autoexit"), !timers.isEmpty {
            engine.start(name: timers[0].name, spec: timers[0].spec, sound: .muted)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { NotificationCenter.default.post(name: .debugShowExit, object: nil) }
            return
        }
        if let e = args.firstIndex(of: "-autoedit"), e + 1 < args.count, let n = Int(args[e + 1]), n < timers.count {
            editing = timers[n]
            return
        }
        guard let i = args.firstIndex(of: "-autostart"), i + 1 < args.count, let n = Int(args[i + 1]), n < timers.count else { return }
        let t = timers[n]
        let sound = args.firstIndex(of: "-sound").flatMap { $0 + 1 < args.count ? SoundMode(rawValue: args[$0 + 1]) : nil } ?? .muted
        engine.start(name: t.name, spec: t.spec, sound: sound)
        if let skip = args.firstIndex(of: "-autoskip"), skip + 1 < args.count, let k = Int(args[skip + 1]) {
            for _ in 0..<k { engine.skip(1) }
        }
        if args.contains("-autopause") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { engine.pause() }
        }
    }
    #endif

    private func delete(_ t: SavedTimer) {
        context.delete(t)
        try? context.save()
    }

    /// The list is ordered by most recently started; dragging still reorders it by hand.
    private func moveToTop(_ t: SavedTimer) {
        guard timers.first?.persistentModelID != t.persistentModelID else { return }
        t.sortIndex = SavedTimer.topSortIndex(in: context)
        try? context.save()
    }

    private func duplicate(_ t: SavedTimer) {
        context.insert(SavedTimer(name: t.name + " copy", spec: t.spec, soundOverride: t.sound, sortIndex: SavedTimer.topSortIndex(in: context)))
        try? context.save()
    }

    private func move(from: IndexSet, to: Int) {
        var items = timers
        items.move(fromOffsets: from, toOffset: to)
        for (i, t) in items.enumerated() { t.sortIndex = i }
        try? context.save()
    }
}

/// Bottom-of-list entry into the workout log.
private struct HistoryRow: View {
    let logs: [WorkoutLog]

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(PhasePalette.color("work"))
            Text("History").font(.headline).foregroundStyle(.white)
            Spacer()
            Text(detail).font(.subheadline).foregroundStyle(PhasePalette.muted)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PhasePalette.faint)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var detail: String {
        if logs.isEmpty { return "No workouts yet" }
        let week = logs.filter { Calendar.current.isDate($0.completedAt, equalTo: Date(), toGranularity: .weekOfYear) }.count
        return week == 1 ? "1 this week" : "\(week) this week"
    }
}

private struct TimerRow: View {
    let timer: SavedTimer

    var body: some View {
        let spec = timer.spec
        let segs = spec.compile()
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(timer.name).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                    Text(spec.summary).font(.footnote).foregroundStyle(PhasePalette.muted)
                }
                Spacer()
                Text(formatClock(spec.totalSeconds))
                    .font(.system(size: 20, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            SegmentTimeline(segments: segs, height: 4, spacing: 2)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

}

#if DEBUG
/// Sample log entries for App Store screenshots (`-demohistory`). Only added when the log is empty.
enum DemoData {
    static func insertHistory(_ context: ModelContext, timers: [SavedTimer]) {
        guard ((try? context.fetchCount(FetchDescriptor<WorkoutLog>())) ?? 0) == 0 else { return }
        func spec(_ name: String) -> WorkoutSpec { timers.first { $0.name == name }?.spec ?? .defaults(for: .interval) }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let entries: [(String, Int, Int, Int, String)] = [
            // name, days ago, hour, minutes active, notes
            ("Repeaters 7/3", 0, 7, 14, "20mm edge, +5 kg. Strong through set 2, grip faded on the last two reps."),
            ("HIIT 40/20", 1, 18, 13, "Burpees and kettlebell swings, 16 kg. Kept the pace up all the way."),
            ("Each side 30s", 2, 7, 7, "Single-leg RDLs with 12 kg, then side planks."),
            ("Run 1:00/1:30", 3, 6, 29, "Track. 1:00 hard efforts at about 5K pace."),
            ("Circuit", 5, 12, 15, ""),
        ]
        for (name, ago, hour, minutes, notes) in entries {
            let end = cal.date(byAdding: .day, value: -ago, to: today)!.addingTimeInterval(Double(hour) * 3600 + Double(minutes) * 60)
            let log = WorkoutLog(timerName: name, spec: spec(name), startedAt: end.addingTimeInterval(Double(-minutes * 60)),
                                 completedAt: end, activeSeconds: minutes * 60 - 17)
            log.notes = notes
            context.insert(log)
        }
        try? context.save()
    }
}
#endif
