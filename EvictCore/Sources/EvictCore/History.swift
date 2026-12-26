import Foundation

/// What is kept about a finished morning.
public struct MorningRecord: Codable, Equatable, Sendable {
    public let day: LocalDay
    public let wakeAt: Date
    public let deadline: Date
    /// Nil when the day lapsed.
    public let outcome: Outcome?
    public let rhythm: Rhythm
    /// The last action that fired before the end: the best guess at what worked.
    public let lastAction: ScheduledAction?
    /// Lines and sounds that fired, so the next mornings can avoid them.
    public let used: Set<String>

    public init(session: Session, rhythm: Rhythm, timeline: [ScheduledAction]) {
        day = session.day
        wakeAt = session.wakeAt
        deadline = session.deadline
        outcome = session.outcome
        self.rhythm = rhythm
        let end = session.outcome?.date ?? session.dayEnd
        let fired = timeline.filter { $0.fireAt <= end }
        lastAction = fired.max { $0.fireAt < $1.fireAt }
        used = Set(fired.flatMap { [$0.line, $0.sound].compactMap(\.self) })
    }

    /// Minutes past the deadline at exit; negative when early. Nil without an exit.
    public var minutesLate: Double? {
        guard case .exited(let at) = outcome else { return nil }
        return at.timeIntervalSince(deadline) / 60
    }
}
