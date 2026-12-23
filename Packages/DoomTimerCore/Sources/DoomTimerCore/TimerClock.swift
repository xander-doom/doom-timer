import Foundation

/// Maps total elapsed time onto a list of segment durations.
public struct TimerClock: Sendable {
    public let durations: [Int]
    public let offsets: [Int]
    public let total: Int

    public init(durations: [Int]) {
        self.durations = durations
        var acc = 0
        var offs: [Int] = []
        for d in durations { offs.append(acc); acc += d }
        self.offsets = offs
        self.total = acc
    }

    public struct Position: Equatable, Sendable {
        public var index: Int
        /// Seconds left in the current segment.
        public var remaining: Double
        /// Seconds left in the whole workout.
        public var totalRemaining: Double
        public var finished: Bool
    }

    public func position(at elapsed: Double) -> Position {
        guard !durations.isEmpty else { return Position(index: 0, remaining: 0, totalRemaining: 0, finished: true) }
        let e = max(0, elapsed)
        if e >= Double(total) {
            return Position(index: durations.count - 1, remaining: 0, totalRemaining: 0, finished: true)
        }
        // Last segment whose offset is <= e.
        var idx = 0
        for (i, o) in offsets.enumerated() where Double(o) <= e { idx = i }
        let end = Double(offsets[idx] + durations[idx])
        return Position(index: idx, remaining: end - e, totalRemaining: Double(total) - e, finished: false)
    }

    public func startOffset(of index: Int) -> Double {
        guard !offsets.isEmpty else { return 0 }
        return Double(offsets[min(max(0, index), offsets.count - 1)])
    }
}

/// Elapsed time from wall-clock timestamps, so it survives backgrounding and frame drops.
public struct ElapsedTracker: Sendable {
    public private(set) var accumulated: Double = 0
    public private(set) var resumedAt: Date?

    public init() {}

    public var isRunning: Bool { resumedAt != nil }

    public func elapsed(at now: Date) -> Double {
        accumulated + (resumedAt.map { now.timeIntervalSince($0) } ?? 0)
    }

    public mutating func resume(at now: Date) {
        if resumedAt == nil { resumedAt = now }
    }

    public mutating func pause(at now: Date) {
        accumulated = elapsed(at: now)
        resumedAt = nil
    }

    /// Jump to an elapsed value, keeping the running state.
    public mutating func set(_ value: Double, at now: Date) {
        accumulated = value
        if resumedAt != nil { resumedAt = now }
    }
}
