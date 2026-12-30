import Testing
@testable import PokerKit

private func value(_ text: String) -> HandValue { HandValue([Card](cards: text)!) }

@Suite struct CardTests {
    @Test func readsAndWritesEveryCard() {
        #expect(Set(Card.deck).count == 52)
        for card in Card.deck { #expect(Card(card.description) == card) }
        #expect(Card("1h") == nil)
        #expect(Card("Ahh") == nil)
        #expect([Card](cards: "Ah Ah") == nil)
    }
}

@Suite struct HandValueTests {
    @Test(arguments: [
        ("As Ks Qs Js Ts 2d 3c", HandValue.Category.straightFlush), ("5h 4h 3h 2h Ah Kd Kc", .straightFlush),
        ("9c 9d 9h 9s 2d 3c Ah", .fourOfAKind), ("9c 9d 9h 2s 2d 3c 3h", .fullHouse), ("9c 9d 9h 2s 2d 2c Ah", .fullHouse),
        ("Ah 9h 7h 4h 2h Ks Qs", .flush), ("9c 8d 7h 6s 5d 2c 2h", .straight), ("Ac 2d 3h 4s 5d Kc Qh", .straight),
        ("9c 9d 9h Ks Qd 2c 3h", .threeOfAKind), ("9c 9d 8h 8s Qd 2c 3h", .twoPair), ("9c 9d 8h 7s Qd 2c 3h", .pair),
        ("Ac Jd 9h 7s 5d 3c 2h", .highCard),
    ]) func findsTheCategory(cards: String, expected: HandValue.Category) {
        #expect(value(cards).category == expected)
    }

    @Test func comparesKickersAndTies() {
        #expect(value("As Ad 9h 7s 5d") > value("Ah Ac 8h 7d 5c"))
        #expect(value("6c 5d 4h 3s 2d") > value("Ac 2d 3h 4s 5d"))
        #expect(value("As Kd Qh Js 9d 2c 3c") == value("Ad Kc Qs Jh 9c 2d 3d"))
        #expect(value("Kc Kd Qh Qs Jd Jc 2h") == value("Kh Ks Qd Qc Jh 3c 2s"))
    }

    /// The number of five-card hands in each category is a known fact of the game.
    @Test func matchesTheKnownCountsForAllFiveCardHands() {
        var counts: [HandValue.Category: Int] = [:]
        let deck = Card.deck
        for a in 0..<48 { for b in a + 1..<49 { for c in b + 1..<50 { for d in c + 1..<51 { for e in d + 1..<52 {
            counts[HandValue([deck[a], deck[b], deck[c], deck[d], deck[e]]).category, default: 0] += 1
        } } } } }
        #expect(counts == [.straightFlush: 40, .fourOfAKind: 624, .fullHouse: 3744, .flush: 5108, .straight: 10200,
                           .threeOfAKind: 54912, .twoPair: 123552, .pair: 1098240, .highCard: 1302540])
    }
}

@Suite struct HoldemTableTests {
    @Test func headsUpDealerPostsTheSmallBlindAndActsFirst() throws {
        var table = HoldemTable(names: ["A", "B"], stack: 1000, smallBlind: 5, bigBlind: 10, seed: 1)
        table.startHand()
        #expect(table.actingSeat == table.dealer)
        #expect(table.seats[table.dealer].streetBet == 5)
        try table.act(.call)
        #expect(table.actingSeat != table.dealer)
        try table.act(.check)
        #expect(table.street == .flop)
        #expect(table.actingSeat != table.dealer)
    }

    @Test func rejectsIllegalActions() {
        var table = HoldemTable(names: ["A", "B", "C"], stack: 1000, smallBlind: 5, bigBlind: 10, seed: 1)
        #expect(throws: HoldemTable.Problem.noHandInProgress) { try table.act(.fold) }
        table.startHand()
        #expect(throws: HoldemTable.Problem.illegal("There is a bet to call")) { try table.act(.check) }
        #expect(throws: HoldemTable.Problem.illegal("That raise is not allowed")) { try table.act(.raise(to: 15)) }
        #expect(throws: HoldemTable.Problem.illegal("That raise is not allowed")) { try table.act(.raise(to: 1001)) }
    }

    @Test func aShortAllInDoesNotReopenRaising() throws {
        var table = HoldemTable(names: ["A", "B", "C"], stack: 1000, smallBlind: 5, bigBlind: 10, seed: 3)
        table.setStack(130, seat: 2)
        table.startHand() // Seat 0 deals, 1 is the small blind, 2 the big blind.
        #expect(table.actingSeat == 0)
        try table.act(.raise(to: 100))
        try table.act(.call)
        #expect(table.raiseRange(seat: 2) == 130...130)
        try table.act(.raise(to: 130))
        #expect(table.actingSeat == 0)
        #expect(table.toCall(seat: 0) == 30)
        #expect(table.raiseRange(seat: 0) == nil)
    }

    @Test func sidePotsGoOnlyToPlayersWhoPaidForThem() throws {
        for seed in 0..<200 {
            var table = HoldemTable(names: ["A", "B", "C"], stack: 1000, smallBlind: 5, bigBlind: 10, seed: UInt64(seed))
            table.setStack(100, seat: 0)
            table.setStack(400, seat: 1)
            table.startHand()
            while let seat = table.actingSeat {
                if let range = table.raiseRange(seat: seat) { try table.act(.raise(to: range.upperBound)) }
                else { try table.act(table.toCall(seat: seat) > 0 ? .call : .check) }
            }
            let net = table.result!.net
            #expect(net.reduce(0, +) == 0)
            #expect(net[0] <= 200)          // Seat 0 can win at most 100 from each opponent.
            #expect(net[2] >= -400)         // Nobody could call seat 2 for more than 400.
            #expect(table.seats.reduce(0) { $0 + $1.stack } == 1500)
        }
    }

    @Test func randomGamesNeverLoseOrCreateChips() throws {
        for seed in 0..<300 {
            var choices = SeededGenerator(seed: UInt64(seed) &+ 99)
            let players = 2 + seed % 8
            var table = HoldemTable(names: (0..<players).map { "P\($0)" }, stack: 500, smallBlind: 5, bigBlind: 10, seed: UInt64(seed))
            for _ in 0..<40 {
                guard table.startHand() else { break }
                var steps = 0
                while let seat = table.actingSeat {
                    #expect(table.snapshot(for: seat).problems.isEmpty)
                    var options: [PlayerAction] = table.toCall(seat: seat) > 0 ? [.fold, .call, .call] : [.check, .check]
                    if let range = table.raiseRange(seat: seat) { options.append(.raise(to: Int.random(in: range, using: &choices))) }
                    try table.act(options.randomElement(using: &choices)!)
                    steps += 1
                    try #require(steps < 500)
                }
                #expect(table.result!.net.reduce(0, +) == 0)
                #expect(table.seats.reduce(0) { $0 + $1.stack } == 500 * players)
            }
        }
    }

    @Test func theSameSeedDealsTheSameGame() {
        func cards(_ seed: UInt64) -> [[Card]] {
            var table = HoldemTable(names: ["A", "B", "C"], stack: 1000, smallBlind: 5, bigBlind: 10, seed: seed)
            table.startHand()
            return table.seats.map(\.cards)
        }
        #expect(cards(7) == cards(7))
        #expect(cards(7) != cards(8))
    }
}
