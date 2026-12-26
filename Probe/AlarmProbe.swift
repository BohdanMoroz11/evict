import ActivityKit
import AlarmKit
import AppIntents
import EvictCore
import SwiftUI

struct ProbeMetadata: AlarmMetadata {}

/// Runs when Stop is pressed. Shows whether iOS wakes a killed app for it.
struct AlarmStoppedIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Alarm stopped"
    static let isDiscoverable = false

    @Parameter(title: "Alarm") var name: String

    init() { name = "" }
    init(name: String) { self.name = name }

    func perform() async throws -> some IntentResult {
        SampleFile.event("stop pressed: \(name)")
        return .result()
    }
}

/// Runs when the second button is pressed, and opens the app.
struct AlarmOpenIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Open Evict Probe"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    @Parameter(title: "Alarm") var name: String

    init() { name = "" }
    init(name: String) { self.name = name }

    func perform() async throws -> some IntentResult {
        SampleFile.event("open pressed: \(name)")
        return .result()
    }
}

enum ProbeSound: String, CaseIterable, Identifiable {
    case system = "System"
    case withExtension = "Custom (name.wav)"
    case withoutExtension = "Custom (name)"

    var id: Self { self }

    var alertSound: AlertConfiguration.AlertSound {
        switch self {
        case .system: .default
        case .withExtension: .named("probe-siren.wav")
        case .withoutExtension: .named("probe-siren")
        }
    }
}

@MainActor
enum AlarmProbe {
    static func requestAccess() async -> String {
        do { return "\(try await AlarmManager.shared.requestAuthorization())" } catch { return "error: \(error)" }
    }

    static func schedule(_ name: String, at date: Date, sound: ProbeSound) async throws {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: name),
            secondaryButton: AlarmButton(text: "Open", textColor: .white, systemImageName: "figure.walk"),
            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert), metadata: ProbeMetadata(), tintColor: .red)
        _ = try await AlarmManager.shared.schedule(id: UUID(), configuration: .alarm(
            schedule: .fixed(date), attributes: attributes,
            stopIntent: AlarmStoppedIntent(name: name), secondaryIntent: AlarmOpenIntent(name: name),
            sound: sound.alertSound))
    }

    static func scheduleChain(count: Int, sound: ProbeSound) async -> String {
        for i in 1...count {
            do {
                try await schedule("Chain \(i) of \(count)", at: .now + Double(i) * 60, sound: sound)
            } catch {
                return report("chain stopped at \(i): \(error)")
            }
        }
        return report("chain of \(count) scheduled")
    }

    /// Schedules far-off alarms until iOS refuses, then removes them again.
    static func findLimit(ceiling: Int = 300) async -> String {
        let before = Set(pending().map(\.id))
        var result = "no limit up to \(ceiling)"
        for i in 1...ceiling {
            do {
                try await schedule("Limit \(i)", at: .now + 30 * 86400 + Double(i) * 60, sound: .system)
            } catch {
                result = "alarm \(before.count + i) refused: \(error)"
                break
            }
        }
        for alarm in pending() where !before.contains(alarm.id) {
            try? AlarmManager.shared.cancel(id: alarm.id)
        }
        return report("limit test: \(result)")
    }

    static func cancelAll() -> String {
        let alarms = pending()
        for alarm in alarms { try? AlarmManager.shared.cancel(id: alarm.id) }
        return report("cancelled \(alarms.count), left \(pending().count)")
    }

    static func pending() -> [Alarm] { (try? AlarmManager.shared.alarms) ?? [] }

    static func report(_ text: String) -> String {
        SampleFile.event(text)
        return text
    }
}
