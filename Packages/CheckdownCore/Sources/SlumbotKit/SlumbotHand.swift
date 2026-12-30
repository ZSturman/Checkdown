import Foundation
import PokerKit

/// Rebuilds the betting from Slumbot's text form, for example "b200c/kk/kb300".
/// Position 0 is the big blind and 1 the small blind. Bets are totals for the current street.
struct SlumbotHand: Equatable {
    static let smallBlind = 50
    static let bigBlind = 100
    static let stack = 20_000

    enum Problem: Error, Equatable { case unreadable(String) }

    private(set) var street = Street.preflop
    private(set) var totals = [bigBlind, smallBlind]
    private(set) var streetBets = [bigBlind, smallBlind]
    private(set) var smallestRaise = bigBlind
    /// Who acts next, or nil when the hand is over.
    private(set) var toAct: Int? = 1

    init(action text: String) throws {
        let characters = Array(text)
        var index = 0
        var actionsOnStreet = 0
        var isStreetClosed = false

        func bad(_ reason: String) -> Problem { .unreadable("\(reason) in \"\(text)\"") }

        while index < characters.count {
            let character = characters[index]
            index += 1
            if character == "/" {
                guard isStreetClosed, let next = Street(rawValue: street.rawValue + 1) else { throw bad("Unexpected new street") }
                street = next
                streetBets = [0, 0]
                smallestRaise = Self.bigBlind
                actionsOnStreet = 0
                isStreetClosed = totals.contains(Self.stack) // Nobody can bet after an all-in is called.
                toAct = isStreetClosed ? nil : 0
                continue
            }
            guard let player = toAct, !isStreetClosed else { throw bad("Action after the end of the betting") }
            let other = 1 - player
            switch character {
            case "k":
                guard streetBets[player] == streetBets[other] else { throw bad("Check facing a bet") }
                isStreetClosed = actionsOnStreet > 0
            case "c":
                guard streetBets[player] < streetBets[other] else { throw bad("Call without a bet") }
                put(streetBets[other], player: player)
                // The small blind just calling still leaves the big blind an option.
                isStreetClosed = !(street == .preflop && actionsOnStreet == 0 && totals[player] == Self.bigBlind)
            case "f":
                guard index == characters.count else { throw bad("Action after a fold") }
                toAct = nil
                return
            case "b":
                var digits = ""
                while index < characters.count, characters[index].isASCII, characters[index].isNumber { digits.append(characters[index]); index += 1 }
                guard let amount = Int(digits), amount > streetBets[other],
                      totals[player] - streetBets[player] + amount <= Self.stack else { throw bad("Impossible bet") }
                smallestRaise = max(Self.bigBlind, amount - streetBets[other])
                put(amount, player: player)
            default:
                throw bad("Unknown letter \(character)")
            }
            actionsOnStreet += 1
            toAct = other
        }

        if isStreetClosed {
            if street == .river || totals.contains(Self.stack) { toAct = nil }
            else {
                // Slumbot may leave out the final slash.
                street = Street(rawValue: street.rawValue + 1)!
                streetBets = [0, 0]
                smallestRaise = Self.bigBlind
                toAct = 0
            }
        }
    }

    private mutating func put(_ streetTotal: Int, player: Int) {
        totals[player] += streetTotal - streetBets[player]
        streetBets[player] = streetTotal
    }

    func snapshot(handID: String, position: Int, heroCards: [Card], board: [Card]) -> TableSnapshot {
        let other = 1 - position
        let behind = Self.stack - totals[position]
        let toCall = min(streetBets[other] - streetBets[position], behind)
        let most = streetBets[position] + behind
        let canRaise = totals[other] < Self.stack && most > streetBets[other]
        return TableSnapshot(
            handID: handID, heroCards: heroCards, board: board, pot: totals[0] + totals[1], toCall: max(0, toCall),
            heroStack: behind, heroStreetBet: streetBets[position],
            raiseRange: canRaise ? min(streetBets[other] + smallestRaise, most)...most : nil,
            opponentsInHand: 1, bigBlind: Self.bigBlind)
    }

    static func text(for action: PlayerAction) -> String {
        switch action {
        case .fold: "f"
        case .check: "k"
        case .call: "c"
        case .raise(let total): "b\(total)"
        }
    }
}
