import Foundation

/// Facts and suggested thresholds from one recorded walk out of the building.
public struct Calibration: Equatable, Sendable {
    /// Pressed the moment the user is on the street.
    public static let outMarker = "out"

    /// Largest height drop before the "out" marker.
    public let drop: Double
    public let thresholds: ExitThresholds

    /// Nil when the walk has no "out" marker or no barometer data before it.
    public init?(walk: [SensorSample]) {
        guard let out = walk.first(where: { $0.reading == .marker(Self.outMarker) })?.time else {
            return nil
        }
        var peak: Double?
        var drop = 0.0
        for sample in walk where sample.time <= out {
            guard case .altitude(let metres) = sample.reading else { continue }
            peak = max(peak ?? metres, metres)
            drop = max(drop, peak! - metres)
        }
        guard peak != nil else { return nil }
        self.drop = drop
        var thresholds = ExitThresholds()
        // Two thirds of the real drop tolerates sensor noise without letting a trip to
        // a neighbour a floor or two below count. Below 3 m noise would trigger it.
        thresholds.descentMetres = max(3, drop * 2 / 3)
        self.thresholds = thresholds
    }
}

/// Reads and writes logs with one JSON sample per line.
public enum SampleLog {
    public static func encode(_ sample: SensorSample) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(sample), as: UTF8.self)
    }

    /// Skips lines that do not parse: a killed app can leave a half-written last line.
    public static func decode(_ text: String) -> [SensorSample] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return text.split(whereSeparator: \.isNewline).compactMap {
            try? decoder.decode(SensorSample.self, from: Data($0.utf8))
        }
    }
}

/// Notes with a meaning shared by the probe app and the replay tool.
public enum ProbeNote {
    /// Written every 30 seconds to show the app was not suspended.
    public static let alive = "alive"
}
