/// What the layers say and play. Items are identified by their own text or file name,
/// so the history can record what was used and the director can avoid repeating it.
public struct ContentLibrary: Codable, Equatable, Sendable {
    public var wakeSounds: [String]
    public var terrorSounds: [String]
    public var wakeLines: [String]
    public var scanLines: [String]
    public var guideLines: [String]
    public var terrorLines: [String]

    public init(
        wakeSounds: [String], terrorSounds: [String],
        wakeLines: [String], scanLines: [String], guideLines: [String], terrorLines: [String]
    ) {
        self.wakeSounds = wakeSounds
        self.terrorSounds = terrorSounds
        self.wakeLines = wakeLines
        self.scanLines = scanLines
        self.guideLines = guideLines
        self.terrorLines = terrorLines
    }

    /// Placeholder copy until the tone is settled with the user. `{minutes}` is the
    /// time left before the deadline, or past it once the deadline has gone.
    public static let placeholder = ContentLibrary(
        wakeSounds: ["default"],
        terrorSounds: ["default"],
        wakeLines: ["Morning. The clock is running."],
        scanLines: [
            "Get up and scan the code.",
            "The code is not in your bed.",
            "Stop buys you one minute. The code ends it.",
            "Feet on the floor. Scan.",
        ],
        guideLines: [
            "{minutes} min left. Shower, clothes, door.",
            "{minutes} min left. The bed is not on the list.",
            "{minutes} min left. Shoes would be a good sign.",
            "{minutes} min left. Yesterday's you made a promise.",
            "{minutes} min left. Keys, phone, out.",
            "{minutes} min left. Do not sit down.",
        ],
        terrorLines: [
            "{minutes} min late. This stops on the street.",
            "{minutes} min late. Still here?",
            "{minutes} min late. The bed is winning.",
            "{minutes} min late. You wrote this rule, not me.",
            "{minutes} min late. I have all morning.",
            "{minutes} min late. Shoes. Door. Now.",
            "{minutes} min late. Outside has never let you down.",
            "{minutes} min late. Lying down does not mute me.",
        ]
    )
}

/// Seedable generator, so the same morning always produces the same timeline.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    init(day: LocalDay) {
        self.init(seed: UInt64(day.year * 10_000 + day.month * 100 + day.day))
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Deals items in random order without repeating until all were used. Items used on
/// recent days come out last, and the same item never comes twice in a row.
struct Deck {
    private let items: [String]
    private let recent: Set<String>
    private var pile: [String] = []
    private var last: String?

    init(_ items: [String], recent: Set<String>) {
        self.items = items
        self.recent = recent
    }

    mutating func deal(using rng: inout SplitMix64) -> String? {
        if pile.isEmpty {
            let shuffled = items.shuffled(using: &rng)
            let fresh = last == nil ? shuffled.filter { !recent.contains($0) } : shuffled
            let stale = last == nil ? shuffled.filter { recent.contains($0) } : []
            pile = fresh + stale
            if pile.count > 1, pile.first == last { pile.swapAt(0, pile.count - 1) }
        }
        guard !pile.isEmpty else { return nil }
        last = pile.removeFirst()
        return last
    }
}
