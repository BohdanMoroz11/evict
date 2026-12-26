import AlarmKit
import CoreLocation
import EvictCore
import Foundation
import Observation
import UserNotifications

/// Connects the core logic to iOS: keeps the system's alarms in step with the ledger
/// and watches the sensors while a morning runs.
@MainActor @Observable
final class Engine {
    static let shared = Engine()

    private(set) var state: SavedState
    private(set) var armedAlarms = 0
    private(set) var problem: String?
    private(set) var alarmsAllowed = false
    private(set) var notificationsAllowed = false
    private(set) var motionAllowed = false
    private(set) var locationStatus = CLAuthorizationStatus.notDetermined

    private(set) var descended = false
    private(set) var distance: Double?
    private(set) var accuracy: Double?
    private(set) var watching = false

    /// Short until detection has been calibrated on a real morning: a false alarm on
    /// the street must not last.
    static let bailWait: TimeInterval = 2 * 60

    @ObservationIgnored private let feed = SensorFeed()
    @ObservationIgnored private let director = Director(content: .app)
    @ObservationIgnored private let escalation = Escalation(layers: [AlarmLayer(), NotificationLayer()])
    @ObservationIgnored private var detector = ExitDetector()
    @ObservationIgnored private var log: URL?
    @ObservationIgnored private var arming: Task<Void, Never>?
    @ObservationIgnored private var lastTopUp = Date.distantPast

    private var calendar: Calendar { .current }
    var ledger: Ledger { state.ledger }

    private init() {
        state = Store.load()
        feed.onReading = { [weak self] in self?.received($0) }
        feed.onLeftHome = { [weak self] in
            SampleFile.event("iOS reports leaving home")
            self?.wake(reason: "left home")
        }
    }

    /// Call on every chance to run. Brings alarms, sensors and permissions up to date.
    func wake(reason: String) {
        SampleFile.event("wake: \(reason)")
        state.ledger.refresh(now: .now, calendar: calendar, director: director)
        sync()
        Task { await checkPermissions() }
    }

    // MARK: Planning

    var tomorrow: LocalDay {
        LocalDay(containing: .now, calendar: calendar).adding(days: 1, calendar: calendar)
    }

    func plan(_ plan: DayPlan, for day: LocalDay) -> String? {
        do throws(PlanError) {
            try state.ledger.plan(plan, for: day, now: .now, calendar: calendar, director: director)
            SampleFile.event("planned \(day)")
            sync()
            return nil
        } catch {
            switch error {
            case .locked: return "Too late. That day has started."
            case .deadlineNotAfterWake: return "The deadline must be after the alarm."
            }
        }
    }

    func rehearse() {
        guard state.ledger.rehearse(now: .now, calendar: calendar) else { return }
        SampleFile.event("rehearsal started")
        sync()
    }

    // MARK: Ending

    /// Only for the morning that is locked in. The next one may have been armed while the
    /// emergency exit was still on screen.
    func bail(reason: String) {
        guard canBail else { return }
        finish(.bailed(at: .now, reason: reason))
    }

    var canBail: Bool {
        guard ledger.rehearsal == nil, let day = ledger.current?.session.day else { return false }
        return PlanBook.isLocked(day, now: .now, calendar: calendar)
    }

    func endRehearsal() { if ledger.rehearsal != nil { finish(.bailed(at: .now, reason: "rehearsal")) } }

    /// The user says they are outside. Marks the log, so a wrong verdict can be traced.
    func claimOutside() {
        if let log { SampleFile.append(SensorSample(time: .now, reading: .marker(Calibration.outMarker)), to: log) }
        updateSensors()
    }

    private func finish(_ outcome: Outcome) {
        let wasRehearsal = ledger.rehearsal != nil
        do { try state.ledger.end(outcome, calendar: calendar, director: director) } catch { return }
        SampleFile.event("ended: \(outcome)")
        // Everything stops first, including an alarm that is ringing.
        enqueue { await $0.disarm() }
        sync()
        if case .exited = outcome {
            let body = wasRehearsal ? "Rehearsal over. That is how it will feel." : "You're out. Everything is off. Good."
            Task {
                await arming?.value
                await NotificationLayer.post(id: "result", title: "Outside", body: body)
            }
        }
    }

    // MARK: Keeping iOS in step

    private func sync() {
        Store.save(state)
        lastTopUp = .now
        let timeline = ledger.timeline(from: .now, director: director)
        enqueue { await $0.arm(timeline) }
        updateSensors()
        if let home = state.home, ledger.current != nil {
            feed.watch(home: CLLocationCoordinate2D(latitude: home.latitude, longitude: home.longitude))
        }
        if let expires = Install.expires, expires.timeIntervalSinceNow > 24 * 3600 {
            Task {
                await NotificationLayer.post(
                    id: "expiry", title: "Evict stops working tomorrow",
                    body: "Plug the phone into the Mac and run the install script.",
                    at: expires.addingTimeInterval(-24 * 3600))
            }
        }
    }

    /// Runs changes one after another, so an old arming can never undo a newer disarming.
    private func enqueue(_ work: @escaping @Sendable (Escalation) async -> [LayerKind: any Error]) {
        let previous = arming
        arming = Task {
            await previous?.value
            let failures = await work(escalation)
            armedAlarms = (try? AlarmManager.shared.alarms.count) ?? 0
            problem = failures.isEmpty ? nil : failures
                .map { "\($0.key.rawValue): \($0.value)" }.sorted().joined(separator: "\n")
            SampleFile.event("alarms registered: \(armedAlarms)" + (problem.map { ", problem: \($0)" } ?? ""))
        }
    }

    // MARK: Sensors

    private func updateSensors() {
        // From an hour before the alarm, so leaving early counts too, but never before
        // midnight: going out in the evening must not end tomorrow.
        let shouldWatch = ledger.rehearsal != nil
            || (canBail && ledger.current!.session.wakeAt.timeIntervalSinceNow < 3600)
        if shouldWatch, !watching {
            feed.stop()
            detector = ExitDetector()
            (descended, distance, accuracy) = (false, nil, nil)
            log = SampleFile.new(prefix: ledger.rehearsal == nil ? "morning" : "rehearsal")
            feed.start(origin: state.home.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) })
            watching = true
        } else if !shouldWatch, watching {
            watching = false
            log = nil
            // The running sensors keep the app alive, so let the next morning be armed first.
            Task {
                await arming?.value
                if !watching { feed.stop() }
            }
        }
    }

    private func received(_ reading: SensorSample.Reading) {
        // Late readings after an exit must not end the next morning.
        guard watching else { return }
        let sample = SensorSample(time: .now, reading: reading)
        if let log { SampleFile.append(sample, to: log) }
        // Without a known home, distances are measured from wherever the app was opened.
        if case .position(let east, let north, let accuracy) = reading {
            distance = (east * east + north * north).squareRoot()
            self.accuracy = accuracy
        }
        let proof = detector.ingest(sample)
        descended = detector.hasDescended
        if let proof {
            if let log { SampleFile.append(SensorSample(time: .now, reading: .note("detected: \(proof.rawValue)")), to: log) }
            finish(.exited(at: .now))
        } else if Date.now.timeIntervalSince(lastTopUp) > 10 * 60 {
            wake(reason: "top-up")
        }
    }

    // MARK: Setup

    func checkPermissions() async {
        alarmsAllowed = AlarmManager.shared.authorizationState == .authorized
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsAllowed = settings.authorizationStatus == .authorized
        locationStatus = feed.authorization
        motionAllowed = SensorFeed.motionAllowed
    }

    var isSetUp: Bool {
        alarmsAllowed && notificationsAllowed && motionAllowed
            && locationStatus == .authorizedAlways && state.home != nil
    }

    func allowMotion() async {
        await SensorFeed.requestMotionAccess()
        await checkPermissions()
    }

    func allowAlarms() async {
        _ = try? await AlarmManager.shared.requestAuthorization()
        await checkPermissions()
        sync()
    }

    func allowNotifications() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        await checkPermissions()
        sync()
    }

    /// iOS grants "while using" first and offers "always" on the second request.
    func allowLocation() async {
        if feed.authorization == .notDetermined { feed.requestAccess() } else { feed.requestAlwaysAccess() }
        for _ in 0..<20 {
            try? await Task.sleep(for: .milliseconds(500))
            if feed.authorization != locationStatus { break }
        }
        await checkPermissions()
    }

    func setHome() async -> String {
        guard let fix = await feed.bestFix() else { return "No position. Is location allowed?" }
        guard fix.horizontalAccuracy <= 40 else {
            return "Too vague (± \(Int(fix.horizontalAccuracy)) m). Try next to a window."
        }
        state.home = .init(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                           accuracy: fix.horizontalAccuracy)
        sync()
        return "Saved, ± \(Int(fix.horizontalAccuracy)) m."
    }
}

extension ContentLibrary {
    static let app: ContentLibrary = {
        var library = ContentLibrary.placeholder
        library.terrorSounds = ["siren.wav", "backup.wav", "doorbell.wav", "tooth.wav"]
        return library
    }()
}
