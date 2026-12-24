import Foundation

public enum PlanError: Error, Equatable {
    /// The day has already started, so its plan can no longer change.
    case locked
    case deadlineNotAfterWake
}

public struct MorningTimes: Codable, Hashable, Sendable {
    public let wake: ClockTime
    public let deadline: ClockTime

    public init(wake: ClockTime, deadline: ClockTime) throws(PlanError) {
        guard wake < deadline else { throw .deadlineNotAfterWake }
        self.wake = wake
        self.deadline = deadline
    }
}

public enum DayPlan: Codable, Hashable, Sendable {
    case morning(MorningTimes)
    case skip
}

/// Plans per day, with the rule that a day's plan locks at the midnight that starts it.
public struct PlanBook: Codable, Equatable, Sendable {
    public private(set) var entries: [LocalDay: DayPlan] = [:]

    public init() {}

    public static func isLocked(_ day: LocalDay, now: Date, calendar: Calendar) -> Bool {
        now >= day.start(in: calendar)
    }

    public mutating func set(
        _ plan: DayPlan, for day: LocalDay, now: Date, calendar: Calendar
    ) throws(PlanError) {
        guard !Self.isLocked(day, now: now, calendar: calendar) else { throw .locked }
        entries[day] = plan
    }

    /// The plan in force for a day. An untouched day repeats the most recent earlier
    /// morning, so forgetting to plan is not a way out. Skips never carry over.
    public func plan(for day: LocalDay) -> DayPlan? {
        if let explicit = entries[day] { return explicit }
        let earlier = entries.filter { entry in
            guard entry.key < day, case .morning = entry.value else { return false }
            return true
        }
        return earlier.max { $0.key < $1.key }?.value
    }
}
