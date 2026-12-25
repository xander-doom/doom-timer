import XCTest
@testable import DoomTimerCore

final class CompileTests: XCTestCase {
    func testRepeatersFixtureMatchesWireframe() {
        let spec = WorkoutSpec(kind: .repeaters, warmup: 300, work: 7, rest: 180, reps: 6, sets: 3, setBreak: 3)
        let segs = spec.compile()
        XCTAssertEqual(segs.count, 36)
        XCTAssertEqual(spec.totalSeconds, 13 * 60 + 51)
        XCTAssertEqual(formatClock(spec.totalSeconds), "13:51")
        XCTAssertEqual(segs.first?.phase, .warmup)
        XCTAssertEqual(segs.last?.phase, .work, "no rest at the very end")
        for (i, s) in segs.enumerated() where s.phase == .rest {
            XCTAssertEqual(segs[i - 1].phase, .work, "no set break right before the long rest")
            XCTAssertEqual(s.duration, 180, "rest is the long one, between sets")
        }
        XCTAssertEqual(segs.filter { $0.phase == .rest }.count, 2)
        XCTAssertEqual(segs.filter { $0.phase == .setBreak }.count, 15)
        XCTAssertTrue(segs.filter { $0.phase == .setBreak }.allSatisfy { $0.duration == 3 })
        XCTAssertEqual(segs[17].detail, "Set 2 of 3 · Rep 3 of 6")
    }

    func testIntervalHasNoTrailingRestAndSkipsZeroWarmup() {
        let spec = WorkoutSpec(kind: .interval, warmup: 0, work: 40, rest: 20, rounds: 8)
        let segs = spec.compile()
        XCTAssertEqual(segs.count, 15)
        XCTAssertEqual(segs.first?.phase, .work)
        XCTAssertEqual(segs.last?.phase, .work)
        XCTAssertEqual(spec.totalSeconds, 8 * 40 + 7 * 20)
    }

    func testTabataDefaults() {
        let spec = WorkoutSpec.defaults(for: .tabata)
        XCTAssertEqual(spec.totalSeconds, 10 + 8 * 20 + 7 * 10)
    }

    func testEmomAndCountdown() {
        XCTAssertEqual(WorkoutSpec(kind: .emom, work: 60, rounds: 10).compile().count, 10)
        let c = WorkoutSpec(kind: .countdown, warmup: 99, work: 300, cooldown: 99).compile()
        XCTAssertEqual(c.count, 1, "countdown ignores warm-up and cool-down")
        XCTAssertEqual(c.first?.label, "Timer")
    }

    func testCustomRepeatsAndLabels() {
        let spec = WorkoutSpec(kind: .custom, steps: [
            CustomStep(phase: .work, duration: 10, label: "Max hang"),
            CustomStep(phase: .rest, duration: 0),
            CustomStep(phase: .rest, duration: 120),
        ], repeatCount: 3)
        let segs = spec.compile()
        XCTAssertEqual(segs.count, 6, "zero-length steps are skipped")
        XCTAssertEqual(segs[0].label, "Max hang")
        XCTAssertEqual(segs[0].name, "Max hang")
        XCTAssertEqual(segs[0].phase.title, "Work")
        XCTAssertEqual(segs[1].name, "", "unnamed steps have no name")
        XCTAssertEqual(WorkoutSpec(kind: .countdown, work: 60).compile()[0].name, "", "built-in labels aren't names")
        XCTAssertEqual(segs[1].label, "Rest")
        XCTAssertEqual(segs[5].detail, "Round 3 of 3")
    }

    func testConvertKeepsWorkRest() {
        let r = WorkoutSpec(kind: .interval, warmup: 60, work: 7, rest: 3)
        let i = r.converted(to: .doubleInterval)
        XCTAssertEqual(i.work, 7)
        XCTAssertEqual(i.rest, 3)
        XCTAssertEqual(i.warmup, 60)
        let c = r.converted(to: .custom)
        XCTAssertEqual(c.steps.count, r.compile().count)
    }

    func testDoubleInterval() {
        // Defaults: 10s warm-up, 3 sets of 3 reps; each rep is 10s side 1, 5s switch, 10s side 2.
        let spec = WorkoutSpec.defaults(for: .doubleInterval)
        XCTAssertEqual(spec.switchTime, 5)
        let segs = spec.compile()
        XCTAssertEqual(Array(segs.prefix(6).map(\.phase)), [.warmup, .work, .switchSides, .work, .setBreak, .work])
        XCTAssertEqual(segs[0].duration, 10)
        XCTAssertEqual(segs[2].label, "Switch")
        XCTAssertEqual(segs[2].duration, 5)
        XCTAssertEqual(segs[3].detail, "Set 1 of 3 · Rep 1 of 3 · Side 2")
        XCTAssertEqual(segs[1].duration, 10)
        XCTAssertEqual(segs[4].duration, 15)
        // Per set: 3 reps × 3 segments + 2 set breaks = 11; plus a 2-minute rest between each of the 3 sets, plus warm-up.
        XCTAssertEqual(segs.count, 1 + 3 * 11 + 2)
        XCTAssertEqual(segs.filter { $0.phase == .rest }.map(\.duration), [120, 120])
        XCTAssertEqual(segs.last?.phase, .work, "no rest at the very end")
        XCTAssertEqual(WorkoutField.switchTime.title(for: .doubleInterval), "Switch")
        XCTAssertEqual(WorkoutField.switchTime.phase, .switchSides)
        XCTAssertEqual(WorkoutField.setBreak.title(for: .doubleInterval), "Set break")
        // A single set leaves out "Set 1 of 1".
        var one = spec
        one.sets = 1
        XCTAssertEqual(one.compile()[1].detail, "Rep 1 of 3 · Side 1")
    }

    func testOldDoubleIntervalSpecsAreMigrated() throws {
        // v2: switch stored in setBreak, rest between rounds in rest, round count in rounds.
        let old = #"{"kind":"doubleInterval","warmup":10,"work":30,"rest":45,"reps":6,"sets":3,"setBreak":5,"rounds":4,"cooldown":0,"steps":[],"repeatCount":1,"version":2}"#
        let spec = try JSONDecoder().decode(WorkoutSpec.self, from: Data(old.utf8))
        XCTAssertEqual(spec.switchTime, 5)
        XCTAssertEqual(spec.setBreak, 45)
        XCTAssertEqual(spec.reps, 4)
        XCTAssertEqual(spec.sets, 1)
        // Same timeline as before: warm-up, then 4 × (side 1, switch, side 2) with 45s between them.
        let segs = spec.compile()
        XCTAssertEqual(segs.count, 1 + 4 * 3 + 3)
        XCTAssertEqual(spec.totalSeconds, 10 + 4 * (30 + 5 + 30) + 3 * 45)
        let again = try JSONDecoder().decode(WorkoutSpec.self, from: JSONEncoder().encode(spec))
        XCTAssertEqual(again, spec)
    }

    func testRepeatersAndDoubleIntervalShareSetStructure() {
        var r = WorkoutSpec.defaults(for: .repeaters)
        r.reps = 5; r.sets = 4; r.setBreak = 12
        let d = r.converted(to: .doubleInterval)
        XCTAssertEqual([d.reps, d.sets, d.setBreak], [5, 4, 12])
    }

    func testOldRepeatersSpecsAreMigrated() throws {
        // A v1 repeaters spec (no version key): rest was the short one, setBreak the long one.
        let old = #"{"kind":"repeaters","warmup":300,"work":7,"rest":3,"reps":6,"sets":3,"setBreak":180,"rounds":8,"cooldown":0,"steps":[],"repeatCount":1}"#
        let spec = try JSONDecoder().decode(WorkoutSpec.self, from: Data(old.utf8))
        XCTAssertEqual(spec.rest, 180)
        XCTAssertEqual(spec.setBreak, 3)
        // Round-trips as v2 without swapping again.
        let again = try JSONDecoder().decode(WorkoutSpec.self, from: JSONEncoder().encode(spec))
        XCTAssertEqual(again, spec)
        // Other kinds are untouched.
        let interval = #"{"kind":"interval","warmup":0,"work":40,"rest":20,"reps":6,"sets":3,"setBreak":180,"rounds":8,"cooldown":0,"steps":[],"repeatCount":1}"#
        XCTAssertEqual(try JSONDecoder().decode(WorkoutSpec.self, from: Data(interval.utf8)).rest, 20)
    }

    func testFormatClock() {
        XCTAssertEqual(formatClock(7), "0:07")
        XCTAssertEqual(formatClock(3723), "1:02:03")
    }
}

final class ClockTests: XCTestCase {
    let clock = TimerClock(durations: [5, 7, 3])

    func testPositions() {
        XCTAssertEqual(clock.position(at: 0).index, 0)
        XCTAssertEqual(clock.position(at: 4.9).index, 0)
        XCTAssertEqual(clock.position(at: 5).index, 1)
        XCTAssertEqual(clock.position(at: 7).remaining, 5, accuracy: 0.0001)
        XCTAssertEqual(clock.position(at: 7).totalRemaining, 8, accuracy: 0.0001)
        XCTAssertTrue(clock.position(at: 15).finished)
        XCTAssertEqual(clock.startOffset(of: 2), 12)
    }

    func testTrackerPauseResumeAndJump() {
        var t = ElapsedTracker()
        let t0 = Date(timeIntervalSince1970: 1000)
        t.resume(at: t0)
        XCTAssertEqual(t.elapsed(at: t0.addingTimeInterval(3)), 3, accuracy: 0.0001)
        t.pause(at: t0.addingTimeInterval(3))
        XCTAssertEqual(t.elapsed(at: t0.addingTimeInterval(100)), 3, accuracy: 0.0001)
        t.set(12, at: t0.addingTimeInterval(100))
        t.resume(at: t0.addingTimeInterval(100))
        XCTAssertEqual(t.elapsed(at: t0.addingTimeInterval(101)), 13, accuracy: 0.0001)
    }
}

final class CueTests: XCTestCase {
    let on = CueOptions(fifteenSecondCue: true, halfwayCue: true)

    func testShortRestHasNoCueAtItsStart() {
        let cues = planCues(for: Segment(phase: .rest, duration: 3), next: .work, options: on)
        XCTAssertEqual(cues.map(\.kind), [.count(2), .count(1), .transition(next: .work)])
    }

    func testShortWorkHasNoHalfway() {
        let cues = planCues(for: Segment(phase: .work, duration: 7), next: .rest, options: on)
        XCTAssertFalse(cues.contains { $0.kind == .halfway })
        XCTAssertFalse(cues.contains { $0.kind == .fifteenSeconds })
    }

    func testLongWorkHasHalfwayAndWarning() {
        let cues = planCues(for: Segment(phase: .work, duration: 40), next: .rest, options: on)
        XCTAssertTrue(cues.contains(Cue(atRemaining: 20, kind: .halfway)))
        XCTAssertTrue(cues.contains(Cue(atRemaining: 15, kind: .fifteenSeconds)))
    }

    func testThirtySecondWorkPrefersHalfway() {
        let cues = planCues(for: Segment(phase: .work, duration: 30), next: nil, options: on)
        XCTAssertFalse(cues.contains { $0.kind == .fifteenSeconds })
        XCTAssertTrue(cues.contains { $0.kind == .halfway })
    }

    func testHalfwayOnlyForWork() {
        let cues = planCues(for: Segment(phase: .rest, duration: 60), next: .work, options: on)
        XCTAssertFalse(cues.contains { $0.kind == .halfway })
    }

    func testCrossing() {
        let cues = planCues(for: Segment(phase: .work, duration: 7), next: .rest, options: on)
        XCTAssertEqual(crossedCues(cues, from: 3.05, to: 2.98).map(\.kind), [.count(3)])
        XCTAssertEqual(crossedCues(cues, from: 0.02, to: 0).map(\.kind), [.transition(next: .rest)])
        XCTAssertTrue(crossedCues(cues, from: 2.5, to: 2.4).isEmpty)
    }

    func testMilestones() {
        let asks = (1...50).compactMap { n in Milestone.after(completedWorkouts: n).map { (n, $0) } }
        XCTAssertEqual(asks.map(\.0), [3, 15, 20, 30, 35, 45, 50])
        XCTAssertEqual(asks.map(\.1), [.review, .donation, .review, .donation, .review, .donation, .review])
        XCTAssertNil(Milestone.after(completedWorkouts: 0))
        XCTAssertNil(Milestone.after(completedWorkouts: 5))
    }

    func testAmrap() {
        let spec = WorkoutSpec.defaults(for: .amrap)
        let segs = spec.compile()
        XCTAssertEqual(segs.map(\.phase), [.warmup, .work])
        XCTAssertEqual(segs[1].duration, 720)
        XCTAssertEqual(segs[1].label, "AMRAP")
        XCTAssertTrue(segs[1].countsRounds)
        XCTAssertFalse(segs[1].countsUp)
        XCTAssertFalse(segs[0].countsRounds, "warm-up doesn't count rounds")
        XCTAssertEqual(TimerKind.amrap.fields, [.warmup, .work, .cooldown])
        XCTAssertEqual(WorkoutField.work.title(for: .amrap), "Time")
    }

    func testForTime() {
        var spec = WorkoutSpec.defaults(for: .forTime)
        XCTAssertEqual(spec.timeCap, 900)
        var main = spec.compile()[1]
        XCTAssertEqual(main.duration, 900)
        XCTAssertTrue(main.countsUp && main.countsRounds && !main.openEnded)
        XCTAssertEqual(main.detail, "15:00 cap")
        XCTAssertFalse(spec.isOpenEnded)
        // No halfway cue when counting up, but the 15s and 3-2-1 before the cap stay.
        let capped = planCues(for: main, next: nil, options: CueOptions(fifteenSecondCue: true, halfwayCue: true))
        XCTAssertFalse(capped.contains { $0.kind == .halfway })
        XCTAssertTrue(capped.contains { $0.kind == .fifteenSeconds })
        // A cap of 0 means no cap: an open-ended block with no countdown cues.
        spec.set(.timeCap, 0)
        XCTAssertEqual(spec.timeCap, 0)
        main = spec.compile()[1]
        XCTAssertTrue(main.openEnded)
        XCTAssertEqual(main.duration, WorkoutSpec.openEndedLimit)
        XCTAssertTrue(spec.isOpenEnded)
        let open = planCues(for: main, next: nil, options: CueOptions(fifteenSecondCue: true, halfwayCue: true))
        XCTAssertEqual(open.map(\.kind), [.transition(next: nil)])
    }

    func testRoundSplitsAndConversions() {
        XCTAssertEqual(roundSplits([95, 190.4, 300]), [95, 95, 110])
        XCTAssertEqual(roundSplits([]), [])
        // Switching to AMRAP or For Time doesn't drag interval work/rest along.
        var i = WorkoutSpec.defaults(for: .interval)
        i.work = 45
        XCTAssertEqual(i.converted(to: .amrap).work, 720)
        XCTAssertEqual(WorkoutSpec.defaults(for: .tabata).converted(to: .interval).work, 20)
        // Older saved specs without a time cap decode with the default.
        let old = #"{"kind":"interval","warmup":0,"work":40,"rest":20,"reps":6,"sets":3,"setBreak":3,"rounds":8,"cooldown":0,"steps":[],"repeatCount":1,"version":3}"#
        XCTAssertEqual(try JSONDecoder().decode(WorkoutSpec.self, from: Data(old.utf8)).timeCap, 900)
    }
}
