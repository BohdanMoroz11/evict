import Foundation

public enum LayerKind: String, Codable, Hashable, Sendable, CaseIterable {
    case alarm
    case notification
}

public enum Stage: String, Codable, Hashable, Sendable {
    case wake
    /// A wake alarm that comes back until the code is scanned.
    case scan
    case guide
    case terror
}

/// One thing a layer will do at a set time.
public struct ScheduledAction: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let fireAt: Date
    public let layer: LayerKind
    public let stage: Stage
    public let text: String
    public let sound: String?
    /// The library item behind `text`, before filling in the minutes.
    public let line: String

    /// Identifies the action to the system. The same content at the same time always
    /// gives the same value, so re-arming can tell what is already registered.
    public var systemID: UUID {
        let bytes = Array("\(id)|\(stage.rawValue)|\(text)|\(sound ?? "")".utf8)
        // FNV-1a with two offsets; Swift's own Hasher changes with every launch.
        func hash(_ offset: UInt64) -> UInt64 {
            bytes.reduce(offset) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        }
        var raw = (hash(0xCBF2_9CE4_8422_2325), hash(0x8422_2325_CBF2_9CE4))
        return withUnsafeBytes(of: &raw) { UUID(uuid: $0.load(as: uuid_t.self)) }
    }
}

/// How the terror alarms are spaced. One is picked per day so mornings differ.
public enum Rhythm: String, Codable, Sendable, CaseIterable {
    /// Gaps shrink steadily.
    case closingIn
    /// Clusters of quick alarms with a deceptive pause between them.
    case bursts
    /// Unpredictable gaps.
    case erratic

    func gap(after index: Int, using rng: inout SplitMix64) -> TimeInterval {
        let minutes: Double = switch self {
        case .closingIn: max(2, 5 - Double(index) * 0.5)
        case .bursts: index % 3 == 2 ? 5 : 1
        case .erratic: Double.random(in: 1...4, using: &rng)
        }
        return (minutes * 60).rounded()
    }
}

public struct DirectorConfig: Codable, Equatable, Sendable {
    /// iOS keeps only the 64 soonest pending notifications of an app. The rest is room
    /// for a rehearsal and one-off messages.
    public var notificationLimit = 50
    /// The user's phone accepted 300 (probe, 2026-12-26). This covers the scan alarms and
    /// at least 4 hours of terror.
    public var alarmLimit = 180
    /// Wake alarms that wait for the scan: every minute at first, later every two.
    public var scanLimit = 60
    public var quickScans = 20
    /// Minutes before the deadline at which the guide phase speaks up.
    public var guideMilestones: [Double] = [60, 45, 30, 20, 10, 5, 2]
    /// How long the generated escalation runs past the deadline.
    public var terrorHours: Double = 6

    public init() {}
}

/// Turns a session into a timeline of layer actions. All novelty lives here.
public struct Director: Sendable {
    public var content: ContentLibrary
    public var config: DirectorConfig

    public init(content: ContentLibrary, config: DirectorConfig = .init()) {
        self.content = content
        self.config = config
    }

    public func rhythm(for day: LocalDay, avoiding previous: Rhythm? = nil) -> Rhythm {
        var rng = SplitMix64(day: day)
        return Rhythm.allCases.filter { $0 != previous }.randomElement(using: &rng)!
    }

    /// What to register with the system right now: the soonest actions after `now` that
    /// fit the system limits. Calling it again later in the same morning, with the same
    /// arguments, yields the same actions topped up from further along the escalation.
    public func timeline(
        for session: Session, from now: Date,
        previousRhythm: Rhythm? = nil, recentlyUsed: Set<String> = []
    ) -> [ScheduledAction] {
        switch session.phase(at: now) {
        case .ended, .lapsed: return []
        case .armed, .guiding, .terror: break
        }
        var room: [LayerKind: Int] = [
            .alarm: config.alarmLimit, .notification: config.notificationLimit,
        ]
        return fullTimeline(for: session, previousRhythm: previousRhythm, recentlyUsed: recentlyUsed)
            .filter { action in
                guard action.fireAt > now, room[action.layer, default: 0] > 0 else { return false }
                room[action.layer]! -= 1
                return true
            }
    }

    func fullTimeline(
        for session: Session, previousRhythm: Rhythm?, recentlyUsed: Set<String>
    ) -> [ScheduledAction] {
        var rng = SplitMix64(day: session.day)
        let rhythm = rhythm(for: session.day, avoiding: previousRhythm)
        var wakeSounds = Deck(content.wakeSounds, recent: recentlyUsed)
        var terrorSounds = Deck(content.terrorSounds, recent: recentlyUsed)
        var wakeLines = Deck(content.wakeLines, recent: recentlyUsed)
        var guideLines = Deck(content.guideLines, recent: recentlyUsed)
        var terrorLines = Deck(content.terrorLines, recent: recentlyUsed)
        var actions: [ScheduledAction] = []

        func add(_ layer: LayerKind, _ stage: Stage, at date: Date, line: String?, sound: String?) {
            let line = line ?? ""
            let minutes = Int((abs(date.timeIntervalSince(session.deadline)) / 60).rounded())
            actions.append(ScheduledAction(
                id: "\(layer.rawValue)-\(Int(date.timeIntervalSince1970))",
                fireAt: date, layer: layer, stage: stage,
                text: line.replacingOccurrences(of: "{minutes}", with: "\(minutes)"),
                sound: sound, line: line))
        }

        let (wakeLine, wakeSound) = (wakeLines.deal(using: &rng), wakeSounds.deal(using: &rng))
        if session.needsScan {
            // Its own generator, so that scanning does not change the rest of the morning.
            var scanRng = SplitMix64(day: session.day)
            var scanLines = Deck(content.scanLines, recent: recentlyUsed)
            var date = session.wakeAt
            for index in 0..<config.scanLimit where date < min(session.deadline, session.scannedAt ?? .distantFuture) {
                add(.alarm, .scan, at: date, line: scanLines.deal(using: &scanRng), sound: wakeSound)
                date += index < config.quickScans ? 60 : 120
            }
        } else {
            add(.alarm, .wake, at: session.wakeAt, line: wakeLine, sound: wakeSound)
        }

        for minutes in config.guideMilestones.sorted(by: >) {
            let date = session.deadline.addingTimeInterval(-minutes * 60)
            guard date > session.wakeAt else { continue }
            add(.notification, .guide, at: date, line: guideLines.deal(using: &rng), sound: nil)
        }

        let end = min(session.dayEnd, session.deadline.addingTimeInterval(config.terrorHours * 3600))
        var date = session.deadline
        var index = 0
        while date < end {
            add(.alarm, .terror, at: date,
                line: terrorLines.deal(using: &rng), sound: terrorSounds.deal(using: &rng))
            let gap = rhythm.gap(after: index, using: &rng)
            // A nag lands halfway through every gap, so stopping an alarm buys no silence.
            add(.notification, .terror, at: date.addingTimeInterval((gap / 2).rounded()),
                line: terrorLines.deal(using: &rng), sound: nil)
            date += gap
            index += 1
        }
        return actions
    }
}
