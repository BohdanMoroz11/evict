import Foundation
import Testing
@testable import EvictCore

let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return c
}()
let monday = LocalDay(year: 2026, month: 3, day: 2)
let tuesday = LocalDay(year: 2026, month: 3, day: 3)
let wednesday = LocalDay(year: 2026, month: 3, day: 4)

func at(_ hour: Int, _ minute: Int, _ day: LocalDay) -> Date {
    ClockTime(hour: hour, minute: minute).date(on: day, calendar: calendar)
}

func times(_ wake: Int, _ deadline: Int) -> MorningTimes {
    try! MorningTimes(wake: ClockTime(hour: wake, minute: 0), deadline: ClockTime(hour: deadline, minute: 0))
}

@Suite struct PlanTests {
    @Test func editableUntilMidnightThenLocked() throws {
        var book = PlanBook()
        try book.set(.morning(times(7, 9)), for: tuesday, now: at(23, 59, monday), calendar: calendar)
        #expect(throws: PlanError.locked) {
            try book.set(.skip, for: tuesday, now: at(0, 0, tuesday), calendar: calendar)
        }
        #expect(throws: PlanError.locked) {
            try book.set(.skip, for: monday, now: at(8, 0, tuesday), calendar: calendar)
        }
        #expect(book.plan(for: tuesday) == .morning(times(7, 9)))
    }

    @Test func decisionTimeLocksTheEveningBefore() throws {
        var book = PlanBook()
        try book.setLock(minutesBeforeMidnight: 120, now: at(20, 0, monday), calendar: calendar)
        #expect(book.lockTime(for: tuesday, calendar: calendar) == at(22, 0, monday))
        try book.set(.morning(times(7, 9)), for: tuesday, now: at(21, 59, monday), calendar: calendar)
        #expect(throws: PlanError.locked) {
            try book.set(.skip, for: tuesday, now: at(22, 0, monday), calendar: calendar)
        }
    }

    @Test func decisionTimeCannotMoveOnceReached() throws {
        var book = PlanBook()
        try book.setLock(minutesBeforeMidnight: 120, now: at(20, 0, monday), calendar: calendar)
        #expect(throws: PlanError.locked) {
            try book.setLock(minutesBeforeMidnight: 0, now: at(22, 0, monday), calendar: calendar)
        }
        // From midnight the next evening is the one that counts.
        try book.setLock(minutesBeforeMidnight: 60, now: at(0, 0, tuesday), calendar: calendar)
        #expect(book.lockTime(for: wednesday, calendar: calendar) == at(23, 0, tuesday))
        #expect(throws: PlanError.decisionTimePassed) {
            try book.setLock(minutesBeforeMidnight: 240, now: at(21, 0, tuesday), calendar: calendar)
        }
        #expect(book.lockMinutesBeforeMidnight == 60)
    }

    @Test func untouchedDayRepeatsLatestMorningButNotSkip() throws {
        var book = PlanBook()
        #expect(book.plan(for: monday) == nil)
        try book.set(.morning(times(7, 9)), for: monday, now: at(0, 0, monday) - 1, calendar: calendar)
        try book.set(.skip, for: tuesday, now: at(20, 0, monday), calendar: calendar)
        #expect(book.plan(for: tuesday) == .skip)
        #expect(book.plan(for: wednesday) == .morning(times(7, 9)))
    }

    @Test func deadlineMustFollowWake() {
        #expect(throws: PlanError.deadlineNotAfterWake) {
            try MorningTimes(wake: ClockTime(hour: 9, minute: 0), deadline: ClockTime(hour: 9, minute: 0))
        }
    }

    @Test func survivesSaving() throws {
        var book = PlanBook()
        try book.set(.morning(times(7, 9)), for: tuesday, now: at(8, 0, monday), calendar: calendar)
        try book.set(.skip, for: wednesday, now: at(8, 0, monday), calendar: calendar)
        let loaded = try JSONDecoder().decode(PlanBook.self, from: JSONEncoder().encode(book))
        #expect(loaded == book)
    }

    @Test func dayMathCrossesDaylightSavingAndYearEnd() {
        let springForward = LocalDay(year: 2026, month: 3, day: 29)
        let next = springForward.adding(days: 1, calendar: calendar)
        #expect(next == LocalDay(year: 2026, month: 3, day: 30))
        #expect(next.start(in: calendar).timeIntervalSince(springForward.start(in: calendar)) == 23 * 3600)
        #expect(LocalDay(year: 2026, month: 12, day: 31).adding(days: 1, calendar: calendar)
            == LocalDay(year: 2027, month: 1, day: 1))
    }
}

@Suite struct SessionTests {
    let session = Session(day: tuesday, times: times(7, 9), calendar: calendar)

    @Test func phasesFollowTheClock() {
        #expect(session.phase(at: at(6, 59, tuesday)) == .armed)
        #expect(session.phase(at: at(7, 0, tuesday)) == .guiding)
        #expect(session.phase(at: at(9, 0, tuesday)) == .terror)
        #expect(session.phase(at: at(0, 0, wednesday)) == .lapsed)
    }

    @Test func endsOnce() throws {
        var session = session
        let exit = Outcome.exited(at: at(9, 10, tuesday))
        try session.end(exit)
        #expect(session.phase(at: at(9, 11, tuesday)) == .ended(exit))
        #expect(throws: SessionError.alreadyEnded) {
            try session.end(.bailed(at: at(9, 12, tuesday), reason: "sick"))
        }
    }
}
