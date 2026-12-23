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
}
