import SwiftUI
import AppIntents

// Live Activity views, shared so the app can also draw them (for App Store screenshots in DEBUG).


/// Live countdown for the current segment; frozen text when paused.
struct CountdownText: View {
    let state: TimerActivityAttributes.ContentState
    var body: some View {
        if state.isFinished {
            Text("Done")
        } else if state.isPaused {
            Text(clock(state.pausedRemaining))
        } else {
            Text(timerInterval: state.segmentStart...state.segmentEnd, countsDown: state.countsUp != true)
                .multilineTextAlignment(.center)
        }
    }
}

struct TotalLeftText: View {
    let state: TimerActivityAttributes.ContentState
    var body: some View {
        if state.isFinished {
            Text("0:00")
        } else if state.isPaused {
            Text(clock(state.pausedTotalRemaining))
        } else {
            Text(timerInterval: state.segmentStart...state.workoutEnd, countsDown: true)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct SegmentProgress: View {
    let state: TimerActivityAttributes.ContentState
    var body: some View {
        let color = PhasePalette.color(state.phase)
        Group {
            if state.isPaused || state.isFinished {
                ProgressView(value: state.isFinished ? 0 : state.pausedProgress)
            } else {
                ProgressView(timerInterval: state.segmentStart...state.segmentEnd, countsDown: state.countsUp != true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            }
        }
        .progressViewStyle(.linear)
        .tint(color)
    }
}

struct LockScreenView: View {
    let state: TimerActivityAttributes.ContentState
    let name: String

    var body: some View {
        let color = PhasePalette.color(state.phase)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                CountdownText(state: state)
                    .font(.system(size: 44, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 118, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.isFinished ? "Workout complete" : (state.isPaused ? "\(state.label) · Paused" : state.label))
                        .font(.headline)
                        .foregroundStyle(color)
                    if !state.detail.isEmpty {
                        Text(state.detail).font(.caption).foregroundStyle(PhasePalette.muted).lineLimit(1)
                    }
                    if !state.isFinished {
                        Text("Next: \(state.nextLabel)").font(.caption).foregroundStyle(PhasePalette.muted)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    if let rounds = state.rounds {
                        Text("\(rounds)")
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                        Text(rounds == 1 ? "round" : "rounds").font(.caption2).foregroundStyle(PhasePalette.muted)
                    } else {
                        TotalLeftText(state: state)
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(maxWidth: 80, alignment: .trailing)
                        Text("left").font(.caption2).foregroundStyle(PhasePalette.muted)
                    }
                }
            }
            HStack(spacing: 12) {
                SegmentProgress(state: state)
                ActivityControls(state: state)
            }
        }
        .padding(16)
    }
}

/// Pause/resume button for the Lock Screen and the expanded Dynamic Island.
struct ActivityControls: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        if !state.isFinished {
            Button(intent: TogglePauseIntent()) {
                Image(systemName: state.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.16)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.isPaused ? "Resume" : "Pause")
        }
    }
}

/// The Apple Watch Smart Stack layout (iOS 18+ shows iPhone Live Activities on a paired watch).
/// Display only: phase, a big countdown and what's next.
struct WatchActivityView: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        let color = PhasePalette.color(state.phase)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(state.isFinished ? "Done" : (state.isPaused ? "\(state.label) · Paused" : state.label))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color)
                    .lineLimit(1)
            }
            CountdownText(state: state)
                .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)
            Text(state.isFinished ? "Workout complete" : "Next: \(state.nextLabel)")
                .font(.caption2)
                .foregroundStyle(PhasePalette.muted)
                .lineLimit(1)
            SegmentProgress(state: state)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private func clock(_ s: Int) -> String {
    let s = max(0, s)
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
}
