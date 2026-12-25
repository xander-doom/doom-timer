import Foundation
import SwiftData
import DoomTimerCore

/// One completed workout. Keeps its own copy of the timer's structure, so editing or deleting the saved timer
/// later doesn't change the history.
@Model
final class WorkoutLog {
    var uuid: UUID = UUID()
    var startedAt: Date = Date()
    var completedAt: Date = Date()
    var timerName: String = ""
    var specData: Data = Data()
    /// Wall-clock time from start to finish, not counting pauses.
    var activeSeconds: Int = 0
    var notes: String = ""

    // AMRAP / For Time results. Every new property needs a default so existing History opens without a migration.
    /// Rounds counted by tapping, or nil for timers that don't count rounds.
    var rounds: Int? = nil
    /// Reps of an unfinished round, added on the finish screen.
    var extraReps: Int = 0
    /// Per-round split times in seconds, JSON-encoded [Int].
    var roundSplitsData: Data? = nil
    /// For Time: seconds from the start of the block to the Finish tap (or the cap).
    var resultSeconds: Int? = nil
    /// For Time: the cap ran out before Finish was tapped.
    var capped: Bool = false

    init(timerName: String, spec: WorkoutSpec, startedAt: Date, completedAt: Date, activeSeconds: Int) {
        self.uuid = UUID()
        self.timerName = timerName
        self.specData = (try? JSONEncoder().encode(spec)) ?? Data()
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.activeSeconds = activeSeconds
    }

    var spec: WorkoutSpec {
        (try? JSONDecoder().decode(WorkoutSpec.self, from: specData)) ?? .defaults(for: .interval)
    }

    var roundSplits: [Int] {
        get { roundSplitsData.flatMap { try? JSONDecoder().decode([Int].self, from: $0) } ?? [] }
        set { roundSplitsData = try? JSONEncoder().encode(newValue) }
    }

    /// "8 rounds + 5 reps", "14:37", "Capped · 6 rounds", or nil for timers without a result.
    var resultText: String? {
        guard let rounds else { return nil }
        let roundsText = rounds == 1 ? "1 round" : "\(rounds) rounds"
        let reps = extraReps > 0 ? " + \(extraReps) rep\(extraReps == 1 ? "" : "s")" : ""
        if let resultSeconds, !capped { return formatClock(resultSeconds) }
        if capped { return "Capped · \(roundsText)\(reps)" }
        return roundsText + reps
    }

    /// Compact version for list rows: "8 rounds", "8 + 5", "14:37", "Cap · 6 + 3".
    var shortResult: String? {
        guard let rounds else { return nil }
        let r = extraReps > 0 ? "\(rounds) + \(extraReps)" : (rounds == 1 ? "1 round" : "\(rounds) rounds")
        if let resultSeconds, !capped { return formatClock(resultSeconds) }
        return capped ? "Cap · \(r)" : r
    }
}
