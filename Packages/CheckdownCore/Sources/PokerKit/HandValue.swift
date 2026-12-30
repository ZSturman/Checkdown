import Foundation

/// The strength of the best five-card hand. Larger is better; equal values split the pot.
public struct HandValue: Comparable, Hashable, Sendable {
    public enum Category: Int, Sendable, CaseIterable {
        case highCard, pair, twoPair, threeOfAKind, straight, flush, fullHouse, fourOfAKind, straightFlush

        public var name: String {
            ["High card", "Pair", "Two pair", "Three of a kind", "Straight", "Flush",
             "Full house", "Four of a kind", "Straight flush"][rawValue]
        }
    }

    public let score: Int
    public var category: Category { Category(rawValue: score >> 20)! }

    public static func < (a: HandValue, b: HandValue) -> Bool { a.score < b.score }

    private init(_ category: Category, _ ranks: [Int]) {
        var value = category.rawValue
        for index in 0..<5 { value = value << 4 | (index < ranks.count ? ranks[index] : 0) }
        score = value
    }

    /// Evaluates five to seven cards.
    public init(_ cards: [Card]) {
        precondition((5...7).contains(cards.count), "A hand needs five to seven cards")
        var counts = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        var suitMasks = (0, 0, 0, 0)
        var suitCounts = (0, 0, 0, 0)
        var allMask = 0
        withUnsafeMutableBytes(of: &counts) { rawCounts in
            let count = rawCounts.bindMemory(to: Int.self)
            withUnsafeMutableBytes(of: &suitMasks) { rawMasks in
                let masks = rawMasks.bindMemory(to: Int.self)
                withUnsafeMutableBytes(of: &suitCounts) { rawSuits in
                    let suits = rawSuits.bindMemory(to: Int.self)
                    for card in cards {
                        let bit = 1 << card.rank.rawValue
                        count[card.rank.rawValue] += 1
                        masks[card.suit.rawValue] |= bit
                        suits[card.suit.rawValue] += 1
                        allMask |= bit
                    }
                }
            }
        }
        let flushMask = suitCounts.0 >= 5 ? suitMasks.0 : suitCounts.1 >= 5 ? suitMasks.1
            : suitCounts.2 >= 5 ? suitMasks.2 : suitCounts.3 >= 5 ? suitMasks.3 : 0

        if flushMask != 0, let high = HandValue.straightHigh(flushMask) {
            self.init(.straightFlush, [high]); return
        }

        var quad = 0, trips = 0, secondTrips = 0, pair = 0, secondPair = 0
        withUnsafeBytes(of: &counts) { raw in
            let count = raw.bindMemory(to: Int.self)
            for rank in stride(from: 14, through: 2, by: -1) {
                switch count[rank] {
                case 4: quad = rank
                case 3: if trips == 0 { trips = rank } else { secondTrips = rank }
                case 2: if pair == 0 { pair = rank } else if secondPair == 0 { secondPair = rank }
                default: break
                }
            }
        }

        if quad > 0 {
            self.init(.fourOfAKind, [quad] + HandValue.top(allMask & ~(1 << quad), 1)); return
        }
        if trips > 0, max(secondTrips, pair) > 0 {
            self.init(.fullHouse, [trips, max(secondTrips, pair)]); return
        }
        if flushMask != 0 {
            self.init(.flush, HandValue.top(flushMask, 5)); return
        }
        if let high = HandValue.straightHigh(allMask) {
            self.init(.straight, [high]); return
        }
        if trips > 0 {
            self.init(.threeOfAKind, [trips] + HandValue.top(allMask & ~(1 << trips), 2)); return
        }
        if secondPair > 0 {
            self.init(.twoPair, [pair, secondPair] + HandValue.top(allMask & ~(1 << pair) & ~(1 << secondPair), 1)); return
        }
        if pair > 0 {
            self.init(.pair, [pair] + HandValue.top(allMask & ~(1 << pair), 3)); return
        }
        self.init(.highCard, HandValue.top(allMask, 5))
    }

    private static func top(_ mask: Int, _ limit: Int) -> [Int] {
        var result: [Int] = []
        var rank = 14
        while rank >= 2, result.count < limit {
            if mask & (1 << rank) != 0 { result.append(rank) }
            rank -= 1
        }
        return result
    }

    private static func straightHigh(_ mask: Int) -> Int? {
        let wheel = mask & (1 << 14) != 0 ? mask | (1 << 1) : mask
        for high in stride(from: 14, through: 5, by: -1) where (wheel >> (high - 4)) & 0b11111 == 0b11111 { return high }
        return nil
    }
}
