import WidgetKit
import SwiftUI
import ActivityKit

/// Lock Screen, Dynamic Island and (on a paired Apple Watch) the Smart Stack.
struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            ActivityContentView(state: context.state, name: context.attributes.workoutName)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            let color = PhasePalette.color(s.phase)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.isFinished ? "Done" : s.label).font(.headline).foregroundStyle(color)
                        if !s.detail.isEmpty {
                            Text(s.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        if let rounds = s.rounds {
                            Text("\(rounds)").font(.headline.monospacedDigit())
                            Text(rounds == 1 ? "round" : "rounds").font(.caption2).foregroundStyle(.secondary)
                        } else {
                            TotalLeftText(state: s).font(.headline.monospacedDigit())
                            Text("left").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    CountdownText(state: s)
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        SegmentProgress(state: s)
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.isPaused ? "Paused" : "Next: \(s.nextLabel)")
                                Text("\(min(s.segmentIndex + 1, s.segmentCount)) of \(s.segmentCount)")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            Spacer()
                            ActivityControls(state: s)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Circle().fill(color).frame(width: 10, height: 10)
                    Text(s.isPaused ? "II" : String(s.label.prefix(5)))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                }
            } compactTrailing: {
                CountdownText(state: s)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(color)
                    .frame(maxWidth: 44)
            } minimal: {
                CountdownText(state: s)
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(color)
                    .frame(maxWidth: 36)
            }
            .keylineTint(color)
        }
        .supplementalActivityFamilies([.small])
    }
}

/// Picks the Apple Watch Smart Stack layout for the small family and the Lock Screen layout otherwise.
struct ActivityContentView: View {
    let state: TimerActivityAttributes.ContentState
    let name: String
    @Environment(\.activityFamily) private var family

    var body: some View {
        switch family {
        case .small:
            WatchActivityView(state: state)
        default:
            LockScreenView(state: state, name: name)
        }
    }
}
