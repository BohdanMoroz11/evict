import EvictCore
import SwiftUI
import UserNotifications

struct ProbeView: View {
    @State private var recorder = WalkRecorder()
    @State private var sound = ProbeSound.system
    @State private var status = "Ready"
    @State private var busy = false
    @State private var files = ProbeLog.files()

    var body: some View {
        NavigationStack {
            Form {
                Section("Result") { Text(status).textSelection(.enabled) }
                Section("1. Permissions") {
                    button("Allow everything") {
                        recorder.requestAccess()
                        let alarms = await AlarmProbe.requestAccess()
                        return AlarmProbe.report("alarms: \(alarms), \(await NotificationProbe.requestAccess())")
                    }
                }
                walk
                alarms
                Section("4. Notifications") {
                    button("5 notifications, 1 min apart") { await NotificationProbe.schedule(count: 5) }
                }
                Section("5. Logs") {
                    ForEach(files, id: \.self) { ShareLink($0.lastPathComponent, item: $0) }
                        .onDelete { offsets in
                            for i in offsets { try? FileManager.default.removeItem(at: files[i]) }
                            files = ProbeLog.files()
                        }
                    Button("Refresh") { files = ProbeLog.files() }
                }
            }
            .navigationTitle("Evict Probe")
        }
    }

    private var walk: some View {
        Section("2. Walk") {
            Button(recorder.isRecording ? "Stop recording" : "Start recording") {
                if recorder.isRecording { recorder.stop() } else { recorder.start() }
                files = ProbeLog.files()
            }
            if recorder.isRecording {
                LabeledContent("Height", value: metres(recorder.altitude))
                LabeledContent("Distance", value: "\(metres(recorder.distance)) ± \(metres(recorder.accuracy))")
                LabeledContent("Steps", value: "\(recorder.steps)")
                LabeledContent("Wi-Fi", value: recorder.wifi.map { $0 ? "on" : "off" } ?? "?")
                LabeledContent("Detected", value: recorder.verdict ?? "not yet")
                Button("Mark: leaving the flat") { recorder.mark("flat door") }
                Button("Mark: I'm on the street") { recorder.mark(Calibration.outMarker) }
                Button("Mark: at the bus stop") { recorder.mark("bus stop") }
            }
        }
    }

    private var alarms: some View {
        Section("3. Alarms") {
            Picker("Sound", selection: $sound) {
                ForEach(ProbeSound.allCases) { Text($0.rawValue).tag($0) }
            }
            button("One alarm in 1 min") { await single("Single", after: 60) }
            button("Chain of 8, 1 min apart") { await AlarmProbe.scheduleChain(count: 8, sound: sound) }
            button("One alarm in 8 days") { await single("After expiry", after: 8 * 86400) }
            button("Find the alarm limit") { await AlarmProbe.findLimit() }
            button("Cancel all alarms", role: .destructive) { AlarmProbe.cancelAll() }
        }
    }

    private func single(_ name: String, after seconds: TimeInterval) async -> String {
        do {
            try await AlarmProbe.schedule(name, at: .now + seconds, sound: sound)
            return AlarmProbe.report("\(name) scheduled, sound: \(sound.rawValue)")
        } catch {
            return AlarmProbe.report("\(name) failed: \(error)")
        }
    }

    private func button(
        _ title: String, role: ButtonRole? = nil, action: @escaping @MainActor () async -> String
    ) -> some View {
        Button(title, role: role) {
            busy = true
            Task {
                status = await action()
                busy = false
            }
        }
        .disabled(busy)
    }

    private func metres(_ value: Double?) -> String {
        value.map { "\($0.formatted(.number.precision(.fractionLength(1)))) m" } ?? "?"
    }
}

@MainActor
enum NotificationProbe {
    static func requestAccess() async -> String {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        return "notifications: \(granted ? "allowed" : "denied")"
    }

    static func schedule(count: Int) async -> String {
        for i in 1...count {
            let content = UNMutableNotificationContent()
            content.title = "Nag \(i) of \(count)"
            content.body = "Did you see this on the lock screen? Did it make a sound?"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(i) * 60, repeats: false)
            let request = UNNotificationRequest(identifier: "nag-\(i)", content: content, trigger: trigger)
            do { try await UNUserNotificationCenter.current().add(request) } catch {
                return AlarmProbe.report("notification \(i) failed: \(error)")
            }
        }
        return AlarmProbe.report("\(count) notifications scheduled")
    }
}
