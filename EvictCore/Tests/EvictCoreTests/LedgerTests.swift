import Foundation
import Testing
@testable import EvictCore

@Suite struct LedgerTests {
    let director = Director(content: .placeholder)

    func planned() throws -> Ledger {
        var ledger = Ledger()
        try ledger.plan(.morning(times(7, 9)), for: tuesday, now: at(20, 0, monday), calendar: calendar, director: director)
        return ledger
    }

    @Test func planningArmsTomorrowAndReplanningMovesIt() throws {
        var ledger = try planned()
        #expect(ledger.current?.session.wakeAt == at(7, 0, tuesday))
        let before = Set(ledger.timeline(from: at(20, 0, monday), director: director).map(\.systemID))
        try ledger.plan(.morning(times(8, 9)), for: tuesday, now: at(21, 0, monday), calendar: calendar, director: director)
        #expect(ledger.current?.session.wakeAt == at(8, 0, tuesday))
        let after = ledger.timeline(from: at(21, 0, monday), director: director)
        #expect(after.first?.fireAt == at(8, 0, tuesday))
        #expect(!before.contains(after[0].systemID))
    }

    @Test func skippedDayLeavesTheDayAfterArmed() throws {
        var ledger = try planned()
        ledger.refresh(now: at(0, 1, tuesday), calendar: calendar, director: director)
        try ledger.end(.exited(at: at(8, 0, tuesday)), calendar: calendar, director: director)
        try ledger.plan(.skip, for: wednesday, now: at(20, 0, tuesday), calendar: calendar, director: director)
        #expect(ledger.current?.session.day == LocalDay(year: 2026, month: 3, day: 5))
    }

    @Test func exitIsRecordedAndArmsTheNextDayWithFreshContent() throws {
        var ledger = try planned()
        try ledger.end(.exited(at: at(9, 30, tuesday)), calendar: calendar, director: director)
        #expect(ledger.history.count == 1)
        #expect(ledger.history[0].minutesLate == 30)
        let next = try #require(ledger.current)
        #expect(next.session.day == wednesday)
        #expect(next.previousRhythm == ledger.history[0].rhythm)
        #expect(!next.recentlyUsed.isEmpty)
        // Ending must not re-arm the same day, even before its wake time.
        ledger.refresh(now: at(9, 31, tuesday), calendar: calendar, director: director)
        #expect(ledger.current?.session.day == wednesday)
    }

    @Test func leavingBeforeWakeDoesNotArmTheSameDayAgain() throws {
        var ledger = try planned()
        try ledger.end(.exited(at: at(6, 0, tuesday)), calendar: calendar, director: director)
        #expect(ledger.current?.session.day == wednesday)
    }

    @Test func runningMorningSurvivesRefresh() throws {
        var ledger = try planned()
        ledger.refresh(now: at(9, 30, tuesday), calendar: calendar, director: director)
        #expect(ledger.current?.session.day == tuesday)
        #expect(ledger.current?.session.phase(at: at(9, 30, tuesday)) == .terror)
    }

    @Test func lapsedMorningIsRecordedAndLateLaunchSpringsNothing() throws {
        var ledger = try planned()
        ledger.refresh(now: at(10, 0, wednesday), calendar: calendar, director: director)
        #expect(ledger.history.map(\.outcome) == [nil])
        #expect(ledger.current?.session.day == LocalDay(year: 2026, month: 3, day: 5))
    }

    @Test func rehearsalKeepsTheRealMorningArmedAndLeavesNoTrace() throws {
        var ledger = try planned()
        let now = at(21, 0, monday)
        let started = ledger.rehearse(now: now, calendar: calendar)
        #expect(started)
        let timeline = ledger.timeline(from: now, director: director)
        #expect(timeline.first?.fireAt == now + 60)
        #expect(timeline.contains { $0.fireAt == at(7, 0, tuesday) })
        #expect(Set(timeline.map(\.systemID)).count == timeline.count)
        try ledger.end(.exited(at: now + 200), calendar: calendar, director: director)
        #expect(ledger.rehearsal == nil && ledger.history.isEmpty)
        #expect(ledger.current?.session.day == tuesday)
    }

    @Test func rehearsalCannotHideALockedMorning() throws {
        var ledger = try planned()
        let started = ledger.rehearse(now: at(0, 1, tuesday), calendar: calendar)
        #expect(!started)
        #expect(ledger.rehearsal == nil)
    }

    @Test func forgottenRehearsalExpires() throws {
        var ledger = try planned()
        _ = ledger.rehearse(now: at(21, 0, monday), calendar: calendar)
        ledger.refresh(now: at(21, 16, monday), calendar: calendar, director: director)
        #expect(ledger.rehearsal == nil)
    }

    @Test func survivesSaving() throws {
        var ledger = try planned()
        try ledger.end(.bailed(at: at(9, 30, tuesday), reason: "fever"), calendar: calendar, director: director)
        let loaded = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        #expect(loaded == ledger)
    }
}

@Suite struct BailOutTests {
    let bail = BailOut(startedAt: at(9, 0, tuesday), wait: 120)

    @Test func needsWaitSentenceAndReason() {
        let ready = at(9, 2, tuesday)
        #expect(bail.secondsLeft(at: at(9, 1, tuesday)) == 60)
        #expect(!bail.accepts(sentence: BailOut.sentence, reason: "I have a fever", at: ready - 1))
        #expect(!bail.accepts(sentence: "I am staying", reason: "I have a fever", at: ready))
        #expect(!bail.accepts(sentence: BailOut.sentence, reason: "meh", at: ready))
        #expect(bail.accepts(sentence: "  " + BailOut.sentence.uppercased() + ". ", reason: "I have a fever", at: ready))
    }
}
