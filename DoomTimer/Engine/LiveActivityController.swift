import ActivityKit
import Foundation

@MainActor
final class LiveActivityController {
    private var activity: Activity<TimerActivityAttributes>?

    static func endStaleActivities() {
        Task {
            for a in Activity<TimerActivityAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func start(name: String, state: TimerActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end(immediately: true)
        do {
            activity = try Activity.request(
                attributes: TimerActivityAttributes(workoutName: name),
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil)
        } catch {
            activity = nil
        }
    }

    /// Update the running activity, or start one if there isn't one (after a pause ended it).
    func show(name: String, state: TimerActivityAttributes.ContentState) {
        if activity == nil {
            start(name: name, state: state)
        } else {
            update(state)
        }
    }

    func update(_ state: TimerActivityAttributes.ContentState) {
        guard let activity else { return }
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    func end(immediately: Bool, final state: TimerActivityAttributes.ContentState? = nil) {
        guard let activity else { return }
        self.activity = nil
        Task {
            let content = state.map { ActivityContent(state: $0, staleDate: nil) }
            await activity.end(content, dismissalPolicy: immediately ? .immediate : .after(.now + 60))
        }
    }
}
