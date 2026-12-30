import Foundation
import PokerKit
import SessionKit
import TableVision

/// Compares what Checkdown reads from the screen with what the Practice Table really dealt.
/// People run it during setup, and it measures accuracy on real devices.
@MainActor public enum ReadingCheck {
    public struct Result: Hashable, Sendable {
        public var pictures = 0
        public var correct = 0
        /// Pictures that were refused. The player waits when this happens.
        public var unreadable = 0
        public var averageMilliseconds = 0
        public var misread: Int { pictures - correct - unreadable }
        public init() {}
    }

    public static func run(on screen: PracticeScreen, pictures: Int, progress: (Result) -> Void = { _ in }) async throws -> Result {
        var result = Result()
        var total = Duration.zero
        let game = screen.game
        try await screen.connect()
        for _ in 0..<pictures {
            while game.screen.turn == nil, !game.screen.canContinue { try await Task.sleep(for: .milliseconds(50)) }
            try await Task.sleep(for: .milliseconds(250)) // Let the page finish drawing.
            let start = ContinuousClock.now
            let reading = try await PracticeTableReader.standard.read(screen.capture())
            total += ContinuousClock.now - start

            result.pictures += 1
            switch reading {
            case .notATable: result.unreadable += 1
            case .table(let table): result.correct += matches(table, game) ? 1 : 0
            }
            result.averageMilliseconds = Int(total / .milliseconds(1)) / result.pictures
            progress(result)

            let turn = game.screen.turn
            let next = turn == nil ? "next" : turn!.toCall > 0 ? "call" : "check"
            game.receive(action: next, amount: 0, step: game.screen.step)
        }
        return result
    }

    static func matches(_ table: TableScreen, _ game: PracticeGame) -> Bool {
        var truth = game.truth
        guard let net = game.table.result?.net[0] else { return table.moment == .myTurn && table.snapshot == truth }
        // Once a hand is over there is nothing left to call or raise, and nobody is left to act.
        truth.raiseRange = nil
        truth.toCall = 0
        truth.opponentsInHand = table.snapshot.opponentsInHand
        return table.moment == .finished(net: net) && table.snapshot == truth
    }
}
