import Foundation
import PokerKit

public struct Decision: Hashable, Codable, Sendable {
    public var action: PlayerAction
    /// Estimated share of the pot this hand wins, from 0 to 1, when the engine works it out.
    public var equity: Double?
    /// One plain sentence for the activity log.
    public var reason: String

    public init(action: PlayerAction, equity: Double? = nil, reason: String) {
        self.action = action
        self.equity = equity
        self.reason = reason
    }
}

/// Chooses an action from what the player can see. It knows nothing about screens, apps or services.
public protocol DecisionEngine: Sendable {
    func decide(_ table: TableSnapshot) async -> Decision
}

public enum PlayStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case cautious, balanced, bold

    public var id: String { rawValue }
    public var name: String { rawValue.capitalized }
    public var summary: String {
        switch self {
        case .cautious: "Folds more and bets only strong hands."
        case .balanced: "A steady mix. Best for most sessions."
        case .bold: "Bets more often and calls more bets."
        }
    }

    /// How much better than break-even a call must be.
    var callMargin: Double { self == .cautious ? 0.08 : self == .balanced ? 0.04 : 0.01 }
    /// How far above an even share of the pot a hand must be before betting.
    var betEdge: Double { self == .cautious ? 1.45 : self == .balanced ? 1.3 : 1.15 }
    var potFraction: Double { self == .cautious ? 0.5 : self == .balanced ? 0.66 : 0.8 }
}

/// Always checks or calls. Useful for testing a connection.
public struct CheckCallEngine: DecisionEngine {
    public init() {}
    public func decide(_ table: TableSnapshot) async -> Decision {
        Decision(action: table.canCheck ? .check : .call, reason: "Test player: always checks or calls.")
    }
}

/// Deals out the unknown cards many times to estimate the chance of winning, then compares it with the price of the call.
public struct EquityEngine: DecisionEngine {
    public var style: PlayStyle
    public var trials: Int

    public init(style: PlayStyle = .balanced, trials: Int = 1500) {
        self.style = style
        self.trials = trials
    }

    public func decide(_ table: TableSnapshot) async -> Decision { choose(table) }

    func choose(_ table: TableSnapshot) -> Decision {
        let equity = Self.equity(hero: table.heroCards, board: table.board, opponents: table.opponentsInHand, trials: trials)
        let evenShare = 1 / Double(table.opponentsInHand + 1)
        let betThreshold = min(0.85, evenShare * style.betEdge)
        let chance = Self.percent(equity)

        if table.canCheck {
            if equity >= betThreshold, let raise = raise(table) {
                return Decision(action: raise, equity: equity, reason: "About \(chance) to win, so it bets.")
            }
            return Decision(action: .check, equity: equity, reason: "About \(chance) to win and checking is free.")
        }

        let price = Double(table.toCall) / Double(table.pot + table.toCall)
        // The estimate assumes the opponent could hold anything, but a bet suggests a good hand.
        // The larger the bet, and the more of the stack at risk, the better the hand must be.
        let pressure = min(0.2, 0.2 * Double(table.toCall) / Double(max(1, table.pot)))
        let needed = price + style.callMargin + pressure
        if let raise = raise(table), case .raise(let total) = raise,
           equity >= max(betThreshold + 0.12, needed + 0.1) + 0.3 * Double(total) / Double(table.heroStack + table.heroStreetBet) {
            return Decision(action: raise, equity: equity, reason: "About \(chance) to win, so it raises.")
        }
        if equity >= needed {
            return Decision(action: .call, equity: equity, reason: "About \(chance) to win, and calling needs \(Self.percent(needed)).")
        }
        return Decision(action: .fold, equity: equity, reason: "About \(chance) to win, but calling needs \(Self.percent(needed)).")
    }

    private func raise(_ table: TableSnapshot) -> PlayerAction? {
        guard let range = table.raiseRange else { return nil }
        let bet = Double(table.pot + table.toCall) * style.potFraction
        let target = table.heroStreetBet + table.toCall + Int(bet.rounded())
        let rounded = Int((Double(target) / Double(max(1, table.bigBlind / 2))).rounded()) * max(1, table.bigBlind / 2)
        return .raise(to: min(max(rounded, range.lowerBound), range.upperBound))
    }

    private static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    /// The same cards always give the same estimate, so a session can be replayed exactly.
    public static func equity(hero: [Card], board: [Card], opponents: Int, trials: Int) -> Double {
        let known = Set(hero + board)
        var deck = Card.deck.filter { !known.contains($0) }
        let seed = (hero + board).reduce(UInt64(opponents)) { $0 &* 53 &+ UInt64($1.rank.rawValue * 4 + $1.suit.rawValue) }
        var generator = SeededGenerator(seed: seed)
        let missing = 5 - board.count
        let needed = missing + opponents * 2
        var share = 0.0
        for _ in 0..<trials {
            for index in 0..<needed { deck.swapAt(index, Int.random(in: index..<deck.count, using: &generator)) }
            let fullBoard = board + deck[0..<missing]
            let mine = HandValue(hero + fullBoard)
            var ties = 1
            var isBeaten = false
            for opponent in 0..<opponents {
                let start = missing + opponent * 2
                let theirs = HandValue([deck[start], deck[start + 1]] + fullBoard)
                if theirs > mine { isBeaten = true; break }
                if theirs == mine { ties += 1 }
            }
            if !isBeaten { share += 1 / Double(ties) }
        }
        return share / Double(trials)
    }
}
