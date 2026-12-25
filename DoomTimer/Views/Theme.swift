import SwiftUI
import DoomTimerCore

extension Phase {
    var color: Color { PhasePalette.color(rawValue) }
}

/// Colored bar of every segment, each as wide as its share of the workout's time. Past segments go grey.
struct SegmentTimeline: View {
    let segments: [Segment]
    var current: Int? = nil
    var height: CGFloat = 5
    var spacing: CGFloat = 3

    var body: some View {
        GeometryReader { geo in
            let widths = Self.widths(durations: segments.map(\.duration), total: geo.size.width, gap: gap)
            HStack(alignment: .center, spacing: gap) {
                ForEach(Array(segments.enumerated()), id: \.offset) { i, seg in
                    let isPast = current.map { i < $0 } ?? false
                    let isCurrent = current == i
                    let color = seg.phase.color
                    RoundedRectangle(cornerRadius: min(height / 2, widths[i] / 2))
                        .fill(isPast ? PhasePalette.past : color)
                        .frame(width: widths[i], height: isCurrent ? height + 4 : height)
                        .shadow(color: isCurrent ? color.opacity(0.8) : .clear, radius: 4)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(height: height + 4)
        .accessibilityElement()
        .accessibilityLabel(current.map { "Segment \($0 + 1) of \(segments.count)" } ?? "\(segments.count) segments")
    }

    private var gap: CGFloat {
        segments.count > 60 ? 1 : (segments.count > 30 ? min(spacing, 2) : spacing)
    }

    /// Every bar gets a small minimum width so even a 3-second break stays visible; the rest of the width is
    /// shared out in proportion to duration.
    static func widths(durations: [Int], total: CGFloat, gap: CGFloat) -> [CGFloat] {
        let n = durations.count
        guard n > 0 else { return [] }
        let available = max(0, total - gap * CGFloat(n - 1))
        let minWidth = min(2, available / CGFloat(n))
        let spare = available - minWidth * CGFloat(n)
        let sum = CGFloat(max(1, durations.reduce(0, +)))
        return durations.map { minWidth + spare * CGFloat($0) / sum }
    }
}

extension WorkoutSpec {
    /// Total length for lists and the editor; an uncapped For Time has none.
    var totalLabel: String { isOpenEnded ? "No cap" : formatClock(totalSeconds) }

    /// One-line description for lists, e.g. "Repeaters · 3×6 · 7s/3s".
    var summary: String {
        let s = self
        switch s.kind {
        case .repeaters: return "Repeaters · \(s.sets)×\(s.reps) · \(s.work)s/\(s.setBreak)s"
        case .doubleInterval:
            let reps = s.sets > 1 ? "\(s.sets)×\(s.reps)" : "\(s.reps) reps"
            return "Double interval · \(reps) · 2×\(formatClock(s.work))"
        case .interval: return "Interval · \(s.rounds) rounds · \(formatClock(s.work))/\(formatClock(s.rest))"
        case .tabata: return "Tabata · \(s.rounds) rounds · \(s.work)s/\(s.rest)s"
        case .emom: return "EMOM · \(s.rounds) × \(formatClock(s.work))"
        case .amrap: return "AMRAP · \(formatClock(s.work))"
        case .forTime: return s.timeCap > 0 ? "For time · \(formatClock(s.timeCap)) cap" : "For time · no cap"
        case .countdown: return "Countdown"
        case .custom: return "Custom · \(s.steps.count) steps\(s.repeatCount > 1 ? " × \(s.repeatCount)" : "")"
        }
    }
}
