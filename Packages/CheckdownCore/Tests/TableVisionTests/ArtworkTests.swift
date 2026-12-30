import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PracticeTable
@testable import TableVision
import PokerKit
import SessionKit

@MainActor func makeScreen(opponents: Int = 3, seed: UInt64 = 1, size: CGSize = CGSize(width: 402, height: 700)) async throws -> PracticeScreen {
    let game = PracticeGame(settings: .init(opponents: opponents, seed: seed))
    game.opponentDelay = 0
    let screen = PracticeScreen(game: game)
    // An iPhone draws three pixels for every point. This gives the same detail on a Mac.
    screen.webView.pageZoom = 3
    screen.webView.frame.size = CGSize(width: size.width * 3, height: size.height * 3)
    try await screen.connect()
    return screen
}

func save(_ image: CGImage, to path: String) {
    let target = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(target, image, nil)
    CGImageDestinationFinalize(target)
}

/// Rebuilds cards.json from the page itself. Run it after changing how cards look:
/// CHECKDOWN_BUILD_ARTWORK=1 Tools/test-core.sh --filter ArtworkBuilder
@MainActor @Suite(.enabled(if: ProcessInfo.processInfo.environment["CHECKDOWN_BUILD_ARTWORK"] != nil)) struct ArtworkBuilder {
    @Test func buildCards() async throws {
        let screen = try await makeScreen()
        while screen.game.screen.turn == nil { try await Task.sleep(for: .milliseconds(50)) } // Then the game stops drawing.
        try await Task.sleep(for: .milliseconds(300))
        var samples: [(image: CGImage, frame: CGRect, card: Card)] = []
        for start in stride(from: 0, to: 52, by: 5) {
            let cards = (0..<5).map { Card.deck[(start + $0) % 52] }
            let codes = cards.map { "\"\($0)\"" }.joined(separator: ",")
            _ = try await screen.webView.callAsyncJavaScript(
                "render({step:1,hand:1,smallBlind:5,bigBlind:10,pot:0,chips:0,bet:0,board:[\(codes)],cards:[],players:[],status:'',turn:null,canContinue:false})",
                arguments: [:], in: nil, contentWorld: .page)
            try await Task.sleep(for: .milliseconds(200))
            let image = try await screen.capture()
            let frames = CardArtworkBuilder.frames(in: image)
            if frames.count != 5 || start == 0 { save(image, to: NSTemporaryDirectory() + "checkdown-artwork.png") }
            try #require(frames.count == 5, "Found \(frames.count) cards for \(cards.display): \(frames)")
            samples += zip(frames, cards).map { (image, $0, $1) }
        }
        let artwork = CardArtworkBuilder.build(from: samples)
        #expect(artwork.ranks.count == 13 && artwork.suits.count == 4)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let file = URL(fileURLWithPath: #filePath).appending(path: "../../../Sources/PracticeTable/Resources/cards.json").standardized
        try encoder.encode(artwork).write(to: file)
        print("MEASURED artwork saved \(file.path)")
    }
}
