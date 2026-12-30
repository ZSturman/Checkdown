import Foundation
import Testing
@testable import SlumbotKit
import DecisionKit
import PokerKit
import SessionKit

@Suite struct SlumbotHandTests {
    @Test func readsTheExamplesFromSlumbotsOwnDocumentation() throws {
        let start = try SlumbotHand(action: "")
        #expect(start.toAct == 1 && start.street == .preflop)

        let opened = try SlumbotHand(action: "b200")
        #expect(opened.toAct == 0)
        let table = opened.snapshot(handID: "1", position: 0, heroCards: [Card](cards: "Ac 9d")!, board: [])
        #expect(table.toCall == 100 && table.pot == 300 && table.heroStack == 19_900 && table.raiseRange == 300...20_000)

        let flop = try SlumbotHand(action: "b200c/kb400")
        #expect(flop.toAct == 0 && flop.street == .flop && flop.totals == [200, 600])

        #expect(try SlumbotHand(action: "b200c/kk/kk/kb200").toAct == 0)
        #expect(try SlumbotHand(action: "b20000c///").toAct == nil)
        #expect(try SlumbotHand(action: "b20000c").toAct == nil)
    }

    @Test func givesTheBigBlindAnOptionAfterALimp() throws {
        let limp = try SlumbotHand(action: "c")
        #expect(limp.toAct == 0 && limp.street == .preflop)
        #expect(try SlumbotHand(action: "ck") == SlumbotHand(action: "ck/"))
        #expect(try SlumbotHand(action: "ck").street == .flop)
    }

    @Test(arguments: ["x", "k", "b", "b50", "b20001", "cc", "f/", "fk", "ck//", "b200c/c", "/"])
    func rejectsImpossibleText(text: String) { #expect(throws: SlumbotHand.Problem.self) { try SlumbotHand(action: text) } }

    /// Plays random heads-up hands in the simulator, writes them in Slumbot's form, and compares every situation.
    @Test func agreesWithTheSimulatorOnRandomHands() throws {
        var choices = SeededGenerator(seed: 21)
        var compared = 0
        for seed in 0..<2000 {
            var table = HoldemTable(names: ["A", "B"], stack: 20_000, smallBlind: 50, bigBlind: 100, seed: UInt64(seed))
            table.startHand()
            var text = ""
            var street = table.street
            while let seat = table.actingSeat {
                if table.street != street { text += "/"; street = table.street }
                let position = seat == table.dealer ? 1 : 0
                let expected = table.snapshot(for: seat)
                let hand = try SlumbotHand(action: text)
                #expect(hand.toAct == position)
                #expect(hand.snapshot(handID: expected.handID, position: position, heroCards: expected.heroCards, board: expected.board) == expected, "\(text)")
                compared += 1
                var options: [PlayerAction] = expected.canCheck ? [.check] : [.fold, .call, .call, .call]
                if let range = expected.raiseRange {
                    options += [.raise(to: Int.random(in: range, using: &choices)), .raise(to: range.lowerBound)]
                }
                let action = options.randomElement(using: &choices)!
                text += SlumbotHand.text(for: action)
                try table.act(action)
            }
        }
        #expect(compared > 5000)
    }
}

/// Answers requests from a list instead of the internet.
final class FakeServer: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var answers: [(Int, String)] = []
    nonisolated(unsafe) static var requests: [(path: String, body: [String: String])] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var data = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while case let count = stream.read(&buffer, maxLength: 1024), count > 0 { data.append(buffer, count: count) }
        }
        Self.requests.append((request.url!.path(), (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]))
        let (status, text) = Self.answers.isEmpty ? (500, "") : Self.answers.removeFirst()
        if status == 0 { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)); return }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor @Suite(.serialized) struct SlumbotEnvironmentTests {
    func play(_ answers: [(Int, String)], hands: Int) async -> SessionController {
        FakeServer.answers = answers
        FakeServer.requests = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeServer.self]
        let session = SessionController(log: ActivityLog(file: nil), sleep: { _ in await Task.yield() })
        var limits = SessionLimits()
        limits.maximumHands = hands
        session.start(SlumbotEnvironment(configuration: configuration), engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        return session
    }
    let deal = (200, #"{"token":"t1","old_action":"","action":"b200","client_pos":0,"hole_cards":["Ac","9d"],"board":[]}"#)
    let flop = (200, #"{"old_action":"b200","action":"b200c/","client_pos":0,"hole_cards":["Ac","9d"],"board":["2c","3d","4h"]}"#)
    let won = (200, #"{"old_action":"b200c/","action":"b200c/kf","client_pos":0,"hole_cards":["Ac","9d"],"board":["2c","3d","4h"],"winnings":200}"#)

    @Test func playsAHandAndKeepsTheToken() async {
        let session = await play([deal, flop, won], hands: 1)
        #expect(session.statistics.hands == 1 && session.statistics.net == 200)
        #expect(FakeServer.requests.map(\.path) == ["/slumbot/api/new_hand", "/slumbot/api/act", "/slumbot/api/act"])
        #expect(FakeServer.requests[1].body == ["token": "t1", "incr": "c"])
        #expect(FakeServer.requests[2].body == ["token": "t1", "incr": "k"])
    }

    @Test func dealsANewHandAfterADroppedConnection() async {
        let session = await play([deal, (0, ""), deal, flop, won], hands: 1)
        #expect(session.statistics.hands == 1 && session.statistics.recoveries == 1)
        #expect(FakeServer.requests[2].path == "/slumbot/api/new_hand")
    }

    @Test func recoversFromServerErrorsAndNonsense() async {
        let session = await play([(500, ""), (200, "<html>"), (200, #"{"error_msg":"Bad token"}"#), (200, #"{"token":"t"}"#), deal, flop, won], hands: 1)
        #expect(session.statistics.hands == 1)
    }
}

/// Plays the real Slumbot. Off by default so ordinary test runs never use the internet.
@MainActor @Suite(.enabled(if: ProcessInfo.processInfo.environment["CHECKDOWN_LIVE_HANDS"] != nil)) struct SlumbotLiveTests {
    @Test func playsRealHands() async {
        let hands = Int(ProcessInfo.processInfo.environment["CHECKDOWN_LIVE_HANDS"] ?? "") ?? 10
        let session = SessionController(log: ActivityLog(file: nil))
        var limits = SessionLimits()
        limits.maximumHands = hands
        limits.maximumMinutes = 60
        limits.secondsBetweenActions = 0.5
        let start = Date.now
        session.start(SlumbotEnvironment(), engine: EquityEngine(), limits: limits)
        await session.waitUntilFinished()
        let stats = session.statistics
        print("MEASURED slumbot-live hands=\(stats.hands) actions=\(stats.actions) net=\(stats.net) recoveries=\(stats.recoveries) rejected=\(stats.rejectedActions) unreadable=\(stats.unknownScreens) seconds=\(Int(Date.now.timeIntervalSince(start)))")
        if let path = ProcessInfo.processInfo.environment["CHECKDOWN_LIVE_LOG"] {
            try? DiagnosticReport.text(session: session, limits: limits, appVersion: "core tests", system: "macOS").write(toFile: path, atomically: true, encoding: .utf8)
        }
        #expect(stats.hands == hands)
        #expect(stats.unknownScreens == 0)
    }
}
