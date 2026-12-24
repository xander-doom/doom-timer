import AppIntents

/// Buttons on the Live Activity (Lock Screen and Dynamic Island). Live Activity intents always run in the app's
/// process, so the widget only needs these types to draw the buttons; the app sets `TimerControl.handler`.
enum TimerControlAction {
    case togglePause
    case skipForward
}

@MainActor
enum TimerControl {
    static var handler: ((TimerControlAction) -> Void)?
}

struct TogglePauseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Pause or Resume Timer"
    static var isDiscoverable: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        TimerControl.handler?(.togglePause)
        return .result()
    }
}

struct SkipSegmentIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Skip to Next Segment"
    static var isDiscoverable: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        TimerControl.handler?(.skipForward)
        return .result()
    }
}
