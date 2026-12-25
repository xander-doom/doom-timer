import Foundation

public enum CueKind: Equatable, Sendable {
    /// 3, 2, 1 before a segment ends.
    case count(Int)
    /// Segment boundary: the next segment starts (nil = workout finished).
    case transition(next: Phase?)
    /// 15 seconds left in a long segment.
    case fifteenSeconds
    case halfway
}

public struct Cue: Equatable, Sendable {
    /// Fires when the segment's remaining time crosses this value.
    public var atRemaining: Double
    public var kind: CueKind
}

public struct CueOptions: Sendable {
    public var fifteenSecondCue: Bool
    public var halfwayCue: Bool
    public init(fifteenSecondCue: Bool, halfwayCue: Bool) {
        self.fifteenSecondCue = fifteenSecondCue
        self.halfwayCue = halfwayCue
    }
}

/// Plans the cues for one segment.
/// - The 3-2-1 count never fires at the very start of a segment (a 3s rest gets only "2, 1").
/// - Halfway is only for work segments long enough that it can't collide with the count.
/// - The 15-second cue is only for segments of 25s or more, and gives way to halfway if they coincide.
public func planCues(for segment: Segment, next: Phase?, options: CueOptions) -> [Cue] {
    let d = Double(segment.duration)
    var cues: [Cue] = []
    // Uncapped For Time: the duration is only a safety limit, so there's nothing to count down to.
    if segment.openEnded { return [Cue(atRemaining: 0, kind: .transition(next: next))] }
    var halfwayAt: Double?
    if options.halfwayCue && segment.phase == .work && !segment.countsUp && segment.duration >= 12 {
        halfwayAt = (d / 2).rounded(.down)
        cues.append(Cue(atRemaining: halfwayAt!, kind: .halfway))
    }
    if options.fifteenSecondCue && segment.duration >= 25 && halfwayAt != 15 {
        cues.append(Cue(atRemaining: 15, kind: .fifteenSeconds))
    }
    for n in [3, 2, 1] where Double(n) < d {
        cues.append(Cue(atRemaining: Double(n), kind: .count(n)))
    }
    cues.append(Cue(atRemaining: 0, kind: .transition(next: next)))
    return cues
}

/// Cues crossed when remaining time moves from `from` down to `to` (from > to).
public func crossedCues(_ cues: [Cue], from: Double, to: Double) -> [Cue] {
    cues.filter { $0.atRemaining < from && $0.atRemaining >= to }
}
