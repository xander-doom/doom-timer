import Foundation
import Observation
import UIKit
import SwiftData
import DoomTimerCore

/// Runs a workout. Lives at app level (not inside the timer screen) so dialogs and screen changes never stall it.
@Observable
@MainActor
final class TimerEngine {
    struct Snapshot {
        var index: Int
        var segment: Segment
        var next: Segment?
        var remaining: Double
        var totalRemaining: Double
        /// 1 = full, 0 = empty. For count-up blocks: how much of the cap has been used (or of the current minute,
        /// with no cap).
        var fraction: Double
        var finished: Bool

        var elapsed: Double { Double(segment.duration) - remaining }
        /// Whole seconds to show: time left, or for For Time, time elapsed.
        var displaySeconds: Int { segment.countsUp ? Int(elapsed.rounded(.down)) : Int(remaining.rounded(.up)) }
    }

    private(set) var isActive = false
    private(set) var isPaused = false
    private(set) var isFinished = false
    private(set) var workoutName = ""
    private(set) var segments: [Segment] = []
    /// The log entry saved when the current workout completed, for adding notes from the finish screen.
    private(set) var completedLog: WorkoutLog?
    /// What the finish screen should ask for (a rating or a tip), based on how many workouts are done.
    private(set) var milestone: Milestone?
    private(set) var completedCount = 0
    /// AMRAP / For Time: true while running one of these (taps count rounds instead of pausing).
    private(set) var countsRounds = false
    /// Seconds into the AMRAP / For Time block at which each round was tapped.
    private(set) var roundTaps: [Double] = []
    @ObservationIgnored private var lastRoundTap: Date?
    /// For Time: seconds into the block when Finish was tapped (nil until then, or if the cap ran out).
    @ObservationIgnored private var forTimeResult: Int?
    @ObservationIgnored private let roundHaptic = UIImpactFeedbackGenerator(style: .heavy)

    /// Where completed workouts are logged. Set by the app at launch.
    @ObservationIgnored var logContext: ModelContext?
    @ObservationIgnored private var spec: WorkoutSpec?
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var pausedSince: Date?
    @ObservationIgnored private var pausedTotal: TimeInterval = 0
    @ObservationIgnored private var activityPauseTimeout: DispatchWorkItem?

    @ObservationIgnored private var clock = TimerClock(durations: [])
    @ObservationIgnored private var tracker = ElapsedTracker()
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var lastIndex = 0
    @ObservationIgnored private var lastRemaining: Double = 0
    @ObservationIgnored private var cuePlan: [Cue] = []
    @ObservationIgnored private var settings = TimerSettings.current
    /// The cue (by its remaining-time mark) we've already ducked music for, so prepareForCue fires once per cue.
    @ObservationIgnored private var preparedCueAt: Double?
    @ObservationIgnored private let audio = CuePlayer()
    @ObservationIgnored private let live = LiveActivityController()

    // MARK: Control

    func start(name: String, spec: WorkoutSpec, sound: SoundMode?) {
        let segs = spec.compile()
        guard !segs.isEmpty else { return }
        settings = TimerSettings.current
        if let sound { settings.sound = sound }
        workoutName = name
        self.spec = spec
        countsRounds = spec.kind.countsRounds
        roundTaps = []
        lastRoundTap = nil
        forTimeResult = nil
        startedAt = Date()
        pausedSince = nil
        pausedTotal = 0
        completedLog = nil
        milestone = nil
        segments = segs
        clock = TimerClock(durations: segs.map(\.duration))
        tracker = ElapsedTracker()
        isFinished = false
        isPaused = false
        isActive = true

        audio.start(.from(settings), ducked: true)
        let now = Date()
        tracker.resume(at: now)
        enter(index: 0, playStartCue: true)
        live.start(name: name, state: activityState(at: now))
        UIApplication.shared.isIdleTimerDisabled = true
        startTicker()
    }

    func togglePause() {
        guard isActive, !isFinished else { return }
        isPaused ? resume() : pause()
    }

    func pause() {
        guard isActive, !isPaused, !isFinished else { return }
        tracker.pause(at: Date())
        pausedSince = Date()
        isPaused = true
        // A paused workout leaves the Lock Screen and Dynamic Island; resuming brings it back.
        live.end(immediately: true)
        // Nothing runs while paused: stop ticking and release audio so iOS can suspend the app in the background.
        ticker?.invalidate()
        ticker = nil
        audio.stop()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    // MARK: AMRAP / For Time

    /// Count a round (a tap on the timer screen). Only during the main block, and not twice within 0.4s.
    func addRound() {
        guard isActive, !isPaused, !isFinished else { return }
        let now = Date()
        if let last = lastRoundTap, now.timeIntervalSince(last) < 0.4 { return }
        let p = clock.position(at: tracker.elapsed(at: now))
        let seg = segments[p.index]
        guard seg.countsRounds, !p.finished else { return }
        lastRoundTap = now
        roundTaps.append(Double(seg.duration) - p.remaining)
        roundHaptic.impactOccurred()
        live.update(activityState(at: now))
    }

    func undoRound() {
        guard isActive, !isFinished, !roundTaps.isEmpty else { return }
        roundTaps.removeLast()
        live.update(activityState(at: Date()))
    }

    /// For Time: stop the clock and record the result, then carry on to the cool-down (or finish).
    func finishBlock() {
        guard isActive, !isFinished else { return }
        let p = clock.position(at: tracker.elapsed(at: Date()))
        let seg = segments[p.index]
        guard seg.countsUp else { return }
        forTimeResult = Int((Double(seg.duration) - p.remaining).rounded())
        skip(1)
    }

    /// True while the current segment is the round-counting block.
    func isInRoundBlock(at date: Date = Date()) -> Bool {
        guard isActive, !segments.isEmpty else { return false }
        return segments[clock.position(at: tracker.elapsed(at: date)).index].countsRounds
    }

    /// A pause from the Live Activity's button. Unlike an in-app pause, the activity stays up (showing "Paused" and a
    /// Resume button), and audio stays on so the app can resume instantly without coming to the foreground.
    /// If it's still paused after 10 minutes, it falls back to a normal pause: the activity goes and audio is released.
    func pauseFromActivity() {
        guard isActive, !isPaused, !isFinished else { return }
        let now = Date()
        tracker.pause(at: now)
        pausedSince = now
        isPaused = true
        ticker?.invalidate()
        ticker = nil
        UIApplication.shared.isIdleTimerDisabled = false
        live.update(activityState(at: now))
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.isActive, self.isPaused else { return }
            self.live.end(immediately: true)
            self.audio.stop()
        }
        activityPauseTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 600, execute: timeout)
    }

    /// The Lock Screen and Dynamic Island pause button.
    func handle(_ action: TimerControlAction) {
        switch action {
        case .togglePause: isPaused ? resume() : pauseFromActivity()
        }
    }

    /// Get audio and the ticker back after a pause. Also runs when resuming or skipping from the Live Activity.
    private func resumeRunning() {
        activityPauseTimeout?.cancel()
        activityPauseTimeout = nil
        if let since = pausedSince {
            pausedTotal += Date().timeIntervalSince(since)
            pausedSince = nil
        }
        audio.start(.from(settings), ducked: false)
        UIApplication.shared.isIdleTimerDisabled = true
        if ticker == nil { startTicker() }
    }

    func resume() {
        guard isActive, isPaused, !isFinished else { return }
        let now = Date()
        tracker.resume(at: now)
        isPaused = false
        resumeRunning()
        // Re-baseline so cues crossed while paused don't fire in a burst.
        lastRemaining = clock.position(at: tracker.elapsed(at: now)).remaining
        live.show(name: workoutName, state: activityState(at: now))
    }

    /// Jump forward (+1) or back (-1) one segment. The timer always ends up running.
    func skip(_ delta: Int) {
        guard isActive, !isFinished else { return }
        let now = Date()
        let current = clock.position(at: tracker.elapsed(at: now)).index
        let target = current + delta
        if target >= segments.count {
            if isPaused { resumeRunning() }
            audio.play(.transition(next: nil))
            finish()
            return
        }
        let t = max(0, target)
        tracker.set(clock.startOffset(of: t), at: now)
        tracker.resume(at: now)
        if isPaused {
            isPaused = false
            resumeRunning()
        }
        enter(index: t, playStartCue: true)
        live.show(name: workoutName, state: activityState(at: now))
    }

    func stop() {
        activityPauseTimeout?.cancel()
        activityPauseTimeout = nil
        ticker?.invalidate()
        ticker = nil
        audio.stop()
        live.end(immediately: true)
        UIApplication.shared.isIdleTimerDisabled = false
        isActive = false
        isPaused = false
        isFinished = false
        segments = []
        completedLog = nil
        milestone = nil
    }

    /// Play a sample cue with the current settings (for the volume slider and voice picker).
    func previewSound(_ mode: SoundMode? = nil) {
        guard !isActive else { return }
        var s = TimerSettings.current
        if let mode { s.sound = mode }
        audio.preview(.from(s))
    }

    func appDidEnterBackground() {
        if isActive && TimerSettings.current.pauseWhenClosed { pause() }
        // Muted and Haptic don't keep the app running in the background, so stop ticking until it's back.
        // The clock is wall-time based, so nothing is lost; the Live Activity keeps counting meanwhile.
        if isActive && !settings.sound.usesAudio {
            ticker?.invalidate()
            ticker = nil
        }
    }

    func appDidBecomeActive() {
        // Catch up after a Muted/Haptic workout was in the background. Crossed segments get one transition cue,
        // and a workout that ended meanwhile finishes now.
        if isActive && !isPaused && !isFinished && ticker == nil { startTicker() }
    }

    // MARK: Display

    func snapshot(at date: Date) -> Snapshot? {
        guard isActive, !segments.isEmpty else { return nil }
        let p = clock.position(at: tracker.elapsed(at: date))
        let seg = segments[p.index]
        let next = p.index + 1 < segments.count ? segments[p.index + 1] : nil
        var frac = seg.duration > 0 ? p.remaining / Double(seg.duration) : 0
        if seg.countsUp {
            let elapsed = Double(seg.duration) - p.remaining
            frac = seg.openEnded ? elapsed.truncatingRemainder(dividingBy: 60) / 60 : 1 - frac
        }
        return Snapshot(index: p.index, segment: seg, next: next, remaining: p.remaining,
                        totalRemaining: p.totalRemaining, fraction: max(0, min(1, frac)), finished: p.finished || isFinished)
    }

    // MARK: Internals

    private func startTicker() {
        ticker?.invalidate()
        let t = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func enter(index: Int, playStartCue: Bool) {
        lastIndex = index
        lastRemaining = Double(segments[index].duration)
        preparedCueAt = nil
        let next = index + 1 < segments.count ? segments[index + 1].phase : nil
        cuePlan = planCues(for: segments[index], next: next,
                           options: CueOptions(fifteenSecondCue: settings.fifteenSecondCue, halfwayCue: settings.halfwayCue))
        if playStartCue { audio.play(.transition(next: segments[index].phase)) }
    }

    private func tick() {
        guard isActive, !isPaused, !isFinished else { return }
        let now = Date()
        let p = clock.position(at: tracker.elapsed(at: now))

        if p.finished {
            // Fire whatever is left of the last segment's plan (its "done" cue).
            if let done = cuePlan.last { audio.play(done.kind) }
            finish()
            return
        }

        if p.index != lastIndex {
            // Crossed one or more boundaries. Play a single transition into the new segment, never a backlog.
            audio.play(.transition(next: segments[p.index].phase))
            enter(index: p.index, playStartCue: false)
            lastRemaining = p.remaining
            live.update(activityState(at: now))
            return
        }

        // Boundary cues are handled above, so only in-segment cues fire here.
        for cue in crossedCues(cuePlan, from: lastRemaining, to: p.remaining) {
            if case .transition = cue.kind { continue }
            audio.play(cue.kind)
        }
        lastRemaining = p.remaining
        prepareForUpcomingCue(remaining: p.remaining)
    }

    /// Duck other audio a moment before the next cue, so switching the audio session doesn't delay the cue itself.
    private func prepareForUpcomingCue(remaining: Double) {
        guard settings.duckMusic, settings.sound.usesAudio else { return }
        guard let next = cuePlan.filter({ $0.atRemaining < remaining }).map(\.atRemaining).max() else { return }
        if remaining - next <= 0.2, preparedCueAt != next {
            preparedCueAt = next
            audio.prepareForCue()
        }
    }

    private func finish() {
        ticker?.invalidate()
        ticker = nil
        let now = Date()
        tracker.pause(at: now)
        isFinished = true
        isPaused = false
        UIApplication.shared.isIdleTimerDisabled = false
        live.end(immediately: false, final: activityState(at: now))
        logCompletion(at: now)
        // Let the final cue ring out before releasing the audio session.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self, self.isFinished else { return }
            self.audio.stop()
        }
    }

    /// Save the finished workout to the log right away, so it's kept even if the finish screen is never touched.
    private func logCompletion(at now: Date) {
        guard let logContext, let spec else { return }
        let active = now.timeIntervalSince(startedAt) - pausedTotal
        let log = WorkoutLog(timerName: workoutName, spec: spec, startedAt: startedAt, completedAt: now,
                             activeSeconds: max(0, Int(active.rounded())))
        if spec.kind.countsRounds {
            log.rounds = roundTaps.count
            log.roundSplits = roundSplits(roundTaps)
            if spec.kind == .forTime {
                log.resultSeconds = forTimeResult ?? segments.first(where: \.countsUp)?.duration
                log.capped = forTimeResult == nil
            }
        }
        logContext.insert(log)
        try? logContext.save()
        completedLog = log
        completedCount = Milestones.recordCompletion(context: logContext)
        milestone = Milestone.after(completedWorkouts: completedCount)
    }

    #if DEBUG
    func debugActivityState() -> TimerActivityAttributes.ContentState? {
        isActive && !segments.isEmpty ? activityState(at: Date()) : nil
    }
    #endif

    private func activityState(at now: Date) -> TimerActivityAttributes.ContentState {
        let p = clock.position(at: tracker.elapsed(at: now))
        let seg = segments[p.index]
        let next = p.index + 1 < segments.count ? segments[p.index + 1] : nil
        let elapsed = Double(seg.duration) - p.remaining
        return TimerActivityAttributes.ContentState(
            phase: seg.phase.rawValue,
            label: seg.label,
            detail: seg.detail,
            nextLabel: next.map { "\($0.label) \(formatClock($0.duration))" } ?? "Finish",
            segmentStart: now.addingTimeInterval(-(Double(seg.duration) - p.remaining)),
            segmentEnd: now.addingTimeInterval(p.remaining),
            workoutEnd: now.addingTimeInterval(p.totalRemaining),
            isPaused: isPaused,
            pausedRemaining: seg.countsUp ? Int(elapsed.rounded(.down)) : Int(p.remaining.rounded(.up)),
            pausedTotalRemaining: Int(p.totalRemaining.rounded(.up)),
            pausedProgress: seg.duration > 0 ? (seg.countsUp ? elapsed : p.remaining) / Double(seg.duration) : 0,
            segmentIndex: p.index,
            segmentCount: segments.count,
            isFinished: isFinished,
            countsUp: seg.countsUp,
            rounds: seg.countsRounds ? roundTaps.count : nil)
    }
}
