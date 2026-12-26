import Foundation

/// The emergency exit: wait with the app open, then type a sentence and a reason.
/// Leaving the app starts the wait again, which the app does by making a new value.
public struct BailOut: Equatable, Sendable {
    /// Plain words, because iOS swaps apostrophes and quotes for curly ones.
    public static let sentence =
        "I am choosing to stay inside today and I know I am breaking the promise I made last night"

    public let readyAt: Date

    public init(startedAt: Date, wait: TimeInterval) { readyAt = startedAt.addingTimeInterval(wait) }

    public func secondsLeft(at now: Date) -> Int {
        max(0, Int(readyAt.timeIntervalSince(now).rounded(.up)))
    }

    public func accepts(sentence: String, reason: String, at now: Date) -> Bool {
        now >= readyAt
            && Self.normal(sentence) == Self.normal(Self.sentence)
            && Self.normal(reason).count >= 10
    }

    private static func normal(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: .punctuationCharacters)
    }
}
