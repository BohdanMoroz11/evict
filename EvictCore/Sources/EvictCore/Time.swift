import Foundation

/// A calendar day with no time zone attached.
public struct LocalDay: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(containing date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }

    /// Midnight at the start of this day.
    public func start(in calendar: Calendar) -> Date {
        calendar.startOfDay(for: ClockTime(hour: 12, minute: 0).date(on: self, calendar: calendar))
    }

    public func adding(days: Int, calendar: Calendar) -> LocalDay {
        let noon = ClockTime(hour: 12, minute: 0).date(on: self, calendar: calendar)
        return LocalDay(containing: calendar.date(byAdding: .day, value: days, to: noon)!, calendar: calendar)
    }

    public static func < (a: LocalDay, b: LocalDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    public var description: String {
        func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return "\(year)-\(pad(month))-\(pad(day))"
    }
}

public struct ClockTime: Codable, Hashable, Comparable, Sendable {
    public let hour: Int
    public let minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    public func date(on day: LocalDay, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(
            year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))!
    }

    public static func < (a: ClockTime, b: ClockTime) -> Bool {
        (a.hour, a.minute) < (b.hour, b.minute)
    }
}
