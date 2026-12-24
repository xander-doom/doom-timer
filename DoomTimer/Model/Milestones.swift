import Foundation
import SwiftData
import DoomTimerCore

/// Counts completed workouts on this device and decides whether the finish screen should ask for a rating or a tip.
/// The count is kept separately from History, so deleting log entries doesn't re-trigger or skip a milestone.
enum Milestones {
    private static let countKey = "completedWorkoutCount"
    private static let donationOptOutKey = "donationPromptOptOut"

    static var completedCount: Int { UserDefaults.standard.integer(forKey: countKey) }

    /// The user tapped "Don't ask me again" on the tip dialog.
    static var donationOptedOut: Bool {
        get { UserDefaults.standard.bool(forKey: donationOptOutKey) }
        set { UserDefaults.standard.set(newValue, forKey: donationOptOutKey) }
    }

    /// Call once per completed workout, after it's logged. Returns the new total.
    @discardableResult
    static func recordCompletion(context: ModelContext) -> Int {
        let defaults = UserDefaults.standard
        // First run with this counter: start from the workouts already in History (this one included).
        let n = defaults.object(forKey: countKey) == nil
            ? max(1, (try? context.fetchCount(FetchDescriptor<WorkoutLog>())) ?? 1)
            : defaults.integer(forKey: countKey) + 1
        defaults.set(n, forKey: countKey)
        return n
    }

    #if DEBUG
    /// `-workoutcount <n>`: pretend n workouts are done, so the next one completed is n + 1.
    static func applyDebugArguments() {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-workoutcount"), i + 1 < args.count, let n = Int(args[i + 1]) {
            UserDefaults.standard.set(n, forKey: countKey)
            donationOptedOut = false
        }
    }
    #endif
}
