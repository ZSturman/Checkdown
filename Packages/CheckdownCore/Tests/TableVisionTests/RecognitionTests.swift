import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Testing
@testable import PracticeTable
@testable import TableVision
import DecisionKit
import PokerKit
import SessionKit

@MainActor func waitUntil(_ seconds: Double = 10, _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(seconds)
    while !condition() {
        try #require(ContinuousClock.now < deadline, "Timed out")
        try await Task.sleep(for: .milliseconds(20))
    }
}

func resized(_ image: CGImage, width: Int) -> CGImage {
    let height = image.height * width / image.width
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

/// Compresses the picture the way a video link would.
func compressed(_ image: CGImage, quality: Double) -> CGImage {
    let data = NSMutableData()
    let target = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    CGImageDestinationFinalize(target)
    return CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(data, nil)!, 0, nil)!
}

@MainActor @Suite(.serialized) struct RecognitionTests {
    /// Compares everything read from the picture with what the game knows, over many different situations.
    @Test func readsTheTableCorrectly() async throws {
        var read = 0, wrong = 0, unreadable = 0, wrongDegraded = 0, unreadableDegraded = 0, degraded = 0
        var choices = SeededGenerator(seed: 77)
        let artwork = try JSONDecoder().decode(CardArtwork.self, from: Data(contentsOf: Bundle.practiceCards))
        for opponents in 1...5 {
            for (index, size) in [CGSize(width: 375, height: 540), CGSize(width: 402, height: 700), CGSize(width: 440, height: 780)].enumerated() {
                let screen = try await makeScreen(opponents: opponents, seed: UInt64(opponents * 10 + index), size: size)
                let game = screen.game
                for _ in 0..<14 {
                    try await waitUntil { game.screen.turn != nil || game.screen.canContinue }
                    try await Task.sleep(for: .milliseconds(120)) // Let the page draw.
                    let picture = try await screen.capture()
                    let result = game.screen.canContinue ? game.table.result?.net[0] : nil

                    func check(_ image: CGImage) async throws -> (wrong: Int, unreadable: Int) {
                        let table: TableScreen
                        switch try await PracticeTableReader.standard.read(image) {
                        case .table(let found): table = found
                        case .notATable(let reason): print("UNREADABLE \(size.width)x\(opponents) \(image.width)px \(reason): \(CardReader(artwork: artwork).cards(in: image).map { "\($0.frame.integral)\($0.card?.description ?? "?")" }) \(try TextReader(image).allText)"); return (0, 1)
                        }
                        var truth = game.truth
                        if let result {
                            // Raise limits and the opponents still in the hand no longer matter once it is over.
                            truth.raiseRange = nil; truth.toCall = 0
                            truth.opponentsInHand = table.snapshot.opponentsInHand
                            return (table.snapshot == truth && table.moment == .finished(net: result) ? 0 : 1, 0)
                        }
                        if table.snapshot != truth || table.moment != .myTurn { print("MISMATCH \(size.width)x\(opponents)\n  saw \(table.snapshot)\n  was \(truth)"); return (1, 0) }
                        return (0, 0)
                    }
                    let clean = try await check(picture)
                    read += 1; wrong += clean.wrong; unreadable += clean.unreadable
                    for poor in [compressed(picture, quality: 0.3), compressed(resized(picture, width: 640), quality: 0.6)] {
                        let result = try await check(poor)
                        degraded += 1; wrongDegraded += result.wrong; unreadableDegraded += result.unreadable
                    }

                    if game.screen.canContinue { game.receive(action: "next", amount: 0, step: game.screen.step); continue }
                    let turn = game.screen.turn!
                    switch Int.random(in: 0..<10, using: &choices) {
                    case 0: game.receive(action: "fold", amount: 0, step: game.screen.step)
                    case 1 where turn.sizes.count > 1, 2 where turn.sizes.count > 1: game.receive(action: "raise", amount: turn.sizes[1].amount, step: game.screen.step)
                    default: game.receive(action: turn.toCall > 0 ? "call" : "check", amount: 0, step: game.screen.step)
                    }
                }
            }
        }
        print("MEASURED recognition-mac pictures=\(read) wrong=\(wrong) unreadable=\(unreadable) | degraded pictures=\(degraded) wrong=\(wrongDegraded) unreadable=\(unreadableDegraded)")
        #expect(wrong == 0)
        #expect(Double(unreadable) <= Double(read) * 0.02)
        #expect(wrongDegraded == 0, "A poor picture may be unreadable, but must never be misread")
    }

    @Test func readsEveryCard() async throws {
        let screen = try await makeScreen()
        try await waitUntil { screen.game.screen.turn != nil }
        try await Task.sleep(for: .milliseconds(300))
        let reader = try JSONDecoder().decode(CardArtwork.self, from: Data(contentsOf: Bundle.practiceCards))
        var right = 0
        for start in stride(from: 0, to: 52, by: 2) {
            // Each pair is drawn at both sizes used on the table.
            let pair = "\"\(Card.deck[start])\",\"\(Card.deck[start + 1])\""
            _ = try await screen.webView.callAsyncJavaScript(
                "render({step:1,hand:1,smallBlind:5,bigBlind:10,pot:0,chips:0,bet:0,board:[\(pair)],cards:[\(pair)],players:[],status:'',turn:null,canContinue:false})",
                arguments: [:], in: nil, contentWorld: .page)
            try await Task.sleep(for: .milliseconds(100))
            let found = CardReader(artwork: reader).cards(in: try await screen.capture()).map(\.card)
            let expected = [Card.deck[start], Card.deck[start + 1]]
            #expect(found == expected + expected)
            right += found == expected + expected ? 4 : 0
        }
        print("MEASURED cards-mac read=\(right) of 104")
    }

    /// A whole iPhone screen, with its status bar and the app's own header, at the sizes iPhone Mirroring uses and inside a larger window.
    @Test func readsAWholePhoneScreen() async throws {
        let file = Bundle.module.url(forResource: "phone-screen", withExtension: "png", subdirectory: "Fixtures")!
        let original = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(file as CFURL, nil)!, 0, nil)!
        let expected = TableSnapshot(handID: "practice-1", heroCards: [Card](cards: "3h 2d")!, board: [], pot: 15, toCall: 10, heroStack: 1000,
                                     heroStreetBet: 0, raiseRange: 20...1000, opponentsInHand: 2, bigBlind: 10)
        for width in [original.width, 700, 640] where width <= original.width {
            let phone = compressed(resized(original, width: width), quality: 0.6)
            // Room for a window toolbar above and a frame around the phone.
            let window = CGContext(data: nil, width: phone.width + 40, height: phone.height + 90, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            window.draw(phone, in: CGRect(x: 20, y: 20, width: phone.width, height: phone.height))
            guard case .table(let table) = try await PracticeTableReader.standard.read(window.makeImage()!) else { Issue.record("Not read at \(width)"); continue }
            #expect(table.snapshot == expected && table.moment == .myTurn)
            // The buttons must be found where they are drawn.
            #expect((table.foldButton?.x ?? 1) < 0.35 && (table.raiseButton?.x ?? 0) > 0.65)
        }
    }

    @Test func refusesScreensThatAreNotTheTable() async throws {
        let blank = CGContext(data: nil, width: 400, height: 700, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        guard case .notATable = try await PracticeTableReader.standard.read(blank) else { Issue.record("Read a table on a blank picture"); return }

        // A table that is partly covered must not be used either.
        let screen = try await makeScreen()
        try await waitUntil { screen.game.screen.turn != nil }
        try await Task.sleep(for: .milliseconds(200))
        let picture = try await screen.capture()
        for covered in [CGRect(x: 0, y: 0, width: 1, height: 0.05), CGRect(x: 0.1, y: 0.55, width: 0.3, height: 0.2), CGRect(x: 0.55, y: 0.6, width: 0.45, height: 0.16)] {
            let context = CGContext(data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let w = Double(picture.width), h = Double(picture.height)
            context.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
            context.setFillColor(CGColor(gray: 0.5, alpha: 1))
            context.fill(CGRect(x: covered.minX * w, y: (1 - covered.maxY) * h, width: covered.width * w, height: covered.height * h))
            if case .table(let table) = try await PracticeTableReader.standard.read(context.makeImage()!) {
                #expect(!table.snapshot.problems.isEmpty, "Used a covered table: \(covered)")
            }
        }
    }

    /// The whole loop: capture, read, decide, tap, confirm. The game then confirms the chips.
    @Test func playsASessionByLookingAndTapping() async throws {
        let screen = try await makeScreen(opponents: 3, seed: 5)
        let session = SessionController(log: ActivityLog(file: nil))
        var limits = SessionLimits()
        limits.maximumHands = 12
        limits.secondsBetweenActions = 0.5
        session.start(ScreenEnvironment.practice(screen), engine: EquityEngine(trials: 300), limits: limits)
        await session.waitUntilFinished()
        let stats = session.statistics
        print("MEASURED session-mac hands=\(stats.hands) actions=\(stats.actions) rejected=\(stats.rejectedActions) unreadable=\(stats.unknownScreens)")
        #expect(stats.hands == 12)
        #expect(screen.game.table.handNumber == 12)
        #expect(stats.unknownScreens == 0 && stats.rejectedActions == 0)
        guard case .stopped(let reason) = session.phase, reason.kind == .limit else { Issue.record("\(session.phase)"); return }
    }

    @Test func keepsPlayingAfterThePageIsClosedBySystem() async throws {
        let screen = try await makeScreen(opponents: 2, seed: 9)
        try await waitUntil { screen.game.screen.turn != nil }
        let hand = screen.game.screen
        screen.webViewWebContentProcessDidTerminate(screen.webView)
        try await screen.connect()
        try await Task.sleep(for: .milliseconds(300))
        #expect(screen.game.screen == hand)
        guard case .table(let table) = try await PracticeTableReader.standard.read(screen.capture()) else { Issue.record("Not drawn again"); return }
        #expect(table.snapshot == screen.game.truth)
    }

    @Test func aPressMeantForAnOlderPictureIsIgnored() async throws {
        let screen = try await makeScreen()
        try await waitUntil { screen.game.screen.turn != nil }
        let before = screen.game.screen
        screen.game.receive(action: "fold", amount: 0, step: before.step - 1)
        #expect(screen.game.screen == before)
    }
}

@MainActor @Suite struct PracticeGameTests {
    @Test func theSameNumberDealsTheSameSession() async throws {
        func play() async throws -> [String] {
            let game = PracticeGame(settings: .init(opponents: 4, seed: 42))
            game.opponentDelay = 0
            var story: [String] = []
            for _ in 0..<60 {
                try await waitUntil { game.screen.turn != nil || game.screen.canContinue }
                story.append("\(game.truth)")
                let next = game.screen.canContinue ? "next" : game.screen.turn!.toCall > 0 ? "call" : "check"
                game.receive(action: next, amount: 0, step: game.screen.step)
            }
            return story
        }
        let first = try await play(), second = try await play()
        #expect(first == second)
    }

    @Test func neverSendsHiddenCardsToThePage() async throws {
        let game = PracticeGame(settings: .init(opponents: 5, seed: 3))
        game.opponentDelay = 0
        for _ in 0..<40 {
            try await waitUntil { game.screen.turn != nil || game.screen.canContinue }
            if !game.screen.canContinue { #expect(!game.screen.players.contains { !$0.cards.isEmpty }) }
            let next = game.screen.canContinue ? "next" : game.screen.turn!.toCall > 0 ? "call" : "check"
            game.receive(action: next, amount: 0, step: game.screen.step)
        }
    }
}
