import Foundation
import PokerKit
import SessionKit

/// Plays through the interface Slumbot publishes for bots. It does not read or operate Slumbot's web page.
@MainActor public final class SlumbotEnvironment: PokerEnvironment {
    public let info = EnvironmentInfo.slumbot
    private let session: URLSession
    private var token: String?
    private var reply: Reply?
    private var handNumber = 0
    private var lastRequest = ContinuousClock.now - .seconds(1)

    /// Slumbot is one researcher's server, so requests are spaced out even when the player is fast.
    private static let spacing = Duration.milliseconds(250)

    struct Reply: Decodable, Equatable {
        var token: String?
        var action: String?
        var clientPos: Int?
        var holeCards: [String]?
        var board: [String]?
        var botHoleCards: [String]?
        var winnings: Int?
        var errorMsg: String?
    }

    public convenience init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        self.init(configuration: configuration)
    }

    init(configuration: URLSessionConfiguration) {
        session = URLSession(configuration: configuration, delegate: HostGuard(allowed: EnvironmentInfo.slumbot.allowedHosts), delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    public func connect() async throws {
        // There is no way to ask for the state of a hand, so an interrupted hand is given up and a new one dealt.
        reply = nil
    }

    public func disconnect() async { reply = nil }

    public func observe() async throws -> TableReading {
        let current: Reply
        if let reply { current = reply } else {
            current = try await send("new_hand", ["token": token].compactMapValues(\.self))
            handNumber += 1
            reply = current
        }
        let id = "slumbot-\(handNumber)"
        let board = try cards(current.board ?? [])

        if let winnings = current.winnings {
            let shown = (try? cards(current.botHoleCards ?? [])) ?? []
            let result = winnings > 0 ? "Won \(winnings)" : winnings < 0 ? "Lost \(-winnings)" : "Split the pot"
            return .handFinished(.init(handID: id, net: winnings, summary: result + (shown.isEmpty ? "." : ". Slumbot had \(shown.display).")))
        }
        guard let action = current.action, let position = current.clientPos, (0...1).contains(position), let hole = current.holeCards else {
            throw EnvironmentError.connectionLost("Slumbot sent an answer that is missing details.")
        }
        let hand: SlumbotHand
        do { hand = try SlumbotHand(action: action) } catch {
            throw EnvironmentError.connectionLost("Slumbot sent an answer Checkdown could not read.")
        }
        guard hand.toAct == position, hand.street.boardCount == board.count else {
            throw EnvironmentError.connectionLost("Slumbot's answer did not match the hand in progress.")
        }
        return .yourTurn(hand.snapshot(handID: id, position: position, heroCards: try cards(hole), board: board))
    }

    public func perform(_ action: PlayerAction, on table: TableSnapshot, permit: ActionPermit) async throws {
        guard let token else { throw EnvironmentError.connectionLost("The Slumbot session ended.") }
        try permit.check()
        reply = try await send("act", ["token": token, "incr": SlumbotHand.text(for: action)])
    }

    public func nextHand(permit: ActionPermit) async throws {
        try permit.check()
        reply = nil
    }

    private func cards(_ texts: [String]) throws -> [Card] {
        let result = texts.compactMap { Card($0) }
        guard result.count == texts.count else { throw EnvironmentError.connectionLost("Slumbot sent a card Checkdown could not read.") }
        return result
    }

    private func send(_ endpoint: String, _ body: [String: String]) async throws -> Reply {
        let wait = Self.spacing - (ContinuousClock.now - lastRequest)
        if wait > .zero { try await Task.sleep(for: wait) }
        lastRequest = .now

        let url = URL(string: "https://slumbot.com/slumbot/api/\(endpoint)")!
        guard let host = url.host(), info.allowedHosts.contains(host) else { throw EnvironmentError.notAuthorized("That address is not allowed.") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)

        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch let error as URLError where error.code != .cancelled {
            throw EnvironmentError.connectionLost("Could not reach Slumbot.")
        } catch { throw CancellationError() }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let answer = try? decoder.decode(Reply.self, from: data)
        guard status == 200, let answer, answer.errorMsg == nil else {
            // The session may have expired, so the next hand starts without the old token.
            token = nil
            throw EnvironmentError.connectionLost("Slumbot could not continue the hand (\(answer?.errorMsg ?? "status \(status)")).")
        }
        if let new = answer.token { token = new }
        return answer
    }
}

/// Refuses to follow a redirect to any other website.
private final class HostGuard: NSObject, URLSessionTaskDelegate {
    let allowed: Set<String>
    init(allowed: Set<String>) { self.allowed = allowed }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        guard let url = request.url, url.scheme == "https", let host = url.host(), allowed.contains(host) else { return nil }
        return request
    }
}
