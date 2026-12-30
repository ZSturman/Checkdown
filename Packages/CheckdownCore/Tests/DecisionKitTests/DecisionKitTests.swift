import Testing
@testable import DecisionKit
import PokerKit

func table(_ hero: String, board: String = "", pot: Int = 30, toCall: Int = 0, stack: Int = 1000, streetBet: Int = 0,
           raise: ClosedRange<Int>? = 20...1000, opponents: Int = 1) -> TableSnapshot {
    TableSnapshot(handID: "t", heroCards: [Card](cards: hero)!, board: [Card](cards: board)!, pot: pot, toCall: toCall,
                  heroStack: stack, heroStreetBet: streetBet, raiseRange: raise, opponentsInHand: opponents, bigBlind: 10)
}

@Suite struct EquityTests {
    /// Published all-in odds against one random hand.
    @Test(arguments: [("As Ah", 0.852), ("Ks Kh", 0.824), ("As Ks", 0.670), ("7c 2d", 0.346), ("2c 2d", 0.503)])
    func matchesPublishedOdds(hand: String, expected: Double) {
        let equity = EquityEngine.equity(hero: [Card](cards: hand)!, board: [], opponents: 1, trials: 20_000)
        #expect(abs(equity - expected) < 0.015)
    }

    @Test func knowsAnUnbeatableHand() {
        #expect(EquityEngine.equity(hero: [Card](cards: "As Ks")!, board: [Card](cards: "Qs Js Ts 2d 3c")!, opponents: 3, trials: 500) == 1)
    }

    @Test func givesTheSameAnswerEachTime() async {
        let spot = table("Jh Th", board: "9h 8c 2d", pot: 120, toCall: 60)
        #expect(await EquityEngine().decide(spot) == EquityEngine().decide(spot))
    }
}

@Suite struct EquityEngineTests {
    @Test func foldsWeakHandsToLargeBets() async {
        #expect(await EquityEngine().decide(table("7c 2d", board: "As Kd Qh", pot: 200, toCall: 200)).action == .fold)
    }

    @Test func raisesStrongHands() async {
        guard case .raise = await EquityEngine().decide(table("As Ah", pot: 40, toCall: 20)).action else { Issue.record("Expected a raise"); return }
    }

    @Test func neverFoldsWhenCheckingIsFree() async {
        for style in PlayStyle.allCases {
            #expect(await EquityEngine(style: style).decide(table("7c 2d", board: "As Kd Qh")).action != .fold)
        }
    }

    @Test func callsInsteadOfRaisingWhenRaisingIsClosed() async {
        #expect(await EquityEngine().decide(table("As Ah", pot: 500, toCall: 100, raise: nil)).action == .call)
    }

    /// Every choice must be legal, and over many hands the engine should beat players who act at random.
    @Test func playsLegallyAndBeatsRandomPlayers() async throws {
        let engine = EquityEngine(trials: 200)
        var choices = SeededGenerator(seed: 5)
        var net = 0
        for seed in 0..<6 {
            var game = HoldemTable(names: ["Hero", "A", "B"], stack: 1000, smallBlind: 5, bigBlind: 10, seed: UInt64(seed))
            for _ in 0..<100 {
                for seat in 0..<3 { game.setStack(1000, seat: seat) }
                game.startHand()
                while let seat = game.actingSeat {
                    if seat == 0 { try game.act(await engine.decide(game.snapshot(for: 0)).action); continue }
                    var options: [PlayerAction] = game.toCall(seat: seat) > 0 ? [.fold, .call, .call] : [.check]
                    if let range = game.raiseRange(seat: seat) { options.append(.raise(to: Int.random(in: range, using: &choices))) }
                    try game.act(options.randomElement(using: &choices)!)
                }
                net += game.result!.net[0]
            }
        }
        #expect(net > 0)
    }
}
