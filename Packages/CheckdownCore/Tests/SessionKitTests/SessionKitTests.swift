import Foundation
import Testing
@testable import SessionKit
import DecisionKit
import PokerKit

/// Plays back a script. Each step is one result of looking at the table.
@MainActor final class ScriptedEnvironment: PokerEnvironment {
    enum Step { case see(TableReading), fail(any Error) }
    var info = EnvironmentInfo.practice
    var script: [Step]
    var whenEmpty: Step
    var connectFailures: Int
    var performed: [PlayerAction] = []
    var connects = 0
    var isDisconnected = false
    var onPerform: (() throws -> Void)?
    var onObserve: ((Int) -> Void)?
    var onConnect: (() throws -> Void)?
    private var looks = 0

    init(_ script: [Step], whenEmpty: Step = .see(.waiting("Waiting")), connectFailures: Int = 0) {
        self.script = script
        self.whenEmpty = whenEmpty
        self.connectFailures = connectFailures
    }

    func connect() async throws {
        connects += 1
        if let onConnect { try onConnect() }
        if connectFailures > 0 { connectFailures -= 1; throw EnvironmentError.connectionLost("Offline.") }
    }
    func observe() async throws -> TableReading {
        looks += 1
        onObserve?(looks)
        switch script.isEmpty ? whenEmpty : script.removeFirst() {
        case .see(let reading): return reading
        case .fail(let error): throw error
        }
    }
    func perform(_ action: PlayerAction, on table: TableSnapshot, permit: ActionPermit) async throws {
        try onPerform?()
        try permit.check()
        performed.append(action)
    }
    func nextHand(permit: ActionPermit) async throws { try permit.check() }
    func disconnect() async { isDisconnected = true }
}

func spot(_ id: String = "1", hero: String = "As Ah", board: String = "", toCall: Int = 10, raise: ClosedRange<Int>? = 20...1000) -> TableSnapshot {
    TableSnapshot(handID: id, heroCards: [Card](cards: hero)!, board: [Card](cards: board)!, pot: 15, toCall: toCall, heroStack: 990,
                  heroStreetBet: 10, raiseRange: raise, opponentsInHand: 1, bigBlind: 10)
}
func hand(_ id: String, net: Int = 0) -> ScriptedEnvironment.Step { .see(.handFinished(.init(handID: id, net: net, summary: "Hand \(id)"))) }

/// A clock that only moves when the session sleeps, so long sessions finish instantly.
final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var seconds = 0.0
    func sleep(_ duration: Double) async throws {
        try Task.checkCancellation()
        lock.withLock { seconds += duration }
        await Task.yield()
    }
    var date: Date { lock.withLock { Date(timeIntervalSince1970: seconds) } }
    var elapsed: Double { lock.withLock { seconds } }
}

@MainActor func makeSession() -> (SessionController, FakeClock) {
    let clock = FakeClock()
    return (SessionController(log: ActivityLog(file: nil), sleep: clock.sleep, now: { clock.date }), clock)
}

extension SessionController {
    var stopReason: StopReason? { if case .stopped(let reason) = phase { reason } else { nil } }
}

@MainActor @Suite struct SessionTests {
    var limits: SessionLimits { var l = SessionLimits(); l.maximumHands = 3; return l }

    @Test func playsUntilTheHandLimitAndCountsEachHandOnce() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([.see(.yourTurn(spot("1"))), hand("1", net: 15), hand("1", net: 15), hand("2", net: -10), hand("3", net: 5)])
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(session.stopReason?.kind == .limit)
        #expect(session.statistics.hands == 3)
        #expect(session.statistics.net == 10)
        #expect(table.performed == [.call])
        #expect(table.isDisconnected)
    }

    @Test func stopsAtLossAndWinLimits() async {
        for (net, change) in [(-300, { (l: inout SessionLimits) in l.maximumLoss = 250 }), (300, { l in l.winTarget = 250 })] as [(Int, (inout SessionLimits) -> Void)] {
            var limits = SessionLimits()
            change(&limits)
            let (session, _) = makeSession()
            session.start(ScriptedEnvironment([hand("1", net: net / 2), hand("2", net: net / 2), hand("3")]), engine: CheckCallEngine(), limits: limits)
            await session.waitUntilFinished()
            #expect(session.statistics.hands == 2)
            #expect(session.stopReason?.kind == .limit)
        }
    }

    @Test func stopsAtTheTimeLimitWhenNothingHappens() async {
        let (session, clock) = makeSession()
        var limits = SessionLimits()
        limits.maximumMinutes = 2
        session.start(ScriptedEnvironment([]), engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(session.stopReason?.kind == .limit)
        #expect((119.9...125).contains(clock.elapsed))
    }

    @Test func aHandInProgressGetsTimeToFinish() async {
        let (session, _) = makeSession()
        var limits = SessionLimits()
        limits.maximumMinutes = 1
        let waits = Array(repeating: ScriptedEnvironment.Step.see(.waiting("Waiting")), count: 250) // 75 seconds
        let table = ScriptedEnvironment([.see(.yourTurn(spot("1")))] + waits + [hand("1", net: 5)])
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(session.statistics.hands == 1)
        #expect(session.stopReason?.kind == .limit)
    }

    @Test func stopNowPreventsAnActionThatIsAlreadyUnderWay() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([.see(.yourTurn(spot()))])
        table.onPerform = { session.stopNow() } // Arrives after the decision and before the tap.
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(table.performed.isEmpty)
        #expect(session.stopReason?.kind == .person)
        #expect(session.statistics.actions == 0)
    }

    @Test func aFailureAfterStopNowDoesNotChangeTheReason() async {
        for error in [EnvironmentError.needsAttention(title: "Not open.", steps: []), .notAuthorized("No."), .connectionLost("Gone."), .actionNotAccepted("No.")] {
            let (session, _) = makeSession()
            let table = ScriptedEnvironment([])
            table.onConnect = { session.stopNow(); throw error }
            session.start(table, engine: CheckCallEngine(), limits: limits)
            await session.waitUntilFinished()
            #expect(session.stopReason?.kind == .person)
        }
    }

    @Test func stopAfterHandFinishesTheHand() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([.see(.yourTurn(spot())), hand("1"), .see(.yourTurn(spot("2")))])
        table.onObserve = { if $0 == 1 { session.stopAfterHand() } }
        session.start(table, engine: CheckCallEngine(), limits: SessionLimits())
        await session.waitUntilFinished()
        #expect(table.performed == [.call])
        #expect(session.statistics.hands == 1)
        #expect(session.stopReason?.kind == .person)
    }

    @Test func recoversFromALostConnection() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([.fail(EnvironmentError.connectionLost("Dropped.")), hand("1"), .fail(URLError(.timedOut)), hand("2"), hand("3")])
        table.connectFailures = 2
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(session.statistics.hands == 3)
        #expect(session.statistics.recoveries >= 2)
        #expect(session.stopReason?.kind == .limit)
    }

    @Test func givesUpWithInstructionsWhenTheConnectionStaysDown() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([])
        table.connectFailures = 100
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(table.connects == SessionController.retryDelays.count + 1)
        #expect(session.stopReason?.kind == .problem)
        #expect(session.stopReason?.steps.isEmpty == false)
    }

    @Test func neverTapsOnAnUnknownScreen() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([], whenEmpty: .see(.unrecognized("Not a table")))
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(table.performed.isEmpty)
        #expect(session.stopReason?.kind == .problem)
        #expect(session.statistics.unknownScreens == 1)
    }

    @Test func treatsAnImpossibleReadingAsUnknown() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([.see(.yourTurn(spot(hero: "As Ah", board: "As Kd 2c"))), hand("1"), hand("2"), hand("3")])
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(table.performed.isEmpty)
        #expect(session.statistics.unknownScreens == 1)
        #expect(session.statistics.hands == 3)
    }

    @Test func looksAgainAfterARejectedActionThenStops() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([], whenEmpty: .see(.yourTurn(spot())))
        table.onPerform = { throw EnvironmentError.actionNotAccepted("The button did not respond.") }
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(session.statistics.rejectedActions == SessionController.rejectedActionLimit)
        #expect(session.stopReason?.kind == .problem)
    }

    @Test func refusesAnythingThatIsNotOnTheAuthorizedList() async {
        let (session, _) = makeSession()
        let table = ScriptedEnvironment([hand("1")])
        table.info = EnvironmentInfo(id: "other", name: "Some Casino", summary: "", method: .screen, permission: "", permissionSource: nil,
                                     permissionChecked: "", allowedHosts: ["example.com"], startingChips: 0)
        session.start(table, engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(table.connects == 0)
        #expect(session.stopReason?.kind == .problem)
    }

    @Test func doesNothingWhilePausedThenContinues() async {
        let (session, clock) = makeSession()
        let table = ScriptedEnvironment([.see(.waiting("Waiting")), .see(.yourTurn(spot("1"))), hand("1"), hand("2"), hand("3")])
        table.onObserve = { look in
            if look == 1 { session.isPaused = true }
            if look == 2 { #expect(clock.elapsed > 5) }
        }
        session.start(table, engine: CheckCallEngine(), limits: limits)
        while clock.elapsed < 6 { await Task.yield() }
        #expect(table.performed.isEmpty)
        session.isPaused = false
        await session.waitUntilFinished()
        #expect(session.statistics.hands == 3)
    }

    @Test func canStartAgainAfterStopping() async {
        let (session, _) = makeSession()
        for _ in 0..<2 {
            session.start(ScriptedEnvironment([hand("1"), hand("2"), hand("3")]), engine: CheckCallEngine(), limits: limits)
            await session.waitUntilFinished()
            #expect(session.statistics.hands == 3)
        }
    }

    @Test func aStoppedSessionCannotDisturbTheNextOne() async {
        let (session, _) = makeSession()
        session.start(ScriptedEnvironment([]), engine: CheckCallEngine(), limits: SessionLimits())
        session.stopNow()
        session.start(ScriptedEnvironment([hand("1"), hand("2"), hand("3")]), engine: CheckCallEngine(), limits: limits)
        await session.waitUntilFinished()
        #expect(session.statistics.hands == 3)
        #expect(session.stopReason?.kind == .limit)
    }

    /// 10,000 hands through the whole loop with random failures mixed in.
    @Test func longSessionStaysStable() async {
        var generator = SeededGenerator(seed: 11)
        var script: [ScriptedEnvironment.Step] = []
        for index in 0..<10_000 {
            if Int.random(in: 0..<50, using: &generator) == 0 { script.append(.fail(EnvironmentError.connectionLost("Dropped."))) }
            if Int.random(in: 0..<50, using: &generator) == 0 { script.append(.see(.unrecognized("Pop-up"))) }
            script += [.see(.yourTurn(spot("\(index)"))), .see(.waiting("Waiting")), hand("\(index)", net: 1)]
        }
        for chunk in 0..<10 {
            let (session, _) = makeSession()
            var limits = SessionLimits()
            limits.maximumHands = 1000
            limits.maximumMinutes = 480
            session.start(ScriptedEnvironment(Array(script.dropFirst(script.count / 10 * chunk))), engine: CheckCallEngine(), limits: limits)
            await session.waitUntilFinished()
            #expect(session.statistics.hands >= 900)
            #expect(session.stopReason?.kind == .limit)
            #expect(session.log.entries.count <= 2000)
        }
    }
}

@Suite struct ValidatorTests {
    @Test func neverProducesAnIllegalAction() {
        let actions: [PlayerAction] = [.fold, .check, .call, .raise(to: 0), .raise(to: 20), .raise(to: 500), .raise(to: 999_999)]
        for toCall in [0, 10, 400] {
            for raise in [nil, 20...1000, 1000...1000] as [ClosedRange<Int>?] {
                for largest in [nil, 5, 100] as [Int?] {
                    for action in actions {
                        var limits = SessionLimits()
                        limits.largestBet = largest
                        let table = spot(toCall: toCall, raise: raise)
                        let approved = ActionValidator.approve(action, on: table, limits: limits).action
                        switch approved {
                        case .fold: #expect(toCall > 0)
                        case .check: #expect(toCall == 0)
                        case .call: #expect(toCall > 0 && toCall <= largest ?? .max)
                        case .raise(let total):
                            #expect(raise?.contains(total) == true)
                            #expect(total - table.heroStreetBet <= largest ?? .max)
                        }
                    }
                }
            }
        }
    }

    @Test func damagedSettingsAreBroughtBackInRange() {
        var limits = SessionLimits()
        limits.maximumHands = -4; limits.maximumMinutes = 99_999; limits.maximumLoss = 0; limits.secondsBetweenActions = 0
        let fixed = limits.clamped
        #expect(fixed.maximumHands == 1 && fixed.maximumMinutes == 480 && fixed.maximumLoss == 1 && fixed.secondsBetweenActions == 0.5)
    }
}

@MainActor @Suite struct ActivityLogTests {
    @Test func survivesARestartAndADamagedLine() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "log-\(UUID()).jsonl")
        defer { try? FileManager.default.removeItem(at: file) }
        let log = ActivityLog(file: file)
        log.add(.session, "One")
        log.add(.action, "Two")
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"kind\":\"ses".utf8))
        try handle.close()
        #expect(ActivityLog(file: file).entries.map(\.text) == ["One", "Two"])
    }

    @Test func staysWithinItsLimit() {
        let file = FileManager.default.temporaryDirectory.appending(path: "log-\(UUID()).jsonl")
        defer { try? FileManager.default.removeItem(at: file) }
        let log = ActivityLog(file: file, limit: 10)
        for index in 0..<95 { log.add(.action, "\(index)") }
        #expect(log.entries.map(\.text) == (85..<95).map(String.init))
        #expect(ActivityLog(file: file, limit: 10).entries.map(\.text) == (85..<95).map(String.init))
    }

    @Test func reportIsReadable() async {
        let (session, _) = makeSession()
        session.start(ScriptedEnvironment([hand("1", net: -20)]), engine: CheckCallEngine(), limits: { var l = SessionLimits(); l.maximumHands = 1; return l }())
        await session.waitUntilFinished()
        let text = DiagnosticReport.text(session: session, limits: SessionLimits(), appVersion: "1.0 (1)", system: "Test")
        #expect(text.contains("Hands: 1") && text.contains("Chips won or lost: -20") && text.contains("Practice Table"))
    }
}
