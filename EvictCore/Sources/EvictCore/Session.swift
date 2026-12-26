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

    public init(day: LocalDay, times: MorningTimes, calendar: Calendar) {
        self.day = day
        wakeAt = times.wake.date(on: day, calendar: calendar)
        deadline = times.deadline.date(on: day, calendar: calendar)
        dayEnd = day.adding(days: 1, calendar: calendar).start(in: calendar)
    }

    public func phase(at now: Date) -> Phase {
        if let outcome { return .ended(outcome) }
        if now >= dayEnd { return .lapsed }
        if now >= deadline { return .terror }
        return now >= wakeAt ? .guiding : .armed
    }

    public mutating func end(_ outcome: Outcome) throws(SessionError) {
        guard self.outcome == nil else { throw .alreadyEnded }
        self.outcome = outcome
    }
}
