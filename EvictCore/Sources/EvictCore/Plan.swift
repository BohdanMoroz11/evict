import Foundation

public enum PlanError: Error, Equatable {
    /// The decision time for that day has passed, so its plan can no longer change.
    case locked
    /// The new decision time is already over today.
    case decisionTimePassed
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

/// Plans per day, with the rule that a day's plan locks the evening before.
public struct PlanBook: Codable, Equatable, Sendable {
    public private(set) var entries: [LocalDay: DayPlan] = [:]

    /// Optional so that state saved by older versions still loads.
    private var lockLead: Int?

    /// How long before the day begins its plan locks. Zero is midnight.
    public var lockMinutesBeforeMidnight: Int { lockLead ?? 0 }
    public static let lockChoices = Array(stride(from: 0, through: 8 * 60, by: 30))

    public init() {}

    /// True from midnight. Before that, going out says nothing about the morning.
    public static func hasStarted(_ day: LocalDay, now: Date, calendar: Calendar) -> Bool {
        now >= day.start(in: calendar)
    }

    /// The moment a day's plan can no longer change.
    public func lockTime(for day: LocalDay, calendar: Calendar) -> Date {
        day.start(in: calendar).addingTimeInterval(-Double(lockMinutesBeforeMidnight) * 60)
    }

    public func isLocked(_ day: LocalDay, now: Date, calendar: Calendar) -> Bool {
        now >= lockTime(for: day, calendar: calendar)
    }

    /// Moves the decision time. Blocked from the moment it is reached until midnight,
    /// or moving it would unlock tomorrow again.
    public mutating func setLock(minutesBeforeMidnight minutes: Int, now: Date, calendar: Calendar) throws(PlanError) {
        let tomorrow = LocalDay(containing: now, calendar: calendar).adding(days: 1, calendar: calendar)
        guard !isLocked(tomorrow, now: now, calendar: calendar) else { throw .locked }
        var changed = self
        changed.lockLead = min(max(minutes, 0), Self.lockChoices.last!)
        guard !changed.isLocked(tomorrow, now: now, calendar: calendar) else { throw .decisionTimePassed }
        self = changed
    }

    public mutating func set(
        _ plan: DayPlan, for day: LocalDay, now: Date, calendar: Calendar
    ) throws(PlanError) {
        guard !isLocked(day, now: now, calendar: calendar) else { throw .locked }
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
