import SwiftUI
import StoreKit
import DoomTimerCore

/// The OLED-dark timer screen.
/// Single tap pauses or resumes immediately. Double tap left or right skips back or forward, and always leaves the
/// timer running. There are deliberately no swipe gestures, so swiping up to leave the app can't skip a segment.
/// AMRAP and For Time are different: a tap counts a round, and a small button at the top pauses.
struct TimerView: View {
    @Environment(TimerEngine.self) private var engine
    @State private var confirmExit = false
    @State private var showNotes = false
    @State private var showDonation = false
    @State private var askedForMilestone = false
    @Environment(\.requestReview) private var requestReview
    @State private var lastTap: (time: Date, right: Bool)?
    @Environment(\.horizontalSizeClass) private var hSize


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
                    .accessibilityLabel(engine.isPaused ? "Resume" : (engine.countsRounds ? "Count a round" : "Pause"))
                    .accessibilityAction(named: "Skip forward") { engine.skip(1) }
                    .accessibilityAction(named: "Go back") { engine.skip(-1) }

                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: engine.isPaused || engine.isFinished)) { ctx in
                    if let snap = engine.snapshot(at: ctx.date) {
                        content(snap, size: geo.size)
                    }
                }
                .allowsHitTesting(false)

                if engine.isFinished {
                    finished
                }

                if engine.countsRounds && !engine.isFinished {
                    TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                        if let snap = engine.snapshot(at: ctx.date) {
                            roundControls(snap, size: geo.size)
                        }
                    }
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
                        if engine.countsRounds && !engine.isFinished {
                            Button { engine.togglePause() } label: {
                                Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Color(hex: 0xD4D4D8))
                                    .frame(width: 44, height: 44)
                                    .overlay(Circle().stroke(Color(hex: 0x2E2E33), lineWidth: 1))
                            }
                            .accessibilityLabel(engine.isPaused ? "Resume" : "Pause")
                        }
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
        // AMRAP / For Time: a tap counts a round (or resumes, if paused). No double-tap skipping here.
        if engine.countsRounds {
            if engine.isPaused { engine.resume() } else { engine.addRound() }
            return
        }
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

    /// iPhone (and narrow iPad windows) get the original layout at 1x. Full-size iPads scale it up, and in landscape
    /// put the dial beside the labels.
    @ViewBuilder
    private func content(_ s: TimerEngine.Snapshot, size: CGSize) -> some View {
        if hSize == .regular && size.width > size.height * 1.15 {
            let dial = max(310, min(size.height * 0.62, size.width * 0.45))
            wideContent(s, dial: dial, k: dial / 310)
        } else if hSize == .regular {
            tallContent(s, k: max(1, min(2, size.width / 420, size.height / 760)))
        } else {
            tallContent(s, k: 1)
        }
    }

    @ViewBuilder
    private func tallContent(_ s: TimerEngine.Snapshot, k: CGFloat) -> some View {
        if engine.countsRounds {
            tallRoundContent(s, k: k)
        } else {
            tallIntervalContent(s, k: k)
        }
    }

    private func tallIntervalContent(_ s: TimerEngine.Snapshot, k: CGFloat) -> some View {
        let paused = engine.isPaused
        return VStack(spacing: 0) {
            header(s, k: k, alignment: .center)
                .frame(minHeight: 96 * k, alignment: .top)
                .padding(.top, 64 + 16 * (k - 1))

            Spacer(minLength: 12)
            dial(s, size: 310 * k, k: k)
            Spacer(minLength: 12)

            // Reserved space so pausing doesn't move anything; only the opacity changes.
            hints(k: k)
                .opacity(paused ? 1 : 0)
                .padding(.bottom, 18 * k)

            HStack(alignment: .bottom) {
                infoBlock("Next", nextText(s), alignment: .leading, k: k)
                Spacer()
                infoBlock("Total left", totalText(s), alignment: .trailing, k: k)
            }
            .padding(.bottom, 26 * k)

            resumeHint(k: k)
                .padding(.bottom, 18)
                .opacity(paused ? 1 : 0)

            SegmentTimeline(segments: engine.segments, current: s.index, height: 5 * min(k, 1.5))
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 28 * k)
    }

    /// AMRAP / For Time: the round count and split times take the place of "Next" and "Total left".
    private func tallRoundContent(_ s: TimerEngine.Snapshot, k: CGFloat) -> some View {
        VStack(spacing: 0) {
            header(s, k: k, alignment: .center)
                .frame(minHeight: 96 * k, alignment: .top)
                .padding(.top, 64 + 16 * (k - 1))
            Spacer(minLength: 12)
            dial(s, size: 310 * k, k: k)
            Spacer(minLength: 12)
            HStack(alignment: .bottom) {
                roundCount(k: k, alignment: .leading)
                Spacer()
                roundSplitBlock(s, k: k, alignment: .trailing)
            }
            .padding(.bottom, 14 * k)
            roundStatus(s, k: k)
                .padding(.bottom, 14)
            // Space for the Undo / Finish buttons, which sit in a tappable layer above this one.
            Color.clear.frame(height: Self.roundButtonHeight(k))
                .padding(.bottom, 14)
            SegmentTimeline(segments: engine.segments, current: s.index, height: 5 * min(k, 1.5))
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 28 * k)
    }

    static func roundButtonHeight(_ k: CGFloat) -> CGFloat { 44 * min(k, 1.4) }

    /// iPad landscape: dial on the left, phase and times on the right, hints and the timeline across the bottom.
    private func wideContent(_ s: TimerEngine.Snapshot, dial size: CGFloat, k: CGFloat) -> some View {
        let paused = engine.isPaused
        let rounds = engine.countsRounds
        return VStack(spacing: 0) {
            Spacer(minLength: 64)
            HStack(spacing: 64 * k) {
                dial(s, size: size, k: k)
                VStack(alignment: .leading, spacing: 30 * k) {
                    header(s, k: k, alignment: .leading)
                    if rounds {
                        roundCount(k: k, alignment: .leading)
                        roundSplitBlock(s, k: k, alignment: .leading)
                    } else {
                        infoBlock("Next", nextText(s), alignment: .leading, k: k)
                        infoBlock("Total left", totalText(s), alignment: .leading, k: k)
                    }
                }
                .frame(minWidth: 220 * k, alignment: .leading)
            }
            Spacer(minLength: 16)
            if rounds {
                roundStatus(s, k: k)
                    .padding(.bottom, 14)
                Color.clear.frame(height: Self.roundButtonHeight(k))
                    .padding(.bottom, 14)
            } else {
                ZStack {
                    hints(k: k)
                    resumeHint(k: k)
                }
                .opacity(paused ? 1 : 0)
                .padding(.bottom, 20)
            }
            SegmentTimeline(segments: engine.segments, current: s.index, height: 8)
                .padding(.bottom, 24)
        }
        .padding(.horizontal, 48)
    }

    private func header(_ s: TimerEngine.Snapshot, k: CGFloat, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 6 * k) {
            // A custom step name goes under the phase, big and white, so it can be read from a distance.
            let name = s.segment.name
            Text((name.isEmpty ? s.segment.label : s.segment.phase.title).uppercased())
                .font(.system(size: 14 * k, weight: .semibold))
                .tracking(14 * k * 0.28)
                .foregroundStyle(s.segment.phase.color)
            if !name.isEmpty {
                Text(name)
                    .font(.system(size: 34 * k, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(alignment == .center ? .center : .leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            }
            Text(s.segment.detail.isEmpty ? engine.workoutName : s.segment.detail)
                .font(.system(size: 14 * k))
                .foregroundStyle(PhasePalette.muted)
            if engine.isPaused {
                Label("Paused", systemImage: "pause.fill")
                    .font(.system(size: 12 * k, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(0.7 * k)
                    .padding(.horizontal, 12 * k).padding(.vertical, 5 * k)
                    .background(Capsule().fill(Color(hex: 0x18181B)))
                    .foregroundStyle(Color(hex: 0xE4E4E7))
                    .padding(.top, 6 * k)
            }
        }
    }

    private func dial(_ s: TimerEngine.Snapshot, size: CGFloat, k: CGFloat) -> some View {
        let color = s.segment.phase.color
        let paused = engine.isPaused
        let line = 8 * min(k, 1.75)
        let digits: CGFloat = s.displaySeconds >= 600 ? 96 : (s.displaySeconds >= 60 || s.segment.countsUp ? 120 : 168)
        return ZStack {
            Circle().stroke(PhasePalette.track, lineWidth: line)
            // Drains clockwise: the remaining arc ends at 12 o'clock, its leading edge moves clockwise.
            // Count-up blocks fill clockwise instead.
            Circle()
                .trim(from: s.segment.countsUp ? 0 : 1 - s.fraction, to: s.segment.countsUp ? s.fraction : 1)
                .stroke(paused ? Color(hex: 0x3F3F46) : color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: paused ? .clear : color.opacity(0.75), radius: 10 * min(k, 1.5))
            Text(s.segment.countsUp ? formatClock(s.displaySeconds) : formatSeconds(s.displaySeconds))
                .font(.system(size: digits * size / 310, weight: .medium, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(paused ? Color(hex: 0x71717A) : .white)
                .shadow(color: paused ? .clear : color.opacity(0.45), radius: 28 * min(k, 1.5))
                .padding(.horizontal, 30 * size / 310)
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(s.segment.countsUp ? "\(s.displaySeconds) seconds elapsed" : "\(s.displaySeconds) seconds left in \(s.segment.label)")
    }

    // MARK: AMRAP / For Time

    private func roundCount(k: CGFloat, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2 * k) {
            Text("ROUNDS")
                .font(.system(size: 12 * k))
                .tracking(12 * k * 0.08)
                .foregroundStyle(PhasePalette.faint)
            Text("\(engine.roundTaps.count)")
                .font(.system(size: 56 * k, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .animation(.snappy, value: engine.roundTaps.count)
        }
        .accessibilityElement(children: .combine)
    }

    /// Time on the current round, and the last round's split.
    private func roundSplitBlock(_ s: TimerEngine.Snapshot, k: CGFloat, alignment: HorizontalAlignment) -> some View {
        let inBlock = s.segment.countsRounds
        let taps = engine.roundTaps
        let current = inBlock ? max(0, s.elapsed - (taps.last ?? 0)) : 0
        let last = taps.count > 0 ? roundSplits(taps).last : nil
        return VStack(alignment: alignment, spacing: 4 * k) {
            infoBlock("This round", formatClock(Int(current.rounded(.down))), alignment: alignment, k: k)
            Text(last.map { "Last round \(formatClock($0))" } ?? " ")
                .font(.system(size: 13 * k))
                .foregroundStyle(PhasePalette.muted)
                .monospacedDigit()
        }
    }

    private func roundStatus(_ s: TimerEngine.Snapshot, k: CGFloat) -> some View {
        let text: String
        if engine.isPaused { text = "Paused · tap anywhere to resume" }
        else if s.segment.countsRounds { text = "Tap anywhere to count a round" }
        else if s.segment.phase == .warmup { text = "Rounds count once the warm-up ends" }
        else { text = " " }
        return Text(text)
            .font(.system(size: 13 * min(k, 1.4)))
            .foregroundStyle(PhasePalette.muted)
    }

    /// Undo and Finish. A separate, tappable layer: the timer content above ignores touches so taps reach the
    /// round counter underneath.
    private func roundControls(_ s: TimerEngine.Snapshot, size: CGSize) -> some View {
        let wide = hSize == .regular && size.width > size.height * 1.15
        let k: CGFloat = {
            if wide { return max(310, min(size.height * 0.62, size.width * 0.45)) / 310 }
            if hSize == .regular { return max(1, min(2, size.width / 420, size.height / 760)) }
            return 1
        }()
        let h = Self.roundButtonHeight(k)
        let timelineHeight = wide ? 8 : 5 * min(k, 1.5)
        let bottom = (wide ? 24 : 20) + timelineHeight + 14
        return VStack {
            Spacer()
            HStack {
                if s.segment.countsRounds && !engine.roundTaps.isEmpty {
                    Button { engine.undoRound() } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                            .font(.system(size: 15 * min(k, 1.4), weight: .semibold))
                            .foregroundStyle(Color(hex: 0xD4D4D8))
                            .padding(.horizontal, 18 * min(k, 1.4))
                            .frame(height: h)
                            .overlay(Capsule().stroke(Color(hex: 0x2E2E33), lineWidth: 1))
                    }
                    .accessibilityLabel("Undo last round")
                }
                Spacer()
                if s.segment.countsUp {
                    Button { engine.finishBlock() } label: {
                        Label("Finish", systemImage: "checkmark")
                            .font(.system(size: 15 * min(k, 1.4), weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22 * min(k, 1.4))
                            .frame(height: h)
                            .background(Capsule().fill(PhasePalette.color("work")))
                    }
                }
            }
            .padding(.horizontal, wide ? 48 : 28 * k)
            .padding(.bottom, bottom)
        }
    }

    private func nextText(_ s: TimerEngine.Snapshot) -> String {
        s.next.map { "\($0.label) · \(formatClock($0.duration))" } ?? "Finish"
    }

    private func totalText(_ s: TimerEngine.Snapshot) -> String {
        formatClock(Int(s.totalRemaining.rounded(.up)))
    }

    private func resumeHint(k: CGFloat) -> some View {
        Text("Tap anywhere to resume")
            .font(.system(size: 13 * min(k, 1.4)))
            .foregroundStyle(PhasePalette.muted)
    }

    private func infoBlock(_ label: String, _ value: String, alignment: HorizontalAlignment, k: CGFloat) -> some View {
        VStack(alignment: alignment, spacing: 4 * k) {
            Text(label.uppercased())
                .font(.system(size: 12 * k))
                .tracking(12 * k * 0.08)
                .foregroundStyle(PhasePalette.faint)
            Text(value)
                .font(.system(size: 20 * k, weight: .medium))
                .foregroundStyle(Color(hex: 0xF4F4F5))
                .monospacedDigit()
        }
    }

    private func hints(k: CGFloat) -> some View {
        let k = min(k, 1.4)
        return HStack {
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
        .font(.system(size: 12 * k))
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
            if let log = engine.completedLog, log.rounds != nil {
                WorkoutResultView(log: log)
                    .padding(.top, 6)
            }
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

/// The AMRAP / For Time result on the finish screen, with a stepper for reps of an unfinished round.
struct WorkoutResultView: View {
    @Bindable var log: WorkoutLog

    var body: some View {
        let rounds = log.rounds ?? 0
        let finishedForTime = log.resultSeconds != nil && !log.capped
        VStack(spacing: 6) {
            if finishedForTime, let t = log.resultSeconds {
                Text(formatClock(t))
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(rounds == 1 ? "1 round" : "\(rounds) rounds")
                    .foregroundStyle(PhasePalette.muted)
            } else {
                Text("\(rounds)")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(log.capped ? "rounds · time cap reached" : (rounds == 1 ? "round" : "rounds"))
                    .foregroundStyle(PhasePalette.muted)
                // Reps of the round that was under way when time ran out.
                HStack(spacing: 14) {
                    stepButton("minus") { log.extraReps = max(0, log.extraReps - 1) }
                        .disabled(log.extraReps == 0)
                    Text("+ \(log.extraReps) rep\(log.extraReps == 1 ? "" : "s")")
                        .font(.system(size: 17, weight: .semibold))
                        .monospacedDigit()
                        .frame(minWidth: 96)
                    stepButton("plus") { log.extraReps += 1 }
                }
                .padding(.top, 8)
            }
        }
        .onChange(of: log.extraReps) { _, _ in try? log.modelContext?.save() }
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 40, height: 40)
                .overlay(Circle().stroke(Color(hex: 0x3A3A3C)))
        }
        .accessibilityLabel(icon == "plus" ? "Add a rep" : "Remove a rep")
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
