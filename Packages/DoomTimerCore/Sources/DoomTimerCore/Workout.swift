import Foundation

/// The kind of segment. Drives color, sounds and labels.
public enum Phase: String, Codable, CaseIterable, Sendable {
    /// `rest` is always the long rest (between rounds or sets). `setBreak` is the short one inside a set (between reps).
    /// `switchSides` is the short pause between the two work blocks of a double interval.
    case warmup, work, rest, setBreak, switchSides, cooldown

    public var title: String {
        switch self {
        case .warmup: return "Warm-up"
        case .work: return "Work"
        case .rest: return "Rest"
        case .setBreak: return "Set break"
        case .switchSides: return "Switch"
        case .cooldown: return "Cool-down"
        }
    }
}

/// Timer types offered in the editor. Each one only shows the fields it needs.
public enum TimerKind: String, Codable, CaseIterable, Sendable {
    case countdown, interval, doubleInterval, repeaters, tabata, emom, amrap, forTime, custom

    /// AMRAP and For Time: one long block where tapping the screen counts rounds.
    public var countsRounds: Bool { self == .amrap || self == .forTime }

    public var title: String {
        switch self {
        case .countdown: return "Countdown"
        case .interval: return "Interval"
        case .doubleInterval: return "Double interval"
        case .repeaters: return "Repeaters"
        case .tabata: return "Tabata"
        case .emom: return "EMOM"
        case .amrap: return "AMRAP"
        case .forTime: return "For time"
        case .custom: return "Custom"
        }
    }

    public var blurb: String {
        switch self {
        case .countdown: return "One timer that counts down."
        case .interval: return "Work and rest, repeated for a number of rounds."
        case .doubleInterval: return "Work one side, switch, work the other side. Reps with a set break between them, grouped into sets with a longer rest between sets."
        case .repeaters: return "Work reps with a short set break between them, grouped into sets with a longer rest between sets."
        case .tabata: return "Interval preset: 20s work, 10s rest, 8 rounds."
        case .emom: return "Every minute on the minute: one work block per round."
        case .amrap: return "As many rounds as possible: counts down, and you tap the screen to count each round."
        case .forTime: return "Counts up until you tap Finish, with an optional time cap. Tap the screen to count rounds."
        case .custom: return "Any list of segments, repeated as many times as you like."
        }
    }

    public var fields: [WorkoutField] {
        switch self {
        case .countdown: return [.work]
        case .interval, .tabata: return [.warmup, .work, .rest, .rounds, .cooldown]
        case .doubleInterval: return [.warmup, .work, .switchTime, .setBreak, .reps, .sets, .rest, .cooldown]
        case .repeaters: return [.warmup, .work, .setBreak, .reps, .sets, .rest, .cooldown]
        case .emom: return [.warmup, .work, .rounds, .cooldown]
        case .amrap: return [.warmup, .work, .cooldown]
        case .forTime: return [.warmup, .timeCap, .cooldown]
        case .custom: return []
        }
    }
}

public enum WorkoutField: String, CaseIterable, Identifiable, Sendable {
    public var id: String { rawValue }
    case warmup, work, switchTime, timeCap, rest, reps, sets, setBreak, rounds, cooldown

    public var isCount: Bool { self == .reps || self == .sets || self == .rounds }

    /// The phase whose color this row uses, if any.
    public var phase: Phase? {
        switch self {
        case .warmup: return .warmup
        case .work: return .work
        case .switchTime: return .switchSides
        case .timeCap: return .work
        case .rest: return .rest
        case .setBreak: return .setBreak
        case .cooldown: return .cooldown
        default: return nil
        }
    }

    /// Optional fields can be set to 0, which turns them off.
    public var isOptional: Bool {
        self == .warmup || self == .cooldown || self == .setBreak || self == .switchTime || self == .timeCap
    }

    public func title(for kind: TimerKind) -> String {
        switch (self, kind) {
        case (.work, .countdown): return "Duration"
        case (.work, .emom): return "Every"
        case (.work, .amrap): return "Time"
        case (.rounds, .emom): return "Rounds"
        default:
            switch self {
            case .warmup: return "Warm-up"
            case .work: return "Work"
            case .switchTime: return "Switch"
            case .timeCap: return "Time cap"
            case .rest: return "Rest"
            case .reps: return "Reps per set"
            case .sets: return "Sets"
            case .setBreak: return "Set break"
            case .rounds: return "Rounds"
            case .cooldown: return "Cool-down"
            }
        }
    }
}

public struct CustomStep: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var phase: Phase
    public var duration: Int
    public var label: String

    public init(id: UUID = UUID(), phase: Phase, duration: Int, label: String = "") {
        self.id = id
        self.phase = phase
        self.duration = duration
        self.label = label
    }
}

/// Everything needed to describe a workout. Durations are whole seconds; 0 turns an optional segment off.
public struct WorkoutSpec: Codable, Equatable, Sendable {
    public var kind: TimerKind
    public var warmup: Int
    public var work: Int
    public var rest: Int
    public var reps: Int
    public var sets: Int
    public var setBreak: Int
    /// Double interval: the pause between side 1 and side 2 of each rep.
    public var switchTime: Int
    /// For Time: when the workout stops if you haven't tapped Finish. 0 means no cap.
    public var timeCap: Int
    public var rounds: Int
    public var cooldown: Int
    public var steps: [CustomStep]
    public var repeatCount: Int
    /// Bumped when the meaning of a field changes, so older saved timers can be migrated on load.
    /// v1: repeaters used `rest` between reps and `setBreak` between sets. v2: swapped, so `rest` is always the long one.
    /// v3: double intervals got reps and sets like repeaters, and their own `switchTime` (v2 stored the switch in
    /// `setBreak`, the rest between rounds in `rest`, and the round count in `rounds`).
    public var version: Int

    public static let currentVersion = 3

    public init(kind: TimerKind, warmup: Int = 0, work: Int = 30, rest: Int = 10, reps: Int = 6, sets: Int = 3,
                setBreak: Int = 3, switchTime: Int = 5, timeCap: Int = 900, rounds: Int = 8, cooldown: Int = 0,
                steps: [CustomStep] = [], repeatCount: Int = 1) {
        self.kind = kind
        self.warmup = warmup
        self.work = work
        self.rest = rest
        self.reps = reps
        self.sets = sets
        self.setBreak = setBreak
        self.switchTime = switchTime
        self.timeCap = timeCap
        self.rounds = rounds
        self.cooldown = cooldown
        self.steps = steps
        self.repeatCount = repeatCount
        self.version = WorkoutSpec.currentVersion
    }

    private enum CodingKeys: String, CodingKey {
        case kind, warmup, work, rest, reps, sets, setBreak, switchTime, timeCap, rounds, cooldown, steps, repeatCount, version
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(TimerKind.self, forKey: .kind)
        warmup = try c.decode(Int.self, forKey: .warmup)
        work = try c.decode(Int.self, forKey: .work)
        rest = try c.decode(Int.self, forKey: .rest)
        reps = try c.decode(Int.self, forKey: .reps)
        sets = try c.decode(Int.self, forKey: .sets)
        setBreak = try c.decode(Int.self, forKey: .setBreak)
        switchTime = try c.decodeIfPresent(Int.self, forKey: .switchTime) ?? 5
        timeCap = try c.decodeIfPresent(Int.self, forKey: .timeCap) ?? 900
        rounds = try c.decode(Int.self, forKey: .rounds)
        cooldown = try c.decode(Int.self, forKey: .cooldown)
        steps = try c.decode([CustomStep].self, forKey: .steps)
        repeatCount = try c.decode(Int.self, forKey: .repeatCount)
        let v = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        if v < 2 && kind == .repeaters { swap(&rest, &setBreak) }
        if v < 3 && kind == .doubleInterval {
            // Same timeline as before: one set of `rounds` reps, the old between-round rest now between reps.
            switchTime = setBreak
            setBreak = rest
            reps = max(1, rounds)
            sets = 1
        }
        version = WorkoutSpec.currentVersion
    }

    /// Warm-up every new timer starts with: a short lead-in to get into position.
    public static let defaultWarmup = 10

    public static func defaults(for kind: TimerKind) -> WorkoutSpec {
        let w = defaultWarmup
        switch kind {
        case .countdown: return WorkoutSpec(kind: kind, work: 300)
        case .interval: return WorkoutSpec(kind: kind, warmup: w, work: 40, rest: 20, rounds: 8)
        case .doubleInterval:
            return WorkoutSpec(kind: kind, warmup: w, work: 10, rest: 120, reps: 3, sets: 3, setBreak: 15, switchTime: 5)
        case .repeaters: return WorkoutSpec(kind: kind, warmup: w, work: 7, rest: 180, reps: 6, sets: 3, setBreak: 3)
        case .tabata: return WorkoutSpec(kind: kind, warmup: w, work: 20, rest: 10, rounds: 8)
        case .emom: return WorkoutSpec(kind: kind, warmup: w, work: 60, rounds: 10)
        case .amrap: return WorkoutSpec(kind: kind, warmup: w, work: 720)
        case .forTime: return WorkoutSpec(kind: kind, warmup: w, timeCap: 900)
        case .custom:
            return WorkoutSpec(kind: kind, steps: [
                CustomStep(phase: .warmup, duration: w),
                CustomStep(phase: .work, duration: 30),
                CustomStep(phase: .rest, duration: 30),
            ], repeatCount: 1)
        }
    }

    public func value(_ f: WorkoutField) -> Int {
        switch f {
        case .warmup: return warmup
        case .work: return work
        case .rest: return rest
        case .reps: return reps
        case .sets: return sets
        case .setBreak: return setBreak
        case .switchTime: return switchTime
        case .timeCap: return timeCap
        case .rounds: return rounds
        case .cooldown: return cooldown
        }
    }

    public mutating func set(_ f: WorkoutField, _ v: Int) {
        let v = max(0, v)
        switch f {
        case .warmup: warmup = v
        case .work: work = max(1, v)
        case .rest: rest = v
        case .reps: reps = max(1, v)
        case .sets: sets = max(1, v)
        case .setBreak: setBreak = v
        case .switchTime: switchTime = v
        case .timeCap: timeCap = v
        case .rounds: rounds = max(1, v)
        case .cooldown: cooldown = v
        }
    }

    /// Switch type, keeping values that still make sense and filling sensible defaults for the rest.
    public func converted(to newKind: TimerKind) -> WorkoutSpec {
        guard newKind != kind else { return self }
        var s = WorkoutSpec.defaults(for: newKind)
        // Work and rest carry over between the work/rest types (Tabata values can seed the others, not the reverse).
        let ownTiming: Set<TimerKind> = [.tabata, .emom, .countdown, .custom, .amrap, .forTime]
        if !ownTiming.contains(newKind) && (kind == .tabata || !ownTiming.contains(kind)) {
            s.work = work
            s.rest = rest
        }
        // Repeaters and double intervals share the reps/sets structure.
        let setBased: Set<TimerKind> = [.repeaters, .doubleInterval]
        if setBased.contains(kind) && setBased.contains(newKind) {
            s.reps = reps
            s.sets = sets
            s.setBreak = setBreak
        }
        if newKind != .countdown && newKind != .custom {
            s.warmup = warmup
            s.cooldown = cooldown
        }
        if newKind == .custom && kind != .custom {
            s.steps = compile().map { CustomStep(phase: $0.phase, duration: $0.duration) }
            if s.steps.isEmpty { s.steps = WorkoutSpec.defaults(for: .custom).steps }
        }
        return s
    }

    public var totalSeconds: Int { compile().reduce(0) { $0 + $1.duration } }

    /// For Time with no cap: there's no meaningful total length.
    public var isOpenEnded: Bool { kind == .forTime && timeCap <= 0 }

    /// How long an uncapped For Time block is allowed to run.
    public static let openEndedLimit = 2 * 3600
}

public struct Segment: Equatable, Sendable {
    public var phase: Phase
    public var duration: Int
    /// What to call this segment in compact places (Live Activity, "Next"): the custom step name if there is one.
    public var label: String
    /// The name the user gave a custom step ("Barbell squats"), or empty. The timer screen shows it under the phase.
    public var name: String
    /// e.g. "Set 2 of 3 · Rep 3 of 6"
    public var detail: String
    /// AMRAP / For Time main block: tapping the screen counts a round.
    public var countsRounds: Bool
    /// For Time main block: the clock shows elapsed time instead of time left.
    public var countsUp: Bool
    /// For Time with no cap: `duration` is only a safety limit, so totals and countdown cues don't apply.
    public var openEnded: Bool

    public init(phase: Phase, duration: Int, label: String? = nil, name: String = "", detail: String = "",
                countsRounds: Bool = false, countsUp: Bool = false, openEnded: Bool = false) {
        self.phase = phase
        self.duration = duration
        self.label = (label?.isEmpty == false ? label! : phase.title)
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.detail = detail
        self.countsRounds = countsRounds
        self.countsUp = countsUp
        self.openEnded = openEnded
    }
}

extension WorkoutSpec {
    /// Flattens the workout into the ordered list of segments the timer plays.
    public func compile() -> [Segment] {
        var out: [Segment] = []
        func add(_ p: Phase, _ d: Int, label: String? = nil, name: String = "", detail: String = "") {
            if d > 0 { out.append(Segment(phase: p, duration: d, label: label, name: name, detail: detail)) }
        }
        let hasWarmCool = kind != .countdown && kind != .custom
        if hasWarmCool { add(.warmup, warmup) }

        switch kind {
        case .countdown:
            add(.work, work, label: "Timer")
        case .interval, .tabata:
            let n = max(1, rounds)
            for r in 1...n {
                let d = "Round \(r) of \(n)"
                add(.work, work, detail: d)
                if r < n { add(.rest, rest, detail: d) }
            }
        case .doubleInterval:
            let ns = max(1, sets), nr = max(1, reps)
            for s in 1...ns {
                for r in 1...nr {
                    let d = ns > 1 ? "Set \(s) of \(ns) · Rep \(r) of \(nr)" : "Rep \(r) of \(nr)"
                    add(.work, work, detail: "\(d) · Side 1")
                    add(.switchSides, switchTime, detail: d)
                    add(.work, work, detail: "\(d) · Side 2")
                    if r < nr { add(.setBreak, setBreak, detail: d) }
                }
                if s < ns { add(.rest, rest, detail: "After set \(s) of \(ns)") }
            }
        case .emom:
            let n = max(1, rounds)
            for r in 1...n { add(.work, work, detail: "Round \(r) of \(n)") }
        case .amrap:
            out.append(Segment(phase: .work, duration: max(1, work), label: "AMRAP", countsRounds: true))
        case .forTime:
            let open = timeCap <= 0
            out.append(Segment(phase: .work, duration: open ? WorkoutSpec.openEndedLimit : timeCap, label: "For time",
                               detail: open ? "" : "\(formatClock(timeCap)) cap",
                               countsRounds: true, countsUp: true, openEnded: open))
        case .repeaters:
            let ns = max(1, sets), nr = max(1, reps)
            for s in 1...ns {
                for r in 1...nr {
                    let d = "Set \(s) of \(ns) · Rep \(r) of \(nr)"
                    add(.work, work, detail: d)
                    if r < nr { add(.setBreak, setBreak, detail: d) }
                }
                if s < ns { add(.rest, rest, detail: "After set \(s) of \(ns)") }
            }
        case .custom:
            let n = max(1, repeatCount)
            for r in 1...n {
                for st in steps {
                    add(st.phase, st.duration, label: st.label, name: st.label, detail: n > 1 ? "Round \(r) of \(n)" : "")
                }
            }
        }

        if hasWarmCool { add(.cooldown, cooldown) }
        return out
    }
}

/// "0:07", "13:51", "1:02:03"
public func formatClock(_ seconds: Int) -> String {
    let s = max(0, seconds)
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
    return String(format: "%d:%02d", m, sec)
}
