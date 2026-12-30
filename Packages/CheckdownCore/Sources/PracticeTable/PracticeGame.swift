import Foundation
import Observation
import DecisionKit
import PokerKit

/// Runs the Practice Table: deals, plays the computer opponents, and waits for the player in seat 0.
@MainActor @Observable public final class PracticeGame {
    public struct Settings: Hashable, Codable, Sendable {
        public var opponents = 3
        /// The same number always gives the same cards.
        public var seed: UInt64 = 1
        public init(opponents: Int = 3, seed: UInt64 = 1) {
            self.opponents = opponents
            self.seed = seed
        }
    }

    /// What the page draws. Opponents' cards are included only when they have been turned over.
    struct Screen: Encodable, Equatable {
        struct Player: Encodable, Equatable {
            var name: String, chips: Int, last: String, folded: Bool, acting: Bool, dealer: Bool, cards: [Card]
        }
        struct Size: Encodable, Equatable { var label: String, amount: Int }
        struct Turn: Encodable, Equatable { var toCall: Int, sizes: [Size] }
        var step: Int, hand: Int, smallBlind: Int, bigBlind: Int, pot: Int, chips: Int, bet: Int
        var board: [Card], cards: [Card], players: [Player], status: String, turn: Turn?, canContinue: Bool
    }

    nonisolated static let startingStack = 1000
    private(set) var screen: Screen
    public private(set) var settings: Settings
    /// How long each opponent appears to think, in seconds.
    @ObservationIgnored public var opponentDelay = 0.6

    @ObservationIgnored private(set) var table: HoldemTable
    @ObservationIgnored private var engines: [EquityEngine] = []
    @ObservationIgnored private var step = 0
    @ObservationIgnored private var opponentTask: Task<Void, Never>?

    public init(settings: Settings = .init()) {
        self.settings = settings
        table = Self.makeTable(settings)
        screen = Screen(step: 0, hand: 0, smallBlind: 5, bigBlind: 10, pot: 0, chips: 0, bet: 0, board: [], cards: [], players: [], status: "", turn: nil, canContinue: false)
        reset(settings)
    }

    private static func makeTable(_ settings: Settings) -> HoldemTable {
        let names = ["You", "Ava", "Ben", "Cleo", "Dan", "Eve"].prefix(min(max(settings.opponents, 1), 5) + 1)
        return HoldemTable(names: Array(names), stack: startingStack, smallBlind: 5, bigBlind: 10, seed: settings.seed)
    }

    public func reset(_ settings: Settings) {
        opponentTask?.cancel()
        self.settings = settings
        table = Self.makeTable(settings)
        engines = table.seats.indices.map { EquityEngine(style: PlayStyle.allCases[$0 % PlayStyle.allCases.count], trials: 300) }
        dealNext()
    }

    /// The true situation, used only to measure how accurately the screen was read.
    var truth: TableSnapshot {
        var snapshot = table.snapshot(for: 0)
        snapshot.handID = "practice-\(table.handNumber)"
        return snapshot
    }

    func receive(action: String, amount: Int, step: Int) {
        guard step == self.step else { return } // A press meant for an older picture of the table.
        switch action {
        case "next": if table.result != nil { dealNext() }
        case "fold": play(.fold)
        case "check": play(.check)
        case "call": play(.call)
        case "raise": play(.raise(to: amount))
        default: break
        }
    }

    private func dealNext() {
        for seat in table.seats.indices where table.seats[seat].stack == 0 { table.setStack(Self.startingStack, seat: seat) }
        table.startHand()
        continueHand()
    }

    private func play(_ action: PlayerAction) {
        guard table.actingSeat == 0 else { return }
        do { try table.act(action) } catch { return publish() }
        continueHand()
    }

    private func continueHand() {
        publish()
        guard let seat = table.actingSeat, seat != 0 else { return }
        opponentTask?.cancel()
        opponentTask = Task { [weak self, opponentDelay] in
            if opponentDelay > 0 { try? await Task.sleep(for: .seconds(opponentDelay)) }
            guard let self, !Task.isCancelled, table.actingSeat == seat else { return }
            let decision = await engines[seat].decide(table.snapshot(for: seat))
            guard !Task.isCancelled, table.actingSeat == seat else { return }
            do { try table.act(decision.action) } catch { try? table.act(table.toCall(seat: seat) > 0 ? .fold : .check) }
            continueHand()
        }
    }

    private func publish() {
        step += 1
        let me = table.seats[0]
        let acting = table.actingSeat
        var status = acting.map { $0 == 0 ? "Your turn" : "Waiting for \(table.seats[$0].name)" } ?? ""
        if let net = table.result?.net[0] { status = net > 0 ? "You won \(net)" : net < 0 ? "You lost \(-net)" : "You broke even" }
        screen = Screen(
            step: step, hand: table.handNumber, smallBlind: table.smallBlind, bigBlind: table.bigBlind,
            pot: table.pot, chips: me.stack, bet: me.streetBet, board: table.board, cards: me.cards,
            players: table.seats.indices.dropFirst().map { index in
                let seat = table.seats[index]
                return .init(name: seat.name, chips: seat.stack, last: table.result?.winners.first { $0.seat == index }.map { "Won \($0.amount)" } ?? seat.lastAction ?? "",
                             folded: seat.folded, acting: acting == index, dealer: table.dealer == index, cards: table.result?.shown[index] ?? [])
            },
            status: status, turn: acting == 0 ? turn : nil, canContinue: table.result != nil)
    }

    private var turn: Screen.Turn {
        let toCall = table.toCall(seat: 0)
        guard let range = table.raiseRange(seat: 0) else { return .init(toCall: toCall, sizes: []) }
        let me = table.seats[0]
        let base = me.streetBet + toCall
        let potAfterCall = table.pot + toCall
        var sizes: [Screen.Size] = []
        for (label, amount) in [("Min", range.lowerBound), ("Half", base + potAfterCall / 2), ("Full", base + potAfterCall), ("Max", range.upperBound)] {
            let legal = min(max(amount, range.lowerBound), range.upperBound)
            if !sizes.contains(where: { $0.amount == legal }) { sizes.append(.init(label: label, amount: legal)) }
        }
        return .init(toCall: toCall, sizes: sizes)
    }
}
