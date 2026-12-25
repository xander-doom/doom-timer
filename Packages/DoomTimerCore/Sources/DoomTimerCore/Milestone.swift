/// What to ask after the user completes their nth workout, if anything.
public enum Milestone: Equatable {
    /// Ask for an App Store rating: after workout 3, then 20, 35, 50… (15x + 5).
    case review
    /// Ask for a tip: after every 15th workout (15, 30, 45…).
    case donation

    public static func after(completedWorkouts n: Int) -> Milestone? {
        if n == 3 || (n >= 20 && (n - 5) % 15 == 0) { return .review }
        if n > 0 && n % 15 == 0 { return .donation }
        return nil
    }
}

/// Turns the times rounds were tapped (seconds into the AMRAP / For Time block) into per-round split times.
public func roundSplits(_ taps: [Double]) -> [Int] {
    var last = 0.0
    return taps.map { t in
        defer { last = t }
        return Int((t - last).rounded())
    }
}
