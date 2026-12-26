import Foundation

/// A session plus the inputs that make its timeline reproducible.
public struct Morning: Codable, Equatable, Sendable {
    public fileprivate(set) var session: Session
    public let previousRhythm: Rhythm?
    public let recentlyUsed: Set<String>

    public init(session: Session, previousRhythm: Rhythm? = nil, recentlyUsed: Set<String> = []) {
        self.session = session
        self.previousRhythm = previousRhythm
        self.recentlyUsed = recentlyUsed
    }
}

extension Director {
    public func timeline(for morning: Morning, from now: Date) -> [ScheduledAction] {
        timeline(for: morning.session, from: now,
                 previousRhythm: morning.previousRhythm, recentlyUsed: morning.recentlyUsed)
    }
}

/// Everything Evict remembers: plans, the armed morning, history, and an optional
/// rehearsal. Decides which morning is armed.
public struct Ledger: Codable, Equatable, Sendable {
    public private(set) var plans = PlanBook()
    /// The next or running real morning.
    public private(set) var current: Morning?
    /// A short trial run. It lives beside the real morning, which stays armed.
    public private(set) var rehearsal: Morning?
    public private(set) var history: [MorningRecord] = []

    public init() {}

    public var active: Morning? { rehearsal ?? current }

    /// Call whenever the app wakes up. Closes mornings that ran out and arms the next.
    public mutating func refresh(now: Date, calendar: Calendar, director: Director) {
        if let trial = rehearsal, trial.session.phase(at: now).isOver { rehearsal = nil }
        if let morning = current {
            if morning.session.phase(at: now).isOver {
                record(morning, director: director)
            } else if PlanBook.isLocked(morning.session.day, now: now, calendar: calendar) {
                return
            }
        }
        current = next(now: now, calendar: calendar)
    }

    public mutating func plan(
        _ plan: DayPlan, for day: LocalDay, now: Date, calendar: Calendar, director: Director
    ) throws(PlanError) {
        try plans.set(plan, for: day, now: now, calendar: calendar)
        refresh(now: now, calendar: calendar, director: director)
    }

    /// Ends the running morning or rehearsal, then arms the next one.
    public mutating func end(
        _ outcome: Outcome, calendar: Calendar, director: Director
    ) throws(SessionError) {
        if rehearsal != nil {
            rehearsal = nil
        } else if current != nil {
            try current!.session.end(outcome)
        }
        refresh(now: outcome.date, calendar: calendar, director: director)
    }

    /// Starts a trial run. Refused once a real morning is locked in, or it would be a
    /// way to hide from it.
    public mutating func rehearse(now: Date, calendar: Calendar) -> Bool {
        if let current, PlanBook.isLocked(current.session.day, now: now, calendar: calendar) { return false }
        rehearsal = Morning(session: Session(rehearsalAt: now, calendar: calendar))
        return true
    }

    /// What should be registered with the system right now.
    public func timeline(from now: Date, director: Director) -> [ScheduledAction] {
        [rehearsal, current].compactMap(\.self)
            .flatMap { director.timeline(for: $0, from: now) }
            .sorted { $0.fireAt < $1.fireAt }
    }

    private func next(now: Date, calendar: Calendar) -> Morning? {
        let today = LocalDay(containing: now, calendar: calendar)
        // Two weeks ahead, so a skipped day does not leave the following ones unarmed.
        for offset in 0...14 {
            let day = today.adding(days: offset, calendar: calendar)
            guard case .morning(let times) = plans.plan(for: day),
                  !history.contains(where: { $0.day == day }) else { continue }
            let session = Session(day: day, times: times, calendar: calendar)
            // Never spring a morning on the user that was not armed before it began.
            guard session.wakeAt > now else { continue }
            return Morning(session: session, previousRhythm: history.last?.rhythm,
                           recentlyUsed: history.suffix(2).reduce(into: []) { $0.formUnion($1.used) })
        }
        return nil
    }

    private mutating func record(_ morning: Morning, director: Director) {
        history.append(MorningRecord(
            session: morning.session,
            rhythm: director.rhythm(for: morning.session.day, avoiding: morning.previousRhythm),
            timeline: director.fullTimeline(
                for: morning.session, previousRhythm: morning.previousRhythm,
                recentlyUsed: morning.recentlyUsed)))
    }
}
