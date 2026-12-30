import Foundation

public enum Suit: Int, CaseIterable, Codable, Sendable, Hashable {
    case clubs, diamonds, hearts, spades

    public var letter: Character { ["c", "d", "h", "s"][rawValue] }
    public var symbol: String { ["♣", "♦", "♥", "♠"][rawValue] }
    public var name: String { ["clubs", "diamonds", "hearts", "spades"][rawValue] }
    public var isRed: Bool { self == .diamonds || self == .hearts }

    public init?(letter: Character) {
        guard let match = Suit.allCases.first(where: { $0.letter == Character(letter.lowercased()) }) else { return nil }
        self = match
    }
}

public enum Rank: Int, CaseIterable, Codable, Sendable, Hashable, Comparable {
    case two = 2, three, four, five, six, seven, eight, nine, ten, jack, queen, king, ace

    public var letter: Character { Array("23456789TJQKA")[rawValue - 2] }
    /// What is printed on a card: "10" rather than "T".
    public var label: String { self == .ten ? "10" : String(letter) }
    public var name: String {
        ["two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "jack", "queen", "king", "ace"][rawValue - 2]
    }

    public init?(letter: Character) {
        guard let match = Rank.allCases.first(where: { $0.letter == Character(letter.uppercased()) }) else { return nil }
        self = match
    }

    public static func < (a: Rank, b: Rank) -> Bool { a.rawValue < b.rawValue }
}

public struct Card: Hashable, Codable, Sendable, CustomStringConvertible {
    public let rank: Rank
    public let suit: Suit

    public init(_ rank: Rank, _ suit: Suit) {
        self.rank = rank
        self.suit = suit
    }

    /// Reads the usual two-character form, for example "Ah" or "Td".
    public init?(_ text: String) {
        let parts = Array(text)
        guard parts.count == 2, let rank = Rank(letter: parts[0]), let suit = Suit(letter: parts[1]) else { return nil }
        self.init(rank, suit)
    }

    public var description: String { "\(rank.letter)\(suit.letter)" }
    public var display: String { "\(rank.label)\(suit.symbol)" }
    public var spokenName: String { "\(rank.name) of \(suit.name)" }

    public static let deck: [Card] = Suit.allCases.flatMap { suit in Rank.allCases.map { Card($0, suit) } }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let card = Card(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a card: \(text)"))
        }
        self = card
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

extension Array where Element == Card {
    /// Reads "Ah Kd" or "AhKd". Returns nil if any part is not a card or a card repeats.
    public init?(cards text: String) {
        let compact = Swift.Array<Character>(text.filter { !$0.isWhitespace })
        guard compact.count.isMultiple(of: 2) else { return nil }
        var result: [Card] = []
        for index in stride(from: 0, to: compact.count, by: 2) {
            guard let card = Card(String(compact[index...index + 1])) else { return nil }
            result.append(card)
        }
        guard Set(result).count == result.count else { return nil }
        self = result
    }

    public var display: String { map(\.display).joined(separator: " ") }
}

/// A small, fast generator that gives the same sequence for the same seed on every device.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
