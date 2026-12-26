import ActivityKit
import AlarmKit
import AppIntents
import EvictCore
import SwiftUI
import UserNotifications

struct EvictAlarm: AlarmMetadata {}

/// Runs in the background when an alarm is stopped, and uses the chance to start
/// watching the sensors.
struct AlarmStopped: LiveActivityIntent {
    static let title: LocalizedStringResource = "Alarm stopped"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await Engine.shared.wake(reason: "alarm stopped")
        return .result()
    }
}

/// The second button on every alarm. Opens the app.
struct AlarmOpened: LiveActivityIntent {
    static let title: LocalizedStringResource = "Open Evict"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .foreground

    func perform() async throws -> some IntentResult {
        await Engine.shared.wake(reason: "alarm opened the app")
        return .result()
    }
}

struct AlarmLayer: Layer {
    let kind = LayerKind.alarm

    /// Changes only what differs, because cancelling everything would also silence an
    /// alarm that is ringing.
    func arm(_ actions: [ScheduledAction]) async throws {
        let manager = AlarmManager.shared
        let wanted = Set(actions.map(\.systemID))
        let existing = try manager.alarms
        for alarm in existing where !wanted.contains(alarm.id) && alarm.state != .alerting {
            try? manager.cancel(id: alarm.id)
        }
        let registered = Set(existing.map(\.id))
        for action in actions where !registered.contains(action.systemID) {
            do {
                try await schedule(action)
            } catch AlarmManager.AlarmError.maximumLimitReached {
                // The soonest ones are in. The rest follow when the app next wakes.
                SampleFile.event("alarm limit reached")
                return
            }
        }
    }

    func disarm() async throws {
        for alarm in try AlarmManager.shared.alarms {
            if alarm.state == .alerting { try? AlarmManager.shared.stop(id: alarm.id) }
            try? AlarmManager.shared.cancel(id: alarm.id)
        }
    }

    private func schedule(_ action: ScheduledAction) async throws {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: action.text),
            secondaryButton: AlarmButton(
                text: action.stage == .wake ? "I'm up" : "I'm going",
                textColor: .white, systemImageName: "figure.walk"),
            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert), metadata: EvictAlarm(),
            tintColor: action.stage == .wake ? .orange : .red)
        let sound: AlertConfiguration.AlertSound =
            action.sound.map { $0 == "default" ? .default : .named($0) } ?? .default
        _ = try await AlarmManager.shared.schedule(id: action.systemID, configuration: .alarm(
            schedule: .fixed(action.fireAt), attributes: attributes,
            stopIntent: AlarmStopped(), secondaryIntent: AlarmOpened(), sound: sound))
    }
}

struct NotificationLayer: Layer {
    let kind = LayerKind.notification
    private static let prefix = "layer-"

    func arm(_ actions: [ScheduledAction]) async throws {
        let center = UNUserNotificationCenter.current()
        let wanted = Set(actions.map { Self.prefix + $0.systemID.uuidString })
        let pending = Set(await center.pendingNotificationRequests().map(\.identifier))
        center.removePendingNotificationRequests(
            withIdentifiers: pending.filter { $0.hasPrefix(Self.prefix) && !wanted.contains($0) })
        for action in actions {
            let id = Self.prefix + action.systemID.uuidString
            guard !pending.contains(id) else { continue }
            let content = UNMutableNotificationContent()
            content.title = action.stage == .terror ? "Get out" : "Keep moving"
            content.body = action.text
            content.sound = .default
            let left = max(1, action.fireAt.timeIntervalSinceNow)
            try await center.add(UNNotificationRequest(
                identifier: id, content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)))
        }
    }

    func disarm() async throws {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.hasPrefix(Self.prefix) })
        center.removeAllDeliveredNotifications()
    }

    /// A one-off message outside the escalation.
    static func post(id: String, title: String, body: String, at date: Date? = nil) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = date.map {
            UNTimeIntervalNotificationTrigger(timeInterval: max(1, $0.timeIntervalSinceNow), repeats: false)
        }
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
