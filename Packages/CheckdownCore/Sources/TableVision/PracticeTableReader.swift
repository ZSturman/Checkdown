import CoreGraphics
import Foundation
import PokerKit

/// Reads Checkdown's Practice Table from a picture, whether it comes from the app itself or from iPhone Mirroring.
public struct PracticeTableReader: TableReader {
    private let cards: CardReader
    private let buyIn: Int

    public init(artwork: CardArtwork, buyIn: Int) {
        cards = CardReader(artwork: artwork)
        self.buyIn = buyIn
    }

    /// The same picture always gives the same result, so a label that Vision garbles is tried again at other sizes.
    public func read(_ image: CGImage) async throws -> ScreenReading {
        let found = cards.cards(in: image)
        var firstReason: String?
        for width in [image.width, 1000, 760] where firstReason == nil || width < image.width {
            guard let picture = PixelImage.scaled(image, width: width) else { continue }
            switch read(try TextReader(picture), cards: found, height: Double(image.height)) {
            case .table(let screen): return .table(screen)
            case .notATable(let reason): firstReason = firstReason ?? reason
            }
        }
        return .notATable(firstReason ?? "The picture is empty")
    }

    private func read(_ text: TextReader, cards found: [FoundCard], height: Double) -> ScreenReading {
        // Both labels must be visible. This is how the reader knows it is looking at the right table.
        guard let title = text.first("PRACTICE TABLE"), let money = text.first("PLAY MONEY"), abs(title.center.y - money.center.y) < 0.03 else {
            return .notATable("The Practice Table is not on the screen")
        }
        guard let hand = text.first("Hand \(TextReader.number)")?.numbers.first, let blinds = text.first(#"Blinds (\d+)\s*/\s*(\d+)"#)?.numbers, blinds.count == 2 else {
            return .notATable("The hand number or blinds are not readable")
        }
        guard let potLabel = text.first("\\bPot \(TextReader.number)"), let pot = potLabel.numbers.first, let mine = text.first("Your cards"), potLabel.center.y < mine.frame.maxY else {
            return .notATable("The pot or your cards are not readable")
        }

        let board = found.filter { $0.frame.midY / height > potLabel.center.y && $0.frame.maxY / height < mine.center.y }
        let boardBottom = board.map { $0.frame.maxY / height }.max() ?? potLabel.frame.maxY
        let hero = found.filter { $0.frame.midY / height > boardBottom && $0.frame.minY / height < mine.frame.maxY + 0.12 && $0.frame.maxY / height > mine.center.y }
        guard hero.count == 2, (hero + board).allSatisfy({ $0.card != nil }) else { return .notATable("A card is not readable") }

        let chipLabels = text.matches("Chips \(TextReader.number)")
        guard let chips = chipLabels.last(where: { $0.center.y > mine.frame.minY })?.numbers.first,
              let bet = text.matches("\\bBet \(TextReader.number)").last(where: { $0.center.y > mine.frame.minY })?.numbers.first else {
            return .notATable("Your chips are not readable")
        }
        let opponents = chipLabels.filter { $0.center.y < potLabel.frame.minY }
        let states = text.matches("Folded|In hand|Small blind|Big blind|Check|Call [0-9]|Bet [0-9]|Raise [0-9]|All-in|Won [0-9]")
        var opponentsInHand = 0
        for opponent in opponents {
            // Every player box has a line of text under the chips. If it is missing, part of the box was not read.
            guard let state = states.first(where: { $0.center.y > opponent.center.y && $0.center.y - opponent.center.y < 0.07 && abs($0.center.x - opponent.center.x) < 0.16 }) else {
                return .notATable("A player is not readable")
            }
            if state.text != "Folded" { opponentsInHand += 1 }
        }

        let fold = text.matches(#"\bFold\b"#).first { $0.center.y > mine.center.y }
        let check = text.matches(#"\bCheck\b"#).first { $0.center.y > mine.center.y }
        let call = text.matches("\\bCall \(TextReader.number)").first { $0.center.y > mine.center.y }
        let raise = text.matches("Raise to \(TextReader.number)").first { $0.center.y > mine.center.y }
        let sizes = text.matches("\\b(?:Min|Half|Full|Max) \(TextReader.number)").filter { $0.center.y > mine.center.y }
        let next = text.matches("Next hand").first { $0.center.y > mine.center.y }
        let status = text.first("Your turn|Waiting for [A-Za-z]+|You (?:won|lost) \(TextReader.number)|You broke even")

        let amounts = sizes.compactMap(\.numbers.first)
        var screen = TableScreen(
            handID: "practice-\(hand)", moment: .waiting,
            snapshot: TableSnapshot(
                handID: "practice-\(hand)", heroCards: hero.compactMap(\.card), board: board.compactMap(\.card), pot: pot,
                toCall: call?.numbers.first ?? 0, heroStack: chips, heroStreetBet: bet,
                raiseRange: amounts.min().flatMap { low in amounts.max().map { low...$0 } },
                opponentsInHand: opponentsInHand, bigBlind: blinds[1]),
            status: status?.text ?? "Waiting")

        if let next {
            guard let status, let net = Self.net(status) else { return .notATable("The result is not readable") }
            screen.moment = .finished(net: net)
            screen.nextHandButton = next.center
        } else if fold != nil || check != nil || call != nil || raise != nil || !sizes.isEmpty || status?.text == "Your turn" {
            guard let fold, let middle = check ?? call else { return .notATable("The buttons are not readable") }
            // A raise button without readable sizes, or the reverse, means part of the screen was missed.
            guard (raise == nil) == sizes.isEmpty else { return .notATable("The raise buttons are not readable") }
            screen.moment = .myTurn
            screen.foldButton = fold.center
            screen.checkOrCallButton = middle.center
            screen.raiseButton = raise?.center
            screen.raiseAmount = raise?.numbers.first
            screen.raiseSizes = sizes.compactMap { size in size.numbers.first.map { .init(amount: $0, position: size.center) } }
            if let range = screen.snapshot.raiseRange {
                guard range.upperBound == chips + bet, sizes.contains(where: { $0.text.hasPrefix("Min") }), screen.raiseSizes.contains(where: { $0.amount == screen.raiseAmount }) else {
                    return .notATable("The raise sizes do not add up")
                }
            }
        }
        // Everyone buys in for the same amount, so all chips together are a round number. This catches a misread digit anywhere.
        let total = opponents.reduce(chips) { $0 + ($1.numbers.first ?? 0) } + (next == nil ? pot : 0)
        guard total.isMultiple(of: buyIn), total >= buyIn * (opponents.count + 1) else { return .notATable("The chips do not add up") }
        return .table(screen)
    }

    private static func net(_ status: TextReader.Match) -> Int? {
        if status.text.contains("won") { return status.numbers.first }
        if status.text.contains("lost") { return status.numbers.first.map { -$0 } }
        return status.text.contains("broke even") ? 0 : nil
    }
}
