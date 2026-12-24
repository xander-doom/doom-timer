import SwiftUI
import SwiftData

@main
struct DoomTimerApp: App {
    @State private var engine: TimerEngine
    @Environment(\.scenePhase) private var scenePhase
    let container: ModelContainer

    init() {
        TimerSettings.registerDefaults()
        #if DEBUG
        Milestones.applyDebugArguments()
        #endif
        do {
            container = try ModelContainer(for: SavedTimer.self, WorkoutLog.self)
        } catch {
            fatalError("Could not open timer storage: \(error)")
        }
        Presets.seedIfNeeded(container.mainContext)
        let engine = TimerEngine()
        engine.logContext = container.mainContext
        _engine = State(initialValue: engine)
        TimerControl.handler = { [weak engine] action in engine?.handle(action) }
        LiveActivityController.endStaleActivities()
    }

    var body: some Scene {
        WindowGroup {
            TimerListView()
                .fullScreenCover(isPresented: Binding(get: { engine.isActive }, set: { if !$0 { engine.stop() } })) {
                    TimerView()
                        .environment(engine)
                        #if DEBUG
                        .modifier(DebugFakeLandscape())
                        #endif
                }
                .environment(engine)
                #if DEBUG
                .modifier(DebugFakeLandscape())
                #endif
                .tint(PhasePalette.color("work"))
                .preferredColorScheme(.dark)
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            // .background only: .inactive also fires for Control Center and notification banners.
            if phase == .background { engine.appDidEnterBackground() }
            if phase == .active { engine.appDidBecomeActive() }
        }
    }
}
