import Foundation
import SwiftData
import DoomTimerCore

/// A named, saved timer. The structure is stored as JSON so the core spec can evolve freely.
@Model
final class SavedTimer {
    var uuid: UUID = UUID()
    var name: String = ""
    var specData: Data = Data()
    /// Raw `SoundMode`, or nil to use the default from Settings.
    var soundOverride: String?
    var createdAt: Date = Date()
    var sortIndex: Int = 0

    init(name: String, spec: WorkoutSpec, soundOverride: SoundMode? = nil, sortIndex: Int = 0) {
        self.uuid = UUID()
        self.name = name
        self.specData = (try? JSONEncoder().encode(spec)) ?? Data()
        self.soundOverride = soundOverride?.rawValue
        self.createdAt = Date()
        self.sortIndex = sortIndex
    }

    var spec: WorkoutSpec {
        get { (try? JSONDecoder().decode(WorkoutSpec.self, from: specData)) ?? .defaults(for: .interval) }
        set { specData = (try? JSONEncoder().encode(newValue)) ?? specData }
    }

    var sound: SoundMode? {
        get { soundOverride.flatMap(SoundMode.init(rawValue:)) }
        set { soundOverride = newValue?.rawValue }
    }
}

extension SavedTimer {
    /// Sort index that puts a new timer above every existing one.
    static func topSortIndex(in context: ModelContext) -> Int {
        var d = FetchDescriptor<SavedTimer>(sortBy: [SortDescriptor(\.sortIndex)])
        d.fetchLimit = 1
        return ((try? context.fetch(d))?.first?.sortIndex ?? 0) - 1
    }
}

enum Presets {
    /// Stock timers for a new install: a general mix, with one hangboard timer.
    static var items: [(String, WorkoutSpec)] {
        [
            ("HIIT 40/20", WorkoutSpec(kind: .interval, warmup: 10, work: 40, rest: 20, rounds: 8, cooldown: 120)),
            ("Tabata", .defaults(for: .tabata)),
            ("EMOM 10", WorkoutSpec(kind: .emom, warmup: 10, work: 60, rounds: 10)),
            ("AMRAP 12", .defaults(for: .amrap)),
            ("For time (15 cap)", .defaults(for: .forTime)),
            ("Circuit", WorkoutSpec(kind: .custom, steps: [
                CustomStep(phase: .warmup, duration: 10),
                CustomStep(phase: .work, duration: 45, label: "Squats"),
                CustomStep(phase: .setBreak, duration: 15),
                CustomStep(phase: .work, duration: 45, label: "Push-ups"),
                CustomStep(phase: .setBreak, duration: 15),
                CustomStep(phase: .work, duration: 45, label: "Lunges"),
                CustomStep(phase: .setBreak, duration: 15),
                CustomStep(phase: .work, duration: 45, label: "Plank"),
                CustomStep(phase: .rest, duration: 60),
            ], repeatCount: 3)),
            ("Each side 10s", WorkoutSpec.defaults(for: .doubleInterval)),
            ("Run 1:00/1:30", WorkoutSpec(kind: .interval, warmup: 10, work: 60, rest: 90, rounds: 8, cooldown: 300)),
            ("Repeaters 7/3", WorkoutSpec(kind: .repeaters, warmup: 10, work: 7, rest: 180, reps: 6, sets: 3, setBreak: 3)),
            ("Plank 1:00", WorkoutSpec(kind: .countdown, work: 60)),
        ]
    }

    static func seedIfNeeded(_ context: ModelContext) {
        let key = "didSeedPresets"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        for (i, (name, spec)) in items.enumerated() {
            context.insert(SavedTimer(name: name, spec: spec, sortIndex: i))
        }
        try? context.save()
    }
}
