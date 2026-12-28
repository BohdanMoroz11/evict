import Foundation

/// An evening message that names tomorrow's plan while it can still be changed.
public struct PlanReminder: Equatable, Sendable, Identifiable {
    public static let leads = [180, 30]

    public let day: LocalDay
    /// Nil when nothing has ever been planned.
    public let plan: DayPlan?
    public let fireAt: Date
    public let lockAt: Date
    public let minutesLeft: Int

    public var id: String { "\(day)-\(minutesLeft)" }
}

extension Ledger {
    /// Covers several evenings, in case the app does not get to run in between.
    public func reminders(from now: Date, calendar: Calendar, evenings: Int = 3) -> [PlanReminder] {
        let today = LocalDay(containing: now, calendar: calendar)
        return (1...evenings).flatMap { offset in
            let day = today.adding(days: offset, calendar: calendar)
            let lockAt = plans.lockTime(for: day, calendar: calendar)
            return PlanReminder.leads.map { minutes in
                PlanReminder(day: day, plan: plans.plan(for: day),
                             fireAt: lockAt.addingTimeInterval(-Double(minutes) * 60),
                             lockAt: lockAt, minutesLeft: minutes)
            }
        }
        .filter { $0.fireAt > now }
    }
}
