import CoreLocation
import CoreMotion
import EvictCore
import Network
import Observation

/// Records every sensor that could prove an exit, in the foreground and background.
@MainActor @Observable
final class WalkRecorder: NSObject {
    private(set) var isRecording = false
    private(set) var altitude: Double?
    private(set) var distance: Double?
    private(set) var accuracy: Double?
    private(set) var steps = 0
    private(set) var wifi: Bool?
    private(set) var verdict: String?

    @ObservationIgnored private let location = CLLocationManager()
    @ObservationIgnored private let altimeter = CMAltimeter()
    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private var background: CLBackgroundActivitySession?
    @ObservationIgnored private var heartbeat: Task<Void, Never>?
    @ObservationIgnored private var detector = ExitDetector()
    @ObservationIgnored private var file: URL?
    /// First usable fix. Only offsets from it are logged, never coordinates.
    @ObservationIgnored private var origin: CLLocation?

    override init() {
        super.init()
        location.delegate = self
    }

    func requestAccess() { location.requestWhenInUseAuthorization() }

    func start() {
        guard !isRecording else { return }
        isRecording = true
        file = ProbeLog.newWalkFile()
        detector = ExitDetector()
        origin = nil
        (altitude, distance, accuracy, steps, wifi, verdict) = (nil, nil, nil, 0, nil, nil)
        record(.note("recording started"))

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
                Task { @MainActor in self?.record(.altitude(metres: metres)) }
            }
        } else {
            record(.note("no barometer"))
        }

        pedometer.startUpdates(from: .now) { @Sendable [weak self] data, _ in
            guard let total = data?.numberOfSteps.intValue else { return }
            Task { @MainActor in self?.record(.steps(total: total)) }
        }

        let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
        monitor.pathUpdateHandler = { @Sendable [weak self] path in
            let connected = path.status == .satisfied
            Task { @MainActor in self?.record(.wifi(connected: connected)) }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor

        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                self?.record(.note(ProbeNote.alive))
            }
        }
    }

    func stop() {
        guard isRecording else { return }
        record(.note("recording stopped"))
        isRecording = false
        heartbeat?.cancel()
        pathMonitor?.cancel()
        pathMonitor = nil
        pedometer.stopUpdates()
        altimeter.stopRelativeAltitudeUpdates()
        location.stopUpdatingLocation()
        background?.invalidate()
        background = nil
    }

    func mark(_ name: String) { record(.marker(name)) }

    private func record(_ reading: SensorSample.Reading) {
        guard isRecording, let file else { return }
        let sample = SensorSample(time: .now, reading: reading)
        ProbeLog.append(sample, to: file)
        switch reading {
        case .altitude(let metres): altitude = metres
        case .position(let east, let north, let accuracy):
            distance = (east * east + north * north).squareRoot()
            self.accuracy = accuracy
        case .steps(let total): steps = total
        case .wifi(let connected): wifi = connected
        case .marker, .note: break
        }
        if let proof = detector.ingest(sample), verdict == nil {
            verdict = "\(proof.rawValue) at \(sample.time.formatted(date: .omitted, time: .standard))"
            ProbeLog.append(SensorSample(time: .now, reading: .note("detected: \(proof.rawValue)")), to: file)
        }
    }

    private func received(_ fix: CLLocation) {
        guard fix.horizontalAccuracy >= 0 else { return }
        if origin == nil, fix.horizontalAccuracy <= 50 { origin = fix }
        guard let origin else { return }
        let metresPerDegree = 111_320.0
        let latitude = origin.coordinate.latitude
        record(.position(
            east: (fix.coordinate.longitude - origin.coordinate.longitude)
                * metresPerDegree * cos(latitude * .pi / 180),
            north: (fix.coordinate.latitude - latitude) * metresPerDegree,
            accuracy: fix.horizontalAccuracy))
    }
}

extension WalkRecorder: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in for fix in locations { received(fix) } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let text = "location error: \(error.localizedDescription)"
        Task { @MainActor in record(.note(text)) }
    }
}
