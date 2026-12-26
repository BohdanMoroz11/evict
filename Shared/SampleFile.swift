import EvictCore
import Foundation

/// Sensor and event logs in Documents, one JSON sample per line, readable by
/// `evict-replay`.
enum SampleFile {
    static let folder = URL.documentsDirectory
    static let events = folder.appending(path: "events.evictlog")

    static func new(prefix: String) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return folder.appending(path: "\(prefix)-\(formatter.string(from: .now)).evictlog")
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
            // Writable while the phone is locked, or background logging would fail.
            try? data.write(to: file, options: .noFileProtection)
        }
    }

    static func all() -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.pathExtension == "evictlog" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}
