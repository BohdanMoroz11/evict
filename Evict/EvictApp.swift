import SwiftUI
import UserNotifications

@main
struct EvictApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private let engine = Engine.shared

    init() {
        // Also runs when iOS launches the app in the background.
        SampleFile.event("app launched")
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        #if DEBUG
        // Lets an agent set a code and start a rehearsal in the simulator, where it
        // cannot tap.
        let environment = ProcessInfo.processInfo.environment
        if let code = environment["EVICT_CODE"] { _ = engine.setWakeCode(code) }
        if environment["EVICT_REHEARSE"] != nil { engine.rehearse() }
        #endif
    }

    var body: some Scene {
        WindowGroup { RootView(engine: engine).preferredColorScheme(.dark) }
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { engine.wake(reason: "opened") }
            }
    }
}

/// Shows notifications while the app is open too. They matter most then.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
}
