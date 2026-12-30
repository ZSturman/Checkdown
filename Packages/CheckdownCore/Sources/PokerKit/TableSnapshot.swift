import Foundation

public enum Street: Int, Codable, Sendable, CaseIterable, Comparable {
    case preflop, flop, turn, river

    public var boardCount: Int { [0, 3, 4, 5][rawValue] }
    public var name: String { ["Pre-flop", "Flop", "Turn", "River"][rawValue] }
    public static func < (a: Street, b: Street) -> Bool { a.rawValue < b.rawValue }

    public init?(boardCount: Int) {
        guard let street = Street.allCases.first(where: { $0.boardCount == boardCount }) else { return nil }
        self = street
    }
}

public enum PlayerAction: Hashable, Codable, Sendable {
    case fold
    case check
    case call
    /// Bet or raise so that this player's total for the current street becomes the amount.
    case raise(to: Int)

    public var summary: String {
        switch self {
        case .fold: "Fold"
        case .check: "Check"
        case .call: "Call"
        case .raise(let amount): "Raise to \(amount)"
        }
    }
}

/// Everything the decision engine may know, whichever app or service the table belongs to.
/// It holds only what the player at that seat could see.
public struct TableSnapshot: Hashable, Codable, Sendable {
    public var handID: String
    public var heroCards: [Card]
    public var board: [Card]
    /// Chips in the middle, including bets made on the current street.
    public var pot: Int
    /// Chips the player must add to continue. Zero means checking is allowed.
    public var toCall: Int
    /// Chips the player still has behind.
    public var heroStack: Int
    /// Chips the player has already put in on this street.
    public var heroStreetBet: Int
    /// Smallest and largest allowed raise totals. Nil when raising is not possible.
    public var raiseRange: ClosedRange<Int>?
    public var opponentsInHand: Int
    public var bigBlind: Int

    public init(handID: String, heroCards: [Card], board: [Card], pot: Int, toCall: Int, heroStack: Int,
                heroStreetBet: Int, raiseRange: ClosedRange<Int>?, opponentsInHand: Int, bigBlind: Int) {
        self.handID = handID
        self.heroCards = heroCards
        self.board = board
        self.pot = pot
        self.toCall = toCall
        self.heroStack = heroStack
        self.heroStreetBet = heroStreetBet
        self.raiseRange = raiseRange
        self.opponentsInHand = opponentsInHand
        self.bigBlind = bigBlind
    }

    public var street: Street? { Street(boardCount: board.count) }
    public var canCheck: Bool { toCall == 0 }

    /// Reasons this cannot be a real table. An empty list means the reading makes sense.
    public var problems: [String] {
        var found: [String] = []
        if heroCards.count != 2 { found.append("Expected 2 of your cards, found \(heroCards.count)") }
        if street == nil { found.append("Expected 0, 3, 4 or 5 shared cards, found \(board.count)") }
        if Set(heroCards + board).count != heroCards.count + board.count { found.append("The same card appears twice") }
        if pot < 0 || toCall < 0 || heroStack < 0 || heroStreetBet < 0 { found.append("A chip amount is below zero") }
        if toCall > heroStack { found.append("The call is larger than your chips") }
        if opponentsInHand < 1 { found.append("No opponents found") }
        if let raiseRange, raiseRange.upperBound > heroStack + heroStreetBet { found.append("The largest raise is more than your chips") }
        return found
    }
}
