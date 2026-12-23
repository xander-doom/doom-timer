import WidgetKit
import SwiftUI
import ActivityKit

struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            LockScreenView(state: context.state, name: context.attributes.workoutName)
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
                        TotalLeftText(state: s).font(.headline.monospacedDigit())
                        Text("left").font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    CountdownText(state: s)
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        SegmentProgress(state: s)
                        HStack {
                            Text(s.isPaused ? "Paused" : "Next: \(s.nextLabel)")
                            Spacer()
                            Text("\(min(s.segmentIndex + 1, s.segmentCount)) of \(s.segmentCount)")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
    }
}
