import EvictCore
import Foundation

/// Log files in Documents, one JSON sample per line, readable by `evict-replay`.
/// `events` collects launches and alarm presses; every walk gets a file of its own.
enum ProbeLog {
    static let folder = URL.documentsDirectory
    static let events = folder.appending(path: "events.evictlog")

    static func newWalkFile() -> URL {
        let stamp = Date.now.formatted(
            .verbatim("\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
                      timeZone: .current, calendar: .current))
        return folder.appending(path: "walk-\(stamp).evictlog")
    }

    static func event(_ text: String) {
        append(SensorSample(time: .now, reading: .note(text)), to: events)
    }

    static func append(_ sample: SensorSample, to file: URL) {
        guard let line = try? SampleLog.encode(sample) else { return }
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            // Readable while the phone is locked, or background logging would fail.
            try? data.write(to: file, options: .noFileProtection)
        }
    }

    static func files() -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.pathExtension == "evictlog" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}
