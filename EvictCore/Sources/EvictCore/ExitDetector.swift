import Foundation

/// One sensor reading. Also the line format of probe logs (JSON Lines), so recorded
/// walks can be replayed through the detector on any machine.
public struct SensorSample: Codable, Equatable, Sendable {
    public enum Reading: Codable, Equatable, Sendable {
        /// Metres relative to an arbitrary start (barometer).
        case altitude(metres: Double)
        /// Metres from home. Never absolute coordinates, so logs do not reveal where
        /// home is.
        case position(east: Double, north: Double, accuracy: Double)
        /// Steps since recording started.
        case steps(total: Int)
        case wifi(connected: Bool)
        /// Pressed by the user during a calibration walk.
        case marker(String)
        case note(String)
    }

    public let time: Date
    public let reading: Reading

    public init(time: Date, reading: Reading) {
        self.time = time
        self.reading = reading
    }
}

/// Defaults are guesses to be replaced by a calibration walk.
public struct ExitThresholds: Codable, Equatable, Sendable {
    /// Height drop that counts as having left the flat.
    public var descentMetres: Double = 6
    /// The drop must happen within this time, so slow weather drift does not count.
    public var descentWindow: TimeInterval = 10 * 60
    /// GPS fixes less certain than this are ignored.
    public var maxAccuracy: Double = 25
    /// Certain distance from home that proves the street, once descended.
    public var streetMetres: Double = 25
    /// Certain distance that proves an exit without any descent.
    public var farMetres: Double = 150
    /// Without a descent, a run of precise fixes this far out proves the street too. It
    /// covers mornings when the app was opened too late to see the way down.
    public var heldMetres: Double = 40
    public var heldAccuracy: Double = 15
    public var heldSeconds: TimeInterval = 20
    /// Steps after the descent that prove the street, if Wi-Fi is also gone.
    public var stepsAfterDescent: Int = 60

    public init() {}
}

public enum ExitProof: String, Codable, Equatable, Sendable {
    case descentAndPosition
    case descentAndSteps
    case farAway
    case heldPosition
}

/// Combines sensor readings into "outside: yes or no". Feed samples in time order.
public struct ExitDetector: Sendable {
    public let thresholds: ExitThresholds

    private var heights: [(time: Date, metres: Double)] = []
    private var steps: Int?
    private var wifi: Bool?
    /// When the current run of precise, distant fixes began.
    private var heldSince: Date?
    /// Set while the phone is down at street level.
    private var descent: (bottom: Double, stepsAtDescent: Int?)?

    public init(thresholds: ExitThresholds = .init()) { self.thresholds = thresholds }

    public var hasDescended: Bool { descent != nil }

    /// Returns the proof as soon as a sample completes one.
    public mutating func ingest(_ sample: SensorSample) -> ExitProof? {
        switch sample.reading {
        case .altitude(let metres):
            updateDescent(metres, at: sample.time)
        case .position(let east, let north, let accuracy):
            guard accuracy >= 0, accuracy <= thresholds.maxAccuracy else { return nil }
            let certain = (east * east + north * north).squareRoot() - accuracy
            if descent != nil, certain >= thresholds.streetMetres { return .descentAndPosition }
            if certain >= thresholds.farMetres { return .farAway }
            if accuracy <= thresholds.heldAccuracy, certain >= thresholds.heldMetres {
                let since = heldSince ?? sample.time
                heldSince = since
                if sample.time.timeIntervalSince(since) >= thresholds.heldSeconds { return .heldPosition }
            } else {
                heldSince = nil
            }
        case .steps(let total):
            steps = total
            // The pedometer can report for the first time after the descent.
            if descent != nil, descent?.stepsAtDescent == nil { descent?.stepsAtDescent = total }
        case .wifi(let connected):
            wifi = connected
        case .marker, .note:
            return nil
        }
        // Wi-Fi drops inside elevators and steps happen in the lobby, so neither is
        // enough alone.
        if let from = descent?.stepsAtDescent, let steps, wifi == false,
           steps - from >= thresholds.stepsAfterDescent {
            return .descentAndSteps
        }
        return nil
    }

    private mutating func updateDescent(_ metres: Double, at time: Date) {
        heights.append((time, metres))
        let cutoff = time.addingTimeInterval(-thresholds.descentWindow)
        heights.removeAll { $0.time < cutoff }

        if let current = descent {
            if metres > current.bottom + thresholds.descentMetres / 2 {
                // Went back up. Forget the old peak too, or it would count again.
                descent = nil
                heights = [(time, metres)]
            } else {
                descent?.bottom = min(current.bottom, metres)
            }
        } else if let peak = heights.map(\.metres).max(), peak - metres >= thresholds.descentMetres {
            descent = (metres, steps)
        }
    }
}
