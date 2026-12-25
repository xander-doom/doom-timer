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
    /// An AMRAP / For Time timer waiting on the one-time "tap to count rounds" explanation.
    @State private var roundTimerIntro: SavedTimer?
    @AppStorage("seenRoundTimerIntro") private var seenRoundTimerIntro = false
    @Environment(\.horizontalSizeClass) private var hSize
    @Query(sort: \WorkoutLog.completedAt, order: .reverse) private var logs: [WorkoutLog]

    var body: some View {
        NavigationStack {
            Group {
                if hSize == .regular { grid } else { list }
            }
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
            .sheet(isPresented: $creating) { TimerEditorView(existing: nil).presentationSizing(.page) }
            .sheet(item: $editing) { TimerEditorView(existing: $0).presentationSizing(.page) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .alert("Tap to count rounds", isPresented: Binding(get: { roundTimerIntro != nil },
                                                                set: { if !$0 { roundTimerIntro = nil } })) {
                Button("Start") {
                    seenRoundTimerIntro = true
                    if let t = roundTimerIntro { start(t) }
                    roundTimerIntro = nil
                }
                Button("Cancel", role: .cancel) { roundTimerIntro = nil }
            } message: {
                Text("In AMRAP and For Time, tap anywhere on the screen each time you finish a round. Pause with the button in the top corner, and tap Undo if you count one by mistake. For Time also has a Finish button for when you're done.")
            }
            .sheet(isPresented: $showHistory) { HistoryView().presentationSizing(.page) }
            #if DEBUG
            .task { debugAutostart() }
            #endif
        }
        .preferredColorScheme(.dark)
    }

    /// iPhone: a list with swipe actions and drag to reorder.
    private var list: some View {
            List {
                Section {
                ForEach(timers) { timer in
                    Button {
                        start(timer)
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
    }

    /// iPad: a grid of timer cards. Long-press for Edit, Duplicate and Delete; drag a card onto another to reorder.
    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320, maximum: 520), spacing: 16)], spacing: 16) {
                ForEach(timers) { timer in
                    Button { start(timer) } label: {
                        TimerRow(timer: timer)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Color(hex: 0x111113)))
                            .contentShape(RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button { editing = timer } label: { Label("Edit", systemImage: "slider.horizontal.3") }
                        Button { duplicate(timer) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                        Button(role: .destructive) { delete(timer) } label: { Label("Delete", systemImage: "trash") }
                    }
                    .draggable(timer.uuid.uuidString)
                    .dropDestination(for: String.self) { ids, _ in
                        reorder(ids.first, onto: timer)
                    }
                }
            }
            Button { showHistory = true } label: {
                HistoryRow(logs: logs)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Color(hex: 0x111113)))
            }
            .buttonStyle(.plain)
            .padding(.top, 28)
        }
        .contentMargins(.horizontal, 32, for: .scrollContent)
        .contentMargins(.vertical, 20, for: .scrollContent)
    }

    private func start(_ timer: SavedTimer) {
        // The first AMRAP / For Time explains the different tap behavior before the clock starts.
        if timer.spec.kind.countsRounds && !seenRoundTimerIntro {
            roundTimerIntro = timer
            return
        }
        engine.start(name: timer.name, spec: timer.spec, sound: timer.sound)
        moveToTop(timer)
    }

    /// Grid drag and drop: move the dragged timer into the target's place.
    private func reorder(_ id: String?, onto target: SavedTimer) -> Bool {
        guard let id,
              let from = timers.firstIndex(where: { $0.uuid.uuidString == id }),
              let to = timers.firstIndex(where: { $0.persistentModelID == target.persistentModelID }),
              from != to else { return false }
        move(from: IndexSet(integer: from), to: to > from ? to + 1 : to)
        return true
    }


    #if DEBUG
    /// Screenshot helper: `-autostart <index>` starts a saved timer, `-autopause` pauses it a moment later.
    private func debugAutostart() {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-autoduplicate"), i + 1 < args.count, let n = Int(args[i + 1]), n < timers.count {
            let t = timers[n]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { duplicate(t) }
            return
        }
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
        if let i = args.firstIndex(of: "-autointro"), i + 1 < args.count, let n = Int(args[i + 1]), n < timers.count {
            seenRoundTimerIntro = false
            start(timers[n])
            return
        }
        guard let i = args.firstIndex(of: "-autostart"), i + 1 < args.count, let n = Int(args[i + 1]), n < timers.count else { return }
        let t = timers[n]
        let sound = args.firstIndex(of: "-sound").flatMap { $0 + 1 < args.count ? SoundMode(rawValue: args[$0 + 1]) : nil } ?? .muted
        engine.start(name: t.name, spec: t.spec, sound: sound)
        if let skip = args.firstIndex(of: "-autoskip"), skip + 1 < args.count, let k = Int(args[skip + 1]) {
            for _ in 0..<k { engine.skip(1) }
        }
        if let r = args.firstIndex(of: "-autorounds"), r + 1 < args.count, let k = Int(args[r + 1]) {
            for j in 0..<k {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + Double(j) * 0.5) { engine.addRound() }
            }
        }
        if args.contains("-autofinish") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                if engine.snapshot(at: Date())?.segment.countsUp == true { engine.finishBlock() } else { engine.skip(1) }
            }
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

    /// Adds the copy directly below the original, so it appears where the user is looking.
    private func duplicate(_ t: SavedTimer) {
        // Wait for the context menu to finish closing: list changes made while it animates out can be dropped.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            var items = timers
            let copy = SavedTimer(name: t.name + " copy", spec: t.spec, soundOverride: t.sound)
            context.insert(copy)
            let i = items.firstIndex { $0.persistentModelID == t.persistentModelID } ?? -1
            items.insert(copy, at: i + 1)
            for (k, timer) in items.enumerated() { timer.sortIndex = k }
            try? context.save()
        }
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
                Text(spec.totalLabel)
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
            ("Each side 10s", 2, 7, 10, "Single-leg RDLs with 12 kg, then side planks."),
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

#if DEBUG
/// `-fakelandscape`: draws the app at landscape size, turned sideways, so landscape iPad layouts can be screenshotted
/// in the simulator (iPadOS doesn't let apps rotate themselves). Rotate the screenshot afterwards.
struct DebugFakeLandscape: ViewModifier {
    func body(content: Content) -> some View {
        if ProcessInfo.processInfo.arguments.contains("-fakelandscape") {
            GeometryReader { geo in
                content
                    .frame(width: geo.size.height, height: geo.size.width)
                    .rotationEffect(.degrees(-90))
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            .ignoresSafeArea()
        } else {
            content
        }
    }
}
#endif
