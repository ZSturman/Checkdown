import Foundation

public struct HandResult: Hashable, Codable, Sendable {
    public struct Winner: Hashable, Codable, Sendable {
        public var seat: Int
        public var amount: Int
        /// "Two pair", or nil when everyone else folded.
        public var hand: String?
    }
    public var handID: String
    public var winners: [Winner]
    /// Chips won or lost by each seat in this hand.
    public var net: [Int]
    public var board: [Card]
    /// Cards turned over at the end, by seat.
    public var shown: [Int: [Card]]
}

/// A no-limit Texas hold'em table. The same seed and the same actions always give the same game.
public struct HoldemTable: Sendable {
    public struct Seat: Hashable, Sendable {
        public var name: String
        public var stack: Int
        public var cards: [Card] = []
        /// Chips put in on this street, and in the whole hand.
        public var streetBet = 0
        public var totalBet = 0
        public var folded = true
        public var lastAction: String?

        public var isAllIn: Bool { !folded && stack == 0 }
    }

    public enum Problem: Error, Equatable {
        case noHandInProgress
        case illegal(String)
    }

    public let smallBlind: Int
    public let bigBlind: Int
    public private(set) var seats: [Seat]
    public private(set) var dealer: Int
    public private(set) var board: [Card] = []
    public private(set) var street: Street = .preflop
    public private(set) var actingSeat: Int?
    public private(set) var handNumber = 0
    public private(set) var result: HandResult?

    private let seed: UInt64
    private var generator: SeededGenerator
    private var deck: [Card] = []
    private var currentBet = 0
    private var minimumRaise = 0
    private var waitingFor: Set<Int> = []
    /// Seats that have acted since the last full raise. They may call a short all-in but not raise again.
    private var actedSinceFullRaise: Set<Int> = []

    public init(names: [String], stack: Int, smallBlind: Int, bigBlind: Int, seed: UInt64) {
        precondition(names.count >= 2 && names.count <= 10, "A table needs two to ten players")
        seats = names.map { Seat(name: $0, stack: stack) }
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.seed = seed
        generator = SeededGenerator(seed: seed)
        dealer = names.count - 1
    }

    public var handID: String { "\(seed)-\(handNumber)" }
    public var pot: Int { seats.reduce(0) { $0 + $1.totalBet } }
    public var isHandRunning: Bool { actingSeat != nil }
    public var playersWithChips: Int { seats.count { $0.stack > 0 } }

    /// Tops a seat back up between hands.
    public mutating func setStack(_ stack: Int, seat: Int) {
        precondition(!isHandRunning, "Chips can only change between hands")
        seats[seat].stack = stack
    }

    /// Deals the next hand. Returns false when fewer than two players have chips.
    @discardableResult
    public mutating func startHand() -> Bool {
        guard !isHandRunning, playersWithChips >= 2 else { return false }
        handNumber += 1
        result = nil
        board = []
        street = .preflop
        for index in seats.indices {
            seats[index].cards = []
            seats[index].streetBet = 0
            seats[index].totalBet = 0
            seats[index].lastAction = nil
            seats[index].folded = seats[index].stack == 0
        }
        dealer = nextSeat(after: dealer) { !$0.folded }!
        deck = Card.deck.shuffled(using: &generator)
        for _ in 0..<2 {
            for seat in order(from: dealer) where !seats[seat].folded { seats[seat].cards.append(deck.removeLast()) }
        }

        let isHeadsUp = seats.count { !$0.folded } == 2
        let small = isHeadsUp ? dealer : nextSeat(after: dealer) { !$0.folded }!
        let big = nextSeat(after: small) { !$0.folded }!
        put(smallBlind, seat: small)
        put(bigBlind, seat: big)
        seats[small].lastAction = "Small blind"
        seats[big].lastAction = "Big blind"
        currentBet = bigBlind
        minimumRaise = bigBlind
        actedSinceFullRaise = []
        waitingFor = Set(seats.indices.filter { !seats[$0].folded && seats[$0].stack > 0 })
        actingSeat = big
        advance()
        return true
    }

    public func toCall(seat: Int) -> Int { min(max(0, currentBet - seats[seat].streetBet), seats[seat].stack) }

    public func raiseRange(seat: Int) -> ClosedRange<Int>? {
        let player = seats[seat]
        let most = player.streetBet + player.stack
        guard most > currentBet, !actedSinceFullRaise.contains(seat),
              seats.indices.contains(where: { $0 != seat && !seats[$0].folded && seats[$0].stack > 0 }) else { return nil }
        return min(currentBet + minimumRaise, most)...most
    }

    public mutating func act(_ action: PlayerAction) throws {
        guard let seat = actingSeat else { throw Problem.noHandInProgress }
        switch action {
        case .fold:
            seats[seat].folded = true
            seats[seat].lastAction = "Fold"
        case .check:
            guard toCall(seat: seat) == 0 else { throw Problem.illegal("There is a bet to call") }
            seats[seat].lastAction = "Check"
        case .call:
            let amount = toCall(seat: seat)
            guard amount > 0 else { throw Problem.illegal("There is nothing to call") }
            put(amount, seat: seat)
            seats[seat].lastAction = seats[seat].isAllIn ? "All-in \(seats[seat].streetBet)" : "Call \(amount)"
        case .raise(let total):
            guard let range = raiseRange(seat: seat), range.contains(total) else { throw Problem.illegal("That raise is not allowed") }
            let increase = total - currentBet
            let isOpening = currentBet == 0
            put(total - seats[seat].streetBet, seat: seat)
            currentBet = total
            waitingFor = Set(seats.indices.filter { $0 != seat && !seats[$0].folded && seats[$0].stack > 0 })
            if increase >= minimumRaise {
                minimumRaise = increase
                actedSinceFullRaise = []
            }
            seats[seat].lastAction = seats[seat].isAllIn ? "All-in \(total)" : "\(isOpening ? "Bet" : "Raise") \(total)"
        }
        actedSinceFullRaise.insert(seat)
        waitingFor.remove(seat)
        advance()
    }

    /// What the player in this seat can see right now.
    public func snapshot(for seat: Int) -> TableSnapshot {
        TableSnapshot(
            handID: handID, heroCards: seats[seat].cards, board: board, pot: pot, toCall: toCall(seat: seat),
            heroStack: seats[seat].stack, heroStreetBet: seats[seat].streetBet, raiseRange: raiseRange(seat: seat),
            opponentsInHand: seats.indices.count { $0 != seat && !seats[$0].folded }, bigBlind: bigBlind)
    }

    // MARK: - Running the hand

    private mutating func advance() {
        while true {
            let remaining = seats.indices.filter { !seats[$0].folded }
            if remaining.count == 1 { finish(showdown: false); return }

            // Someone who has already matched the bet has no decision once everyone else is all-in.
            if waitingFor.count == 1, let last = waitingFor.first, toCall(seat: last) == 0,
               !remaining.contains(where: { $0 != last && seats[$0].stack > 0 }) {
                waitingFor = []
            }
            if !waitingFor.isEmpty {
                actingSeat = nextSeat(after: actingSeat!) { _ in true }
                while !waitingFor.contains(actingSeat!) { actingSeat = nextSeat(after: actingSeat!) { _ in true } }
                return
            }
            guard let next = Street(rawValue: street.rawValue + 1) else { finish(showdown: true); return }
            street = next
            while board.count < next.boardCount { board.append(deck.removeLast()) }
            for index in seats.indices { seats[index].streetBet = 0 }
            currentBet = 0
            minimumRaise = bigBlind
            actedSinceFullRaise = []
            waitingFor = Set(seats.indices.filter { !seats[$0].folded && seats[$0].stack > 0 })
            actingSeat = dealer
        }
    }

    private mutating func finish(showdown: Bool) {
        let contributions = seats.map(\.totalBet)
        let live = seats.indices.filter { !seats[$0].folded }
        let values = showdown ? Dictionary(uniqueKeysWithValues: live.map { ($0, HandValue(seats[$0].cards + board)) }) : [:]
        var won = Array(repeating: 0, count: seats.count)
        var paid = 0
        for level in Set(live.map { contributions[$0] }).sorted() {
            let layer = contributions.reduce(0) { $0 + min($1, level) - min($1, paid) }
            paid = level
            let eligible = live.filter { contributions[$0] >= level }
            let best = eligible.compactMap { values[$0] }.max()
            let winners = order(from: dealer).filter { eligible.contains($0) && (best == nil || values[$0] == best) }
            for (index, seat) in winners.enumerated() {
                won[seat] += layer / winners.count + (index < layer % winners.count ? 1 : 0)
            }
        }
        // Chips a folded player put in above the largest live contribution belong to the last layer.
        let leftover = contributions.reduce(0) { $0 + max(0, $1 - paid) }
        if leftover > 0, let top = live.max(by: { contributions[$0] < contributions[$1] }) { won[top] += leftover }

        for seat in seats.indices { seats[seat].stack += won[seat] }
        result = HandResult(
            handID: handID,
            winners: seats.indices.filter { won[$0] > 0 }.map { .init(seat: $0, amount: won[$0], hand: values[$0]?.category.name) },
            net: seats.indices.map { won[$0] - contributions[$0] },
            board: board,
            shown: showdown ? Dictionary(uniqueKeysWithValues: live.map { ($0, seats[$0].cards) }) : [:])
        actingSeat = nil
    }

    private mutating func put(_ amount: Int, seat: Int) {
        let chips = min(amount, seats[seat].stack)
        seats[seat].stack -= chips
        seats[seat].streetBet += chips
        seats[seat].totalBet += chips
    }

    /// Every seat once, starting to the left of the given one.
    private func order(from seat: Int) -> [Int] { (1...seats.count).map { (seat + $0) % seats.count } }

    private func nextSeat(after seat: Int, where matches: (Seat) -> Bool) -> Int? {
        order(from: seat).first { matches(seats[$0]) }
    }
}
