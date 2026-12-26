import EvictCore
import Foundation

/// What is saved on the phone. `home` never leaves it.
struct SavedState: Codable {
    struct Home: Codable {
        var latitude: Double
        var longitude: Double
        var accuracy: Double
    }

    var ledger = Ledger()
    var home: Home?
}

enum Store {
    private static let file = URL.applicationSupportDirectory.appending(path: "state.json")

    static func load() -> SavedState {
        guard let data = try? Data(contentsOf: file) else { return SavedState() }
        do { return try JSONDecoder().decode(SavedState.self, from: data) } catch {
            SampleFile.event("saved state unreadable, starting fresh: \(error)")
            let broken = file.deletingLastPathComponent().appending(path: "state-broken.json")
            try? FileManager.default.removeItem(at: broken)
            try? FileManager.default.moveItem(at: file, to: broken)
            return SavedState()
        }
    }

    static func save(_ state: SavedState) {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Has to be readable while the phone is locked.
            try JSONEncoder().encode(state).write(to: file, options: [.atomic, .noFileProtection])
        } catch { SampleFile.event("saving failed: \(error)") }
    }
}

/// When a free-account install stops opening. Read from the profile inside the app.
enum Install {
    static let expires: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }()
}
