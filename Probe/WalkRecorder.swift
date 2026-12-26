import EvictCore
import Foundation
import Observation

/// Records a walk to a log file and shows the live values.
@MainActor @Observable
final class WalkRecorder {
    private(set) var isRecording = false
    private(set) var altitude: Double?
    private(set) var distance: Double?
    private(set) var accuracy: Double?
    private(set) var steps = 0
    private(set) var wifi: Bool?
    private(set) var verdict: String?

    @ObservationIgnored private let feed = SensorFeed()
    @ObservationIgnored private var detector = ExitDetector()
    @ObservationIgnored private var file: URL?

    init() { feed.onReading = { [weak self] in self?.record($0) } }

    func requestAccess() { feed.requestAccess() }

    func start() {
        guard !isRecording else { return }
        isRecording = true
        file = SampleFile.new(prefix: "walk")
        detector = ExitDetector()
        (altitude, distance, accuracy, steps, wifi, verdict) = (nil, nil, nil, 0, nil, nil)
        record(.note("recording started"))
        feed.start()
    }

    func stop() {
        guard isRecording else { return }
        record(.note("recording stopped"))
        isRecording = false
        feed.stop()
    }

    func mark(_ name: String) { record(.marker(name)) }

    private func record(_ reading: SensorSample.Reading) {
        guard isRecording, let file else { return }
        let sample = SensorSample(time: .now, reading: reading)
        SampleFile.append(sample, to: file)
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
            SampleFile.append(SensorSample(time: .now, reading: .note("detected: \(proof.rawValue)")), to: file)
        }
    }
}
