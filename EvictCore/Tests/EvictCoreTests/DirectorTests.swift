import Foundation
import Testing
@testable import EvictCore

@Suite struct DirectorTests {
    let director = Director(content: .placeholder)
    let session = Session(day: tuesday, times: times(7, 9), calendar: calendar)
    /// Runs into the limits, which the default settings no longer do on a usual morning.
    let tight: Director = {
        var config = DirectorConfig()
        config.alarmLimit = 60
        return Director(content: .placeholder, config: config)
    }()
    var evening: Date { at(22, 0, monday) }

    @Test func wakesGuidesThenEscalatesFromTheDeadline() {
        let timeline = director.timeline(for: session, from: evening)
        #expect(timeline.first?.fireAt == session.wakeAt)
        #expect(timeline.first?.stage == .wake)
        #expect(timeline.first { $0.stage == .terror }?.fireAt == session.deadline)
        #expect(timeline.filter { $0.stage == .guide }.allSatisfy {
            $0.fireAt > session.wakeAt && $0.fireAt < session.deadline
        })
        #expect(timeline.map(\.fireAt) == timeline.map(\.fireAt).sorted())
        #expect(Set(timeline.map(\.id)).count == timeline.count)
        #expect(!timeline.contains { $0.text.contains("{") })
    }

    @Test func staysWithinSystemLimits() {
        let timeline = tight.timeline(for: session, from: evening)
        #expect(timeline.filter { $0.layer == .alarm }.count == tight.config.alarmLimit)
        #expect(timeline.filter { $0.layer == .notification }.count <= director.config.notificationLimit)
    }

    @Test func rearmingKeepsTheSameActionsAndAddsMore() {
        let first = tight.timeline(for: session, from: evening)
        let later = tight.timeline(for: session, from: at(9, 20, tuesday))
        let stillPending = Set(first.filter { $0.fireAt > at(9, 20, tuesday) })
        #expect(stillPending.isSubset(of: Set(later)))
        #expect(later.last!.fireAt > first.last!.fireAt)
    }

    @Test func nothingAfterTheEnd() throws {
        var session = session
        try session.end(.exited(at: at(8, 30, tuesday)))
        #expect(director.timeline(for: session, from: at(8, 31, tuesday)).isEmpty)
        #expect(director.timeline(for: self.session, from: at(1, 0, wednesday)).isEmpty)
    }

    @Test func neverLongSilenceInTerrorOnAnyDay() {
        for offset in 0..<60 {
            let day = tuesday.adding(days: offset, calendar: calendar)
            let session = Session(day: day, times: times(7, 9), calendar: calendar)
            let alarms = director.fullTimeline(for: session, previousRhythm: nil, recentlyUsed: [])
                .filter { $0.layer == .alarm && $0.stage == .terror }
            for (a, b) in zip(alarms, alarms.dropFirst()) {
                let gap = b.fireAt.timeIntervalSince(a.fireAt)
                #expect(gap >= 60 && gap <= 300)
            }
        }
    }

    @Test func rhythmChangesFromDayToDay() {
        var previous: Rhythm?
        var seen: Set<Rhythm> = []
        for offset in 0..<30 {
            let rhythm = director.rhythm(for: tuesday.adding(days: offset, calendar: calendar), avoiding: previous)
            #expect(rhythm != previous)
            seen.insert(rhythm)
            previous = rhythm
        }
        #expect(seen.count == Rhythm.allCases.count)
    }

    @Test func recentLinesComeLastAndNeverTwiceInARow() {
        let lines = ContentLibrary.placeholder.terrorLines
        let recent = Set(lines.prefix(3))
        let dealt = director.fullTimeline(for: session, previousRhythm: nil, recentlyUsed: recent)
            .filter { $0.stage == .terror }.map(\.line)
        #expect(recent.isDisjoint(with: dealt.prefix(lines.count - 3)))
        #expect(!zip(dealt, dealt.dropFirst()).contains { $0 == $1 })
    }

    @Test func shortMorningSkipsMilestonesBeforeWake() throws {
        let short = Session(
            day: tuesday,
            times: try MorningTimes(wake: ClockTime(hour: 8, minute: 40), deadline: ClockTime(hour: 9, minute: 0)),
            calendar: calendar)
        let guide = director.timeline(for: short, from: evening).filter { $0.stage == .guide }
        #expect(guide.count == 3)
    }

    @Test func recordNamesWhatFiredLast() throws {
        var session = session
        let timeline = director.timeline(for: session, from: evening)
        try session.end(.exited(at: at(9, 0, tuesday) + 1))
        let record = MorningRecord(session: session, rhythm: .bursts, timeline: timeline)
        #expect(record.lastAction?.fireAt == session.deadline)
        #expect(record.used.contains(timeline[0].line))
        #expect(abs(record.minutesLate! - 1.0 / 60) < 0.001)
    }
}

private actor FakeLayer: Layer {
    struct Broken: Error {}
    nonisolated let kind: LayerKind
    let broken: Bool
    private(set) var armed: [ScheduledAction] = []

    init(_ kind: LayerKind, broken: Bool = false) {
        self.kind = kind
        self.broken = broken
    }

    func arm(_ actions: [ScheduledAction]) throws {
        if broken { throw Broken() }
        armed = actions
    }

    func disarm() { armed = [] }
}

@Test func brokenLayerDoesNotStopTheOthers() async {
    let session = Session(day: tuesday, times: times(7, 9), calendar: calendar)
    let timeline = Director(content: .placeholder).timeline(for: session, from: at(22, 0, monday))
    let notifications = FakeLayer(.notification)
    let escalation = Escalation(layers: [FakeLayer(.alarm, broken: true), notifications])
    let failures = await escalation.arm(timeline)
    #expect(Array(failures.keys) == [.alarm])
    let armed = await notifications.armed
    #expect(!armed.isEmpty && armed.allSatisfy { $0.layer == .notification })
    await escalation.disarm()
    #expect(await notifications.armed.isEmpty)
}
