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

/// The distances come from two recorded mornings (2026-12-27 and 28): inside the building
/// GPS reported positions about 50 m away while claiming 20 m accuracy, for a few fixes at
/// a time. So a single fix proves nothing. What the street looks like is not recorded yet.
public struct ExitThresholds: Codable, Equatable, Sendable {
    /// Height drop that counts as having left the flat.
    public var descentMetres: Double = 6
    /// The drop must happen within this time, so slow weather drift does not count.
    public var descentWindow: TimeInterval = 10 * 60
    /// Falling further than this means the way down is not over yet.
    public var settledMetres: Double = 0.5
    /// GPS fixes less certain than this are ignored.
    public var maxAccuracy: Double = 25
    /// Certain distance from home that proves the street, once descended.
    public var streetMetres: Double = 40
    /// Without a descent, precise fixes this far out prove the street too. It covers
    /// mornings when the app was opened too late to see the way down.
    public var heldMetres: Double = 40
    public var heldAccuracy: Double = 15
    /// How long and for how many fixes in a row either of those has to hold.
    public var heldSeconds: TimeInterval = 20
    public var heldFixes: Int = 4
    /// Certain distance that proves an exit after a few fixes, however long they took.
    public var farMetres: Double = 150
    public var farFixes: Int = 3
    /// Steps after the descent that prove the street, if Wi-Fi is also gone.
    public var stepsAfterDescent: Int = 100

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
    private var street = Run()
    private var held = Run()
    private var far = Run()
    /// Set while the phone is down at street level.
    private var descent: (bottom: Double, stepsAtDescent: Int?)?
    /// Height at which the fixes in `street` began to count.
    private var settledAt = 0.0

    /// Fixes in a row that all met a condition.
    private struct Run {
        private var since: Date?
        private var count = 0

        mutating func add(_ met: Bool, at time: Date) {
            guard met else { self = Run(); return }
            since = since ?? time
            count += 1
        }

        func lasted(_ seconds: TimeInterval, fixes: Int, until time: Date) -> Bool {
            guard let since else { return false }
            return count >= fixes && time.timeIntervalSince(since) >= seconds
        }
    }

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
            let time = sample.time
            street.add(descent != nil && certain >= thresholds.streetMetres, at: time)
            held.add(accuracy <= thresholds.heldAccuracy && certain >= thresholds.heldMetres, at: time)
            far.add(certain >= thresholds.farMetres, at: time)
            let (seconds, fixes) = (thresholds.heldSeconds, thresholds.heldFixes)
            if street.lasted(seconds, fixes: fixes, until: time) { return .descentAndPosition }
            if far.lasted(0, fixes: thresholds.farFixes, until: time) { return .farAway }
            if held.lasted(seconds, fixes: fixes, until: time) { return .heldPosition }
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
                street = Run()
                heights = [(time, metres)]
            } else {
                descent?.bottom = min(current.bottom, metres)
                if metres < settledAt - thresholds.settledMetres {
                    // Still in the elevator or on the stairs.
                    street = Run()
                    settledAt = metres
                }
            }
        } else if let peak = heights.map(\.metres).max(), peak - metres >= thresholds.descentMetres {
            descent = (metres, steps)
            settledAt = metres
        }
    }
}
