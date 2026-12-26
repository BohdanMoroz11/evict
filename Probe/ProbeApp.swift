import SwiftUI

// Throwaway app that measures what iOS really allows. See docs/probe.md.
@main
struct ProbeApp: App {
    init() {
        // Also runs when iOS launches the app in the background for an alarm button.
        SampleFile.event("app launched")
    }

    var body: some Scene {
        WindowGroup { ProbeView() }
    }
}
