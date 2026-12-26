import CoreLocation
import CoreMotion
import EvictCore
import Network

/// Streams every sensor that could prove an exit, in the foreground and background.
@MainActor
final class SensorFeed: NSObject {
    private(set) var isRunning = false
    var onReading: ((SensorSample.Reading) -> Void)?
    /// Called when iOS reports that the phone left the area set with `watch(home:)`.
    var onLeftHome: (() -> Void)?

    /// Positions are reported relative to this. Without it, to the first usable fix.
    private var origin: CLLocation?
    private let location = CLLocationManager()
    private let altimeter = CMAltimeter()
    private let pedometer = CMPedometer()
    private var pathMonitor: NWPathMonitor?
    private var background: CLBackgroundActivitySession?
    private var heartbeat: Task<Void, Never>?

    override init() {
        super.init()
        location.delegate = self
    }

    var authorization: CLAuthorizationStatus { location.authorizationStatus }
    func requestAccess() { location.requestWhenInUseAuthorization() }
    func requestAlwaysAccess() { location.requestAlwaysAuthorization() }

    static var motionAllowed: Bool { CMPedometer.authorizationStatus() == .authorized }

    /// There is no request call for motion; the first query brings up the prompt.
    static func requestMotionAccess() async {
        let pedometer = CMPedometer()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            pedometer.queryPedometerData(from: .now.addingTimeInterval(-60), to: .now) { @Sendable _, _ in done.resume() }
        }
    }

    func start(origin: CLLocation? = nil) {
        guard !isRunning else { return }
        isRunning = true
        self.origin = origin

        background = CLBackgroundActivitySession()
        location.desiredAccuracy = kCLLocationAccuracyBest
        location.distanceFilter = kCLDistanceFilterNone
        location.activityType = .fitness
        // Without this iOS suspends the app while the user lies still, which is
        // exactly when it has to stay awake.
        location.pausesLocationUpdatesAutomatically = false
        location.allowsBackgroundLocationUpdates = true
        location.startUpdatingLocation()

        if CMAltimeter.isRelativeAltitudeAvailable() {
            altimeter.startRelativeAltitudeUpdates(to: .main) { @Sendable [weak self] data, _ in
                guard let metres = data?.relativeAltitude.doubleValue else { return }
                Task { @MainActor in self?.emit(.altitude(metres: metres)) }
            }
        } else {
            emit(.note("no barometer"))
        }

        pedometer.startUpdates(from: .now) { @Sendable [weak self] data, _ in
            guard let total = data?.numberOfSteps.intValue else { return }
            Task { @MainActor in self?.emit(.steps(total: total)) }
        }

        let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
        monitor.pathUpdateHandler = { @Sendable [weak self] path in
            let connected = path.status == .satisfied
            Task { @MainActor in self?.emit(.wifi(connected: connected)) }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor

        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                self?.emit(.note(ProbeNote.alive))
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        heartbeat?.cancel()
        pathMonitor?.cancel()
        pathMonitor = nil
        pedometer.stopUpdates()
        altimeter.stopRelativeAltitudeUpdates()
        location.stopUpdatingLocation()
        background?.invalidate()
        background = nil
    }

    /// Asks iOS to wake the app when the phone leaves home, even if it was killed.
    /// Coarse and slow; a fallback for mornings when the app is not running.
    func watch(home: CLLocationCoordinate2D) {
        let region = CLCircularRegion(center: home, radius: 100, identifier: "home")
        region.notifyOnEntry = false
        location.startMonitoring(for: region)
    }

    /// The most precise of the fixes from the next few seconds.
    func bestFix(seconds: Double = 12) async -> CLLocation? {
        let wasRunning = isRunning
        if !wasRunning {
            location.desiredAccuracy = kCLLocationAccuracyBest
            location.startUpdatingLocation()
        }
        collected = []
        try? await Task.sleep(for: .seconds(seconds))
        let best = collected?.min { $0.horizontalAccuracy < $1.horizontalAccuracy }
        collected = nil
        if !wasRunning, !isRunning { location.stopUpdatingLocation() }
        return best
    }

    private var collected: [CLLocation]?

    private func emit(_ reading: SensorSample.Reading) {
        if isRunning { onReading?(reading) }
    }

    private func received(_ fix: CLLocation) {
        // iOS starts with a cached fix that can be from another place.
        guard fix.horizontalAccuracy >= 0, abs(fix.timestamp.timeIntervalSinceNow) < 15 else { return }
        collected?.append(fix)
        if origin == nil, isRunning, fix.horizontalAccuracy <= 50 { origin = fix }
        guard let origin else { return }
        let metresPerDegree = 111_320.0
        let latitude = origin.coordinate.latitude
        emit(.position(
            east: (fix.coordinate.longitude - origin.coordinate.longitude)
                * metresPerDegree * cos(latitude * .pi / 180),
            north: (fix.coordinate.latitude - latitude) * metresPerDegree,
            accuracy: fix.horizontalAccuracy))
    }
}

extension SensorFeed: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in for fix in locations { received(fix) } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let text = "location error: \(error.localizedDescription)"
        Task { @MainActor in emit(.note(text)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        Task { @MainActor in onLeftHome?() }
    }
}
