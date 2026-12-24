import SwiftUI
import StoreKit
import DoomTimerCore

/// The OLED-dark timer screen.
/// Single tap pauses or resumes immediately. Double tap left or right skips back or forward, and always leaves the
/// timer running. There are deliberately no swipe gestures, so swiping up to leave the app can't skip a segment.
struct TimerView: View {
    @Environment(TimerEngine.self) private var engine
    @State private var confirmExit = false
    @State private var showNotes = false
    @State private var showDonation = false
    @State private var askedForMilestone = false
    @Environment(\.requestReview) private var requestReview
    @State private var lastTap: (time: Date, right: Bool)?


    var body: some View {
        GeometryReader { geo in
            ZStack {
                // The tap layer sits underneath everything; content above ignores touches except the exit button.
                Color.black
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { value in
                        handleTap(atX: value.location.x, width: geo.size.width)
                    })
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(engine.isPaused ? "Resume" : "Pause")
                    .accessibilityAction(named: "Skip forward") { engine.skip(1) }
                    .accessibilityAction(named: "Go back") { engine.skip(-1) }

                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: engine.isPaused || engine.isFinished)) { ctx in
                    if let snap = engine.snapshot(at: ctx.date) {
                        content(snap)
                    }
                }
                .allowsHitTesting(false)

                if engine.isFinished {
                    finished
                }

                VStack {
                    HStack {
                        Button {
                            if engine.isFinished { engine.stop() } else { confirmExit = true }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color(hex: 0xD4D4D8))
                                .frame(width: 44, height: 44)
                                .overlay(Circle().stroke(Color(hex: 0x2E2E33), lineWidth: 1))
                        }
                        .accessibilityLabel("Exit workout")
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: .debugShowExit)) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { confirmExit = true }
        }
        #endif
        .alert("End workout?", isPresented: $confirmExit) {
            Button("Keep going", role: .cancel) {}
            Button("End workout", role: .destructive) { engine.stop() }
        }
        // The app tint is red; give the dialog the standard system blue so "Keep going" reads as the safe default.
        .tint(Color(uiColor: .systemBlue))
        #if DEBUG
        .overlay {
            if ProcessInfo.processInfo.arguments.contains("-lockpreview") {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    if let st = engine.debugActivityState() { LockScreenPreview(state: st, name: engine.workoutName) }
                }
            }
        }
        #endif
    }

    // MARK: Taps

    private func handleTap(atX x: CGFloat, width: CGFloat) {
        guard !engine.isFinished else { return }
        let right = x > width / 2
        let now = Date()
        if let last = lastTap, now.timeIntervalSince(last.time) < 0.35, last.right == right {
            // Second tap of a double tap: the first tap already toggled pause; skipping resumes.
            lastTap = nil
            engine.skip(right ? 1 : -1)
        } else {
            lastTap = (now, right)
            engine.togglePause()
        }
    }

    // MARK: Layout

    @ViewBuilder
    private func content(_ s: TimerEngine.Snapshot) -> some View {
        let color = s.segment.phase.color
        let paused = engine.isPaused
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(s.segment.label.uppercased())
                    .font(.system(size: 14, weight: .semibold, design: .default))
                    .tracking(14 * 0.28)
                    .foregroundStyle(color)
                Text(s.segment.detail.isEmpty ? engine.workoutName : s.segment.detail)
                    .font(.system(size: 14))
                    .foregroundStyle(PhasePalette.muted)
                if paused {
                    Label("Paused", systemImage: "pause.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .textCase(.uppercase)
                        .tracking(0.7)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(Color(hex: 0x18181B)))
                        .foregroundStyle(Color(hex: 0xE4E4E7))
                        .padding(.top, 6)
                }
            }
            .frame(minHeight: 96, alignment: .top)
            .padding(.top, 64)

            Spacer(minLength: 12)

            ZStack {
                Circle().stroke(PhasePalette.track, lineWidth: 8)
                // Drains clockwise: the remaining arc ends at 12 o'clock, its leading edge moves clockwise.
                Circle()
                    .trim(from: 1 - s.fraction, to: 1)
                    .stroke(paused ? Color(hex: 0x3F3F46) : color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: paused ? .clear : color.opacity(0.75), radius: 10)
                Text(formatSeconds(s.displaySeconds))
                    .font(.system(size: s.displaySeconds >= 600 ? 96 : (s.displaySeconds >= 60 ? 120 : 168), weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(paused ? Color(hex: 0x71717A) : .white)
                    .shadow(color: paused ? .clear : color.opacity(0.45), radius: 28)
                    .padding(.horizontal, 30)
            }
            .frame(width: 310, height: 310)
            .accessibilityElement()
            .accessibilityLabel("\(s.displaySeconds) seconds left in \(s.segment.label)")

            Spacer(minLength: 12)

            // Reserved space so pausing doesn't move anything; only the opacity changes.
            hints
                .opacity(paused ? 1 : 0)
                .padding(.bottom, 18)

            HStack(alignment: .bottom) {
                infoBlock("Next", s.next.map { "\($0.label) · \(formatClock($0.duration))" } ?? "Finish", alignment: .leading)
                Spacer()
                infoBlock("Total left", formatClock(Int(s.totalRemaining.rounded(.up))), alignment: .trailing)
            }
            .padding(.bottom, 26)

            Text("Tap anywhere to resume")
                .font(.system(size: 13))
                .foregroundStyle(PhasePalette.muted)
                .padding(.bottom, 18)
                .opacity(paused ? 1 : 0)

            SegmentTimeline(segments: engine.segments, current: s.index)
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 28)
    }

    private func infoBlock(_ label: String, _ value: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(label.uppercased())
                .font(.system(size: 12))
                .tracking(12 * 0.08)
                .foregroundStyle(PhasePalette.faint)
            Text(value)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Color(hex: 0xF4F4F5))
                .monospacedDigit()
        }
    }

    private var hints: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "chevron.backward.2")
                Text("Double-tap\nto go back")
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Image(systemName: "chevron.forward.2")
                Text("Double-tap\nto skip").multilineTextAlignment(.trailing)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(PhasePalette.muted)
        .accessibilityHidden(true)
    }

    private var finished: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(PhasePalette.color("work"))
            Text("Workout complete")
                .font(.system(size: 28, weight: .semibold))
            Text(engine.workoutName)
                .foregroundStyle(PhasePalette.muted)
            VStack(spacing: 12) {
                if let log = engine.completedLog {
                    Button {
                        showNotes = true
                    } label: {
                        Label(log.notes.isEmpty ? "Add notes" : "Edit notes", systemImage: "square.and.pencil")
                            .font(.headline)
                            .frame(maxWidth: 220)
                            .padding(.vertical, 14)
                            .background(Capsule().stroke(Color(hex: 0x3A3A3C)))
                    }
                    .sheet(isPresented: $showNotes) {
                        WorkoutNotesView(log: log) { engine.stop() }
                    }
                }
                Button {
                    engine.stop()
                } label: {
                    Text("Done")
                        .font(.headline)
                        .frame(maxWidth: 220)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Color(hex: 0x18181B)))
                }
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .foregroundStyle(.white)
        .overlay {
            if showDonation {
                DonationPrompt(completedCount: engine.completedCount) {
                    withAnimation { showDonation = false }
                }
            }
        }
        .task { await askForMilestone() }
    }

    /// After certain workouts, ask for an App Store rating (Apple's own prompt; iOS decides whether it actually
    /// appears) or, on the US storefront, for a tip.
    private func askForMilestone() async {
        guard !askedForMilestone, let milestone = engine.milestone else { return }
        askedForMilestone = true
        switch milestone {
        case .review:
            try? await Task.sleep(for: .seconds(1))
            requestReview()
        case .donation:
            guard !Milestones.donationOptedOut, await SupportLink.isAvailable() else { return }
            try? await Task.sleep(for: .seconds(0.8))
            withAnimation { showDonation = true }
        }
    }

    private func formatSeconds(_ s: Int) -> String {
        s >= 60 ? formatClock(s) : "\(s)"
    }
}

#if DEBUG
/// `-lockpreview`: the real Lock Screen Live Activity view on a mock lock screen, for App Store screenshots
/// (the simulator can't be locked from the command line).
struct LockScreenPreview: View {
    let state: TimerActivityAttributes.ContentState
    let name: String

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0B1026), Color(hex: 0x1E2A5A), Color(hex: 0x3B1E4F)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.top, 70)
                Text("9:41")
                    .font(.system(size: 108, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                LockScreenView(state: state, name: name)
                    .environment(\.colorScheme, .dark)
                    .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 14)
                    .padding(.bottom, 120)
            }
        }
    }
}

extension Notification.Name {
    static let debugShowExit = Notification.Name("debugShowExit")
}
#endif
