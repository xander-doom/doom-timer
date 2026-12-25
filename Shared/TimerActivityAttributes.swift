import Foundation
import ActivityKit

/// Shared between the app (which starts and updates the activity) and the widget extension (which draws it).
/// Phases travel as raw strings so the widget doesn't need the core package.
struct TimerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: String
        var label: String
        var detail: String
        var nextLabel: String
        var segmentStart: Date
        var segmentEnd: Date
        var workoutEnd: Date
        var isPaused: Bool
        /// Whole seconds left when paused (timer text can't freeze, so the widget shows these instead).
        var pausedRemaining: Int
        var pausedTotalRemaining: Int
        var pausedProgress: Double
        var segmentIndex: Int
        var segmentCount: Int
        var isFinished: Bool
        /// For Time: the countdown text and progress run upward (pausedRemaining then holds elapsed seconds).
        var countsUp: Bool? = nil
        /// AMRAP / For Time block: rounds counted so far, shown instead of the total time left.
        var rounds: Int? = nil
    }

    var workoutName: String
}
