// Replays a probe log through the exit detector and prints what it would have decided.
// Usage: evict-replay <file.evictlog>
import EvictCore
import Foundation

guard CommandLine.arguments.count == 2,
      let text = try? String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
else {
    print("usage: evict-replay <file.evictlog>")
    exit(1)
}

let samples = SampleLog.decode(text).sorted { $0.time < $1.time }
guard let start = samples.first?.time, let end = samples.last?.time else {
    print("no samples in the file")
    exit(1)
}

func clock(_ date: Date) -> String {
    let s = Int(date.timeIntervalSince(start))
    return "+\(s / 60)m\(s % 60)s"
}

func detection(_ thresholds: ExitThresholds) -> String {
    var detector = ExitDetector(thresholds: thresholds)
    for sample in samples {
        if let proof = detector.ingest(sample) { return "\(clock(sample.time)) by \(proof.rawValue)" }
    }
    return "never (descended: \(detector.hasDescended))"
}

print("samples: \(samples.count), length \(clock(end))")

// A long silence in the heartbeat means iOS suspended the app; in one sensor only, that
// the sensor paused.
func reportSilence(_ name: String, _ matches: (SensorSample.Reading) -> Bool) {
    let times = [start] + samples.filter { matches($0.reading) }.map(\.time) + [end]
    let longest = zip(times, times.dropFirst()).max { $0.1.timeIntervalSince($0.0) < $1.1.timeIntervalSince($1.0) }!
    let seconds = Int(longest.1.timeIntervalSince(longest.0))
    print("\(name): \(times.count - 2) samples, longest silence \(seconds)s at \(clock(longest.0))")
}
reportSilence("heartbeat") { $0 == .note(ProbeNote.alive) }
reportSilence("barometer") { if case .altitude = $0 { true } else { false } }
reportSilence("position") { if case .position = $0 { true } else { false } }
reportSilence("steps") { if case .steps = $0 { true } else { false } }

for sample in samples {
    switch sample.reading {
    case .marker(let name): print("\(clock(sample.time)) marker: \(name)")
    case .note(let text) where text != ProbeNote.alive: print("\(clock(sample.time)) note: \(text)")
    case .wifi(let connected): print("\(clock(sample.time)) wifi: \(connected ? "on" : "off")")
    default: break
    }
}

print("detected with defaults: \(detection(ExitThresholds()))")
if let calibration = Calibration(walk: samples) {
    print("height drop: \(calibration.drop.rounded()) m, "
        + "threshold \(calibration.thresholds.descentMetres.rounded()) m")
    print("detected with calibration: \(detection(calibration.thresholds))")
} else {
    print("no calibration: needs an \"\(Calibration.outMarker)\" marker and barometer data")
}
