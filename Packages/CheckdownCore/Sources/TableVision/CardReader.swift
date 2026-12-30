import CoreGraphics
import Foundation
import PokerKit

/// The shape of a printed rank or suit, scaled to a fixed grid.
struct Glyph: Codable, Hashable, Sendable {
    static let columns = 20
    static let rows = 24
    /// Darkness of each cell from 0 to 255.
    var cells: [UInt8]
    /// Width divided by height before scaling. It separates shapes such as "10" and "J".
    var aspect: Double

    func similarity(to other: Glyph) -> Double {
        let a = cells.map(Double.init), b = other.cells.map(Double.init)
        let meanA = a.reduce(0, +) / Double(a.count), meanB = b.reduce(0, +) / Double(b.count)
        var product = 0.0, squareA = 0.0, squareB = 0.0
        for index in a.indices {
            let da = a[index] - meanA, db = b[index] - meanB
            product += da * db; squareA += da * da; squareB += db * db
        }
        guard squareA > 0, squareB > 0 else { return 0 }
        let shape = product / (squareA * squareB).squareRoot()
        return shape - min(0.4, abs(log(aspect / other.aspect)) * 0.5)
    }
}

/// Example shapes for one app's cards.
public struct CardArtwork: Codable, Sendable {
    var ranks: [String: Glyph]
    var suits: [String: Glyph]
}

public struct FoundCard: Hashable, Sendable {
    /// In pixels of the original picture, from the top left.
    public var frame: CGRect
    /// Nil when the card is there but cannot be read with confidence.
    public var card: Card?
}

/// Finds white cards and reads the corner rank and the suit. Vision's text recognition is unreliable on single
/// characters and suit symbols, so cards are compared with known artwork instead.
struct CardReader: Sendable {
    let artwork: CardArtwork
    static let minimumScore = 0.80
    static let minimumLead = 0.04

    /// Cards in reading order.
    func cards(in image: CGImage) -> [FoundCard] {
        guard let small = PixelImage(image, maximumWidth: 600) else { return [] }
        let scale = Double(image.width) / Double(small.width)
        return connectedBoxes(width: small.width, height: small.height) { x, y in
            let (r, g, b) = small.rgb(x, y)
            return min(r, g, b) > 205 && max(r, g, b) - min(r, g, b) < 28
        }
        .filter { box in
            let shape = Double(box.width) / Double(box.height)
            return Double(box.width) > Double(small.width) * 0.045 && (0.62...0.82).contains(shape)
                && Double(box.count) > Double(box.width * box.height) * 0.45
        }
        .map { box in
            CGRect(x: Double(box.minX) * scale, y: Double(box.minY) * scale, width: Double(box.width) * scale, height: Double(box.height) * scale)
        }
        .sorted { abs($0.midY - $1.midY) > $0.height / 2 ? $0.midY < $1.midY : $0.midX < $1.midX }
        .map { FoundCard(frame: $0, card: read(image, frame: $0)) }
    }

    private func read(_ image: CGImage, frame: CGRect) -> Card? {
        guard let (rankGlyph, suitGlyph, isRed) = Self.glyphs(image, frame: frame),
              let rank = best(rankGlyph, in: artwork.ranks).flatMap({ Rank(letter: Character($0)) }),
              let suit = best(suitGlyph, in: artwork.suits.filter { Suit(letter: Character($0.key))?.isRed == isRed }).flatMap({ Suit(letter: Character($0)) })
        else { return nil }
        return Card(rank, suit)
    }

    private func best(_ glyph: Glyph, in examples: [String: Glyph]) -> String? {
        let scores = examples.map { ($0.key, glyph.similarity(to: $0.value)) }.sorted { $0.1 > $1.1 }
        guard let first = scores.first, first.1 >= Self.minimumScore, first.1 - (scores.dropFirst().first?.1 ?? 0) >= Self.minimumLead else { return nil }
        return first.0
    }

    /// Cuts out the rank (top left) and the suit (bottom right) of one card.
    static func glyphs(_ image: CGImage, frame: CGRect) -> (rank: Glyph, suit: Glyph, isRed: Bool)? {
        guard let card = PixelImage(image, crop: frame), card.width >= 16, card.height >= 22 else { return nil }
        let w = card.width, h = card.height
        let inset = max(1, w / 25)
        guard let rank = glyph(card, x: inset..<(w * 72 / 100), y: inset..<(h * 47 / 100)),
              let suit = glyph(card, x: (w * 30 / 100)..<(w - inset), y: (h * 52 / 100)..<(h - inset)) else { return nil }
        return (rank.glyph, suit.glyph, suit.red)
    }

    private static func darkness(_ rgb: (r: Int, g: Int, b: Int)) -> Int { 255 - min(rgb.g, rgb.b) }

    private static func glyph(_ image: PixelImage, x columns: Range<Int>, y rows: Range<Int>) -> (glyph: Glyph, red: Bool)? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1, count = 0, redness = 0
        for y in rows { for x in columns {
            let color = image.rgb(x, y)
            guard darkness(color) > 110 else { continue }
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            count += 1
            redness += color.r - max(color.g, color.b)
        } }
        guard count > 8, maxX > minX, maxY > minY else { return nil }
        let width = maxX - minX + 1, height = maxY - minY + 1
        var cells: [UInt8] = []
        cells.reserveCapacity(Glyph.columns * Glyph.rows)
        for row in 0..<Glyph.rows { for column in 0..<Glyph.columns {
            // Average the pixels under each cell so the result does not depend on the size of the picture.
            let x0 = minX + column * width / Glyph.columns, x1 = max(x0 + 1, minX + (column + 1) * width / Glyph.columns)
            let y0 = minY + row * height / Glyph.rows, y1 = max(y0 + 1, minY + (row + 1) * height / Glyph.rows)
            var sum = 0
            for y in y0..<min(y1, image.height) { for x in x0..<min(x1, image.width) { sum += darkness(image.rgb(x, y)) } }
            cells.append(UInt8(min(255, sum / ((y1 - y0) * (x1 - x0)))))
        } }
        return (Glyph(cells: cells, aspect: Double(width) / Double(height)), redness / count > 60)
    }
}

/// Builds the example shapes from pictures of cards whose identity is already known.
public enum CardArtworkBuilder {
    public static func build(from samples: [(image: CGImage, frame: CGRect, card: Card)]) -> CardArtwork {
        var ranks: [String: [Glyph]] = [:], suits: [String: [Glyph]] = [:]
        for sample in samples {
            guard let (rank, suit, _) = CardReader.glyphs(sample.image, frame: sample.frame) else { continue }
            ranks[String(sample.card.rank.letter), default: []].append(rank)
            suits[String(sample.card.suit.letter), default: []].append(suit)
        }
        return CardArtwork(ranks: ranks.mapValues(average), suits: suits.mapValues(average))
    }

    /// The frames of all cards in a picture, whether or not they can be read.
    public static func frames(in image: CGImage) -> [CGRect] {
        CardReader(artwork: CardArtwork(ranks: [:], suits: [:])).cards(in: image).map(\.frame)
    }

    private static func average(_ glyphs: [Glyph]) -> Glyph {
        let cells = (0..<Glyph.columns * Glyph.rows).map { index in
            UInt8(glyphs.reduce(0) { $0 + Int($1.cells[index]) } / glyphs.count)
        }
        return Glyph(cells: cells, aspect: glyphs.reduce(0) { $0 + $1.aspect } / Double(glyphs.count))
    }
}
