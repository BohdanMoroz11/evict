import Foundation

public enum Outcome: Codable, Hashable, Sendable {
    case exited(at: Date)
    case bailed(at: Date, reason: String)

    public var date: Date {
        switch self {
        case .exited(let at), .bailed(let at, _): at
        }
    }
}

public enum Phase: Equatable, Sendable {
    case armed
    case guiding
    case terror
    case ended(Outcome)
    /// The day finished without an exit or a bail-out.
    case lapsed

    public var isOver: Bool {
        switch self {
        case .ended, .lapsed: true
        case .armed, .guiding, .terror: false
        }
    }
}

public enum SessionError: Error, Equatable {
    case alreadyEnded
}

/// One morning. The phase is computed from the clock instead of stored, because the
/// app may be dead when a phase changes.
public struct Session: Codable, Equatable, Sendable {
    public let day: LocalDay
    public let wakeAt: Date
    public let deadline: Date
    public let dayEnd: Date
    public private(set) var outcome: Outcome?
    // Optional so that state saved by older versions still loads.
    private let scanRequired: Bool?
    /// When the wake-up code was scanned.
    public private(set) var scannedAt: Date?

    /// The wake alarm repeats until the code is scanned.
    public var needsScan: Bool { scanRequired ?? false }

    public init(day: LocalDay, times: MorningTimes, calendar: Calendar, needsScan: Bool = false) {
        scanRequired = needsScan
        self.day = day
        wakeAt = times.wake.date(on: day, calendar: calendar)
        deadline = times.deadline.date(on: day, calendar: calendar)
        dayEnd = day.adding(days: 1, calendar: calendar).start(in: calendar)
    }

    /// A whole morning squeezed into minutes: wakes after 1, deadline after 3, gives up
    /// after 15.
    public init(rehearsalAt now: Date, calendar: Calendar, needsScan: Bool = false) {
        scanRequired = needsScan
        day = LocalDay(containing: now, calendar: calendar)
        wakeAt = now.addingTimeInterval(60)
        deadline = now.addingTimeInterval(3 * 60)
        dayEnd = now.addingTimeInterval(15 * 60)
    }

    public func phase(at now: Date) -> Phase {
        if let outcome { return .ended(outcome) }
        if now >= dayEnd { return .lapsed }
        if now >= deadline { return .terror }
        return now >= wakeAt ? .guiding : .armed
    }

    /// True while the wake alarm keeps coming back.
    public func awaitsScan(at now: Date) -> Bool {
        needsScan && scannedAt == nil && phase(at: now) == .guiding
    }

    mutating func scanned(at now: Date) { scannedAt = now }

    public mutating func end(_ outcome: Outcome) throws(SessionError) {
        guard self.outcome == nil else { throw .alreadyEnded }
        self.outcome = outcome
    }
}
