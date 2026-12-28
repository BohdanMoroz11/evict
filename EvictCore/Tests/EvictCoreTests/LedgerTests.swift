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

    func withCode() throws -> Ledger {
        var ledger = try planned()
        try ledger.setWakeCode("shampoo", now: at(20, 0, monday), calendar: calendar, director: director)
        ledger.refresh(now: at(7, 0, tuesday), calendar: calendar, director: director)
        return ledger
    }

    @Test func wakeAlarmRepeatsUntilTheRightCodeIsScanned() throws {
        var ledger = try withCode()
        let now = at(7, 5, tuesday)
        let before = ledger.timeline(from: now, director: director)
        let alarms = before.filter { $0.stage == .scan }
        #expect(alarms.first?.fireAt == now + 60)
        #expect(alarms.allSatisfy { $0.layer == .alarm && $0.fireAt < at(9, 0, tuesday) })
        let wrong = ledger.scan("toothpaste", now: now)
        #expect(!wrong)
        let right = ledger.scan("shampoo", now: now)
        #expect(right)
        let after = ledger.timeline(from: now, director: director)
        #expect(!after.contains { $0.stage == .scan || $0.stage == .wake })
        // Everything else stays registered as it was.
        let rest = Set(before.filter { $0.stage != .scan }.map(\.systemID))
        #expect(rest.isSubset(of: Set(after.map(\.systemID))))
        #expect(after.contains { $0.fireAt == at(9, 0, tuesday) && $0.stage == .terror })
    }

    @Test func scanningOnlyCountsAfterTheAlarmAndBeforeTheDeadline() throws {
        var ledger = try withCode()
        let early = ledger.scan("shampoo", now: at(6, 59, tuesday))
        let late = ledger.scan("shampoo", now: at(9, 0, tuesday))
        #expect(!early && !late)
    }

    @Test func codeCannotBeSwappedWhileAMorningIsLockedIn() throws {
        var ledger = try withCode()
        for code in ["pillow", nil] {
            #expect(throws: PlanError.locked) {
                try ledger.setWakeCode(code, now: at(7, 1, tuesday), calendar: calendar, director: director)
            }
        }
        #expect(ledger.wakeCode == "shampoo")
        try ledger.end(.exited(at: at(8, 0, tuesday)), calendar: calendar, director: director)
        try ledger.setWakeCode(nil, now: at(8, 1, tuesday), calendar: calendar, director: director)
        #expect(ledger.current?.session.needsScan == false)
    }

    @Test func rehearsalAsksForTheCodeToo() throws {
        var ledger = try planned()
        try ledger.setWakeCode("shampoo", now: at(20, 0, monday), calendar: calendar, director: director)
        let now = at(21, 0, monday)
        _ = ledger.rehearse(now: now, calendar: calendar)
        #expect(ledger.timeline(from: now, director: director).prefix(2).map(\.stage) == [.scan, .scan])
        let scanned = ledger.scan("shampoo", now: now + 61)
        #expect(scanned)
        #expect(ledger.current?.session.scannedAt == nil)
    }

    @Test func bailingInTheEveningAfterTheDecisionTimeSkipsTomorrow() throws {
        var ledger = try planned()
        try ledger.setLock(minutesBeforeMidnight: 120, now: at(20, 0, monday), calendar: calendar)
        #expect(ledger.isLockedIn(now: at(22, 0, monday), calendar: calendar))
        try ledger.end(.bailed(at: at(22, 30, monday), reason: "fever"), calendar: calendar, director: director)
        #expect(ledger.current?.session.day == wednesday)
    }

    @Test func remindersNameThePlanBeforeEachDecisionTime() throws {
        var ledger = try planned()
        try ledger.setLock(minutesBeforeMidnight: 120, now: at(18, 0, monday), calendar: calendar)
        let reminders = ledger.reminders(from: at(20, 0, monday), calendar: calendar)
        #expect(reminders.map(\.fireAt).prefix(3) == [at(21, 30, monday), at(19, 0, tuesday), at(21, 30, tuesday)])
        #expect(reminders[0].lockAt == at(22, 0, monday))
        #expect(reminders.allSatisfy { $0.plan == .morning(times(7, 9)) })
        #expect(Ledger().reminders(from: at(12, 0, monday), calendar: calendar).first?.plan == nil)
    }

    /// The phone holds state from the first version. Failing to read it would wipe the
    /// plan and history.
    @Test func stateFromTheFirstVersionStillLoads() throws {
        let ledger = try planned()
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(ledger)) as? [String: Any])
        var current = try #require(json["current"] as? [String: Any])
        var session = try #require(current["session"] as? [String: Any])
        #expect(session.removeValue(forKey: "scanRequired") != nil)
        current["session"] = session
        json["current"] = current
        #expect(json["wakeCode"] == nil && (json["plans"] as? [String: Any])?.keys.count == 1)
        let loaded = try JSONDecoder().decode(Ledger.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(loaded.current?.session.wakeAt == ledger.current?.session.wakeAt)
        #expect(loaded.current?.session.needsScan == false)
        #expect(loaded.plans == ledger.plans)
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
