import Foundation
import Observation
import DecisionKit
import PokerKit

public enum SessionPhase: Hashable, Sendable {
    case idle
    case connecting
    case playing
    case recovering(attempt: Int, of: Int)
    case stopped(StopReason)

    public var isActive: Bool {
        switch self {
        case .idle, .stopped: false
        case .connecting, .playing, .recovering: true
        }
    }
}

public struct StopReason: Hashable, Sendable {
    public enum Kind: String, Sendable { case person, limit, problem }
    public var kind: Kind
    public var title: String
    /// What to do next, one step per item. Empty when nothing is wrong.
    public var steps: [String]

    public init(kind: Kind, title: String, steps: [String] = []) {
        self.kind = kind
        self.title = title
        self.steps = steps
    }
}

/// Counters for the verification report.
public struct SessionStatistics: Hashable, Codable, Sendable {
    public var hands = 0
    public var net = 0
    public var actions = 0
    public var recoveries = 0
    public var rejectedActions = 0
    public var changedActions = 0
    public var unknownScreens = 0
}

/// Runs one session: look at the table, decide, check the decision, act, repeat.
@MainActor @Observable public final class SessionController {
    public private(set) var phase: SessionPhase = .idle
    public private(set) var status = "Ready"
    public private(set) var statistics = SessionStatistics()
    public private(set) var table: TableSnapshot?
    public private(set) var decision: Decision?
    public private(set) var startedAt: Date?
    public private(set) var environmentName: String?
    public private(set) var isStoppingAfterHand = false
    /// Set while the app is not on the screen. The session waits and then carries on.
    public var isPaused = false {
        didSet { if isPaused != oldValue, phase.isActive { log.add(.session, isPaused ? "Paused because Checkdown left the screen." : "Continued.") } }
    }
    public let log: ActivityLog

    /// How often to retry a lost connection, and how long to look at an unknown screen, before asking for help.
    public static let retryDelays: [Double] = [1, 2, 4, 8, 15]
    static let unknownScreenLimit = 30
    static let rejectedActionLimit = 5

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var permit = ActionPermit()
    @ObservationIgnored private let sleep: @Sendable (Double) async throws -> Void
    @ObservationIgnored private let now: @Sendable () -> Date

    public init(log: ActivityLog,
                sleep: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
                now: @escaping @Sendable () -> Date = { .now }) {
        self.log = log
        self.sleep = sleep
        self.now = now
    }

    public func start(_ environment: any PokerEnvironment, engine: any DecisionEngine, limits: SessionLimits) {
        guard !phase.isActive else { return }
        guard EnvironmentInfo.authorized.contains(environment.info) else {
            finish(.init(kind: .problem, title: "Checkdown is not allowed to play there.", steps: ["Choose a table from the list."]))
            return
        }
        let permit = ActionPermit()
        self.permit = permit
        statistics = SessionStatistics()
        table = nil
        decision = nil
        isStoppingAfterHand = false
        isPaused = false
        startedAt = now()
        environmentName = environment.info.name
        phase = .connecting
        status = "Connecting to \(environment.info.name)"
        log.add(.session, "Started a session at \(environment.info.name).")
        let limits = limits.clamped
        task = Task { [weak self] in
            await self?.run(environment, engine: engine, limits: limits, permit: permit)
            await environment.disconnect()
        }
    }

    /// Finishes the current hand first.
    public func stopAfterHand() {
        guard phase.isActive, !isStoppingAfterHand else { return }
        isStoppingAfterHand = true
        log.add(.session, "You asked to stop after this hand.")
    }

    /// Nothing more is tapped or sent after this returns.
    public func stopNow(title: String = "You stopped the session.", kind: StopReason.Kind = .person, steps: [String] = []) {
        guard phase.isActive else { return }
        permit.revoke()
        task?.cancel()
        finish(.init(kind: kind, title: title, steps: steps))
    }

    /// Waits for the running session to end. Used by tests.
    public func waitUntilFinished() async { await task?.value }

    // MARK: - The loop

    private func run(_ environment: any PokerEnvironment, engine: any DecisionEngine, limits: SessionLimits, permit: ActionPermit) async {
        var isConnected = false
        var attempt = 0
        var unknownScreens = 0
        var rejectedInARow = 0
        var lastOutcome: String?

        while permit.isValid {
            do {
                if isPaused {
                    status = "Paused until Checkdown is on the screen"
                    try await sleep(0.3)
                    continue
                }
                if !isConnected {
                    try await environment.connect()
                    try permit.check()
                    isConnected = true
                    if attempt > 0 {
                        statistics.recoveries += 1
                        log.add(.session, "Connected again.")
                    }
                }
                let seen = try await environment.observe()
                try permit.check()
                attempt = 0
                phase = .playing

                if let limit = timeLimit(limits, reading: seen) {
                    finish(.init(kind: .limit, title: limit), permit: permit)
                    return
                }
                switch seen {
                case .yourTurn(let table):
                    if let problem = table.problems.first {
                        try await waitOnUnknownScreen(problem, count: &unknownScreens, permit: permit)
                        continue
                    }
                    unknownScreens = 0
                    try await play(table, in: environment, engine: engine, limits: limits, permit: permit)
                    rejectedInARow = 0

                case .waiting(let text):
                    unknownScreens = 0
                    status = text
                    try await sleep(0.3)

                case .handFinished(let outcome):
                    unknownScreens = 0
                    if outcome.handID != lastOutcome {
                        lastOutcome = outcome.handID
                        statistics.hands += 1
                        statistics.net += outcome.net ?? 0
                        table = nil
                        decision = nil
                        status = outcome.summary
                        log.add(.result, outcome.summary)
                    }
                    if isStoppingAfterHand {
                        finish(.init(kind: .person, title: "Stopped after the hand, as you asked."), permit: permit)
                        return
                    }
                    if let limit = limits.reached(hands: statistics.hands, elapsed: elapsed, net: statistics.net) {
                        finish(.init(kind: .limit, title: limit), permit: permit)
                        return
                    }
                    try await sleep(limits.secondsBetweenActions)
                    try permit.check()
                    try await environment.nextHand(permit: permit)

                case .unrecognized(let reason):
                    try await waitOnUnknownScreen(reason, count: &unknownScreens, permit: permit)
                }
            } catch is CancellationError {
                return
            } catch EnvironmentError.actionNotAccepted(let reason) {
                guard permit.isValid else { return }
                statistics.rejectedActions += 1
                rejectedInARow += 1
                log.add(.warning, "\(reason) Looking at the table again.")
                if rejectedInARow >= Self.rejectedActionLimit {
                    finish(.init(kind: .problem, title: "The table did not respond to \(rejectedInARow) actions in a row.",
                                 steps: ["Check that the table is still open.", "Start a new session."]), permit: permit)
                    return
                }
                try? await sleep(0.5)
            } catch EnvironmentError.needsAttention(let title, let steps) {
                guard permit.isValid else { return }
                finish(.init(kind: .problem, title: title, steps: steps), permit: permit)
                return
            } catch EnvironmentError.notAuthorized(let reason) {
                guard permit.isValid else { return }
                finish(.init(kind: .problem, title: reason, steps: ["Choose a table from the list."]), permit: permit)
                return
            } catch {
                guard permit.isValid else { return }
                isConnected = false
                guard attempt < Self.retryDelays.count else {
                    finish(.init(kind: .problem, title: "The connection was lost and could not be restored.",
                                 steps: ["Check that you are connected to the internet.", "Wait a minute, then start a new session."]), permit: permit)
                    return
                }
                attempt += 1
                phase = .recovering(attempt: attempt, of: Self.retryDelays.count)
                status = "Connection lost. Trying again."
                log.add(.warning, "\(error.localizedDescription) Trying again (\(attempt) of \(Self.retryDelays.count)).")
                do { try await sleep(Self.retryDelays[attempt - 1]) } catch { return }
            }
        }
    }

    private func play(_ table: TableSnapshot, in environment: any PokerEnvironment, engine: any DecisionEngine,
                      limits: SessionLimits, permit: ActionPermit) async throws {
        if self.table?.handID != table.handID { log.add(.table, "New hand: \(table.heroCards.display).") }
        self.table = table
        status = "Thinking"
        let choice = await engine.decide(table)
        try permit.check()
        let approved = ActionValidator.approve(choice.action, on: table, limits: limits)
        decision = Decision(action: approved.action, equity: choice.equity, reason: choice.reason)
        log.add(.decision, choice.reason)
        if let change = approved.change {
            statistics.changedActions += 1
            log.add(.warning, change)
        }
        try await sleep(limits.secondsBetweenActions)
        try permit.check()
        try await environment.perform(approved.action, on: table, permit: permit)
        statistics.actions += 1
        status = approved.action.summary
        log.add(.action, approved.action == .call ? "Call \(table.toCall)" : approved.action.summary)
    }

    /// Never guesses on a screen it does not know: it waits, then asks for help.
    private func waitOnUnknownScreen(_ reason: String, count: inout Int, permit: ActionPermit) async throws {
        if count == 0 {
            statistics.unknownScreens += 1
            log.add(.warning, "Cannot read the table: \(reason). Waiting without tapping.")
        }
        count += 1
        status = "Waiting for a table it can read"
        if count >= Self.unknownScreenLimit {
            finish(.init(kind: .problem, title: "Checkdown could not read the table.",
                         steps: ["Make sure the table is fully visible, with nothing covering it.", "Start a new session.",
                                 "If it happens again, open Activity and share the report."]), permit: permit)
            throw CancellationError()
        }
        try await sleep(1)
    }

    private var elapsed: TimeInterval { startedAt.map { now().timeIntervalSince($0) } ?? 0 }

    /// Between hands the time limit applies at once. A hand in progress gets two more minutes to finish.
    private func timeLimit(_ limits: SessionLimits, reading: TableReading) -> String? {
        if case .handFinished = reading { return nil } // Counted first, then checked with the other limits.
        return limits.reached(hands: 0, elapsed: elapsed - (table == nil ? 0 : 120), net: 0)
    }

    private func finish(_ reason: StopReason, permit: ActionPermit? = nil) {
        permit?.revoke()
        phase = .stopped(reason)
        status = reason.title
        table = nil
        log.add(reason.kind == .problem ? .problem : .session, reason.title)
        if statistics.hands > 0 {
            log.add(.session, "Session total: \(statistics.hands) hands, \(statistics.net >= 0 ? "+" : "")\(statistics.net) chips.")
        }
    }
}
