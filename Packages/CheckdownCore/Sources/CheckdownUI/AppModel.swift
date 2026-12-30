import Foundation
import Observation
import DecisionKit
import MirrorKit
import PracticeTable
import SessionKit
import SlumbotKit
import SwiftUI
import TableVision

/// Settings and the running session, shared by all screens.
@MainActor @Observable public final class AppModel {
    struct Preferences: Codable, Equatable {
        var tableID = "" // Empty until the person chooses: the first table in the list.
        var style = PlayStyle.balanced
        var limits = SessionLimits()
        var opponents = 3
        var hasFinishedWelcome = false
    }

    var preferences: Preferences { didSet { if preferences != oldValue { save() } } }
    let session: SessionController
    let practice: PracticeScreen
    /// True while the session screen is open, including the summary at the end.
    var isShowingSession = false
    @ObservationIgnored private let storage: UserDefaults
    private static let key = "preferences"

    public init(storage: UserDefaults = .standard, logFile: URL? = ActivityLog.defaultFile) {
        self.storage = storage
        preferences = storage.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
        session = SessionController(log: ActivityLog(file: logFile))
        practice = PracticeScreen(game: PracticeGame(settings: .init(opponents: 3, seed: Self.newSeed())))
        preferences.limits = preferences.limits.clamped
        #if DEBUG
        applyTestSettings()
        #endif
    }

    static var tables: [EnvironmentInfo] {
        #if os(macOS)
        [.mirroredPractice, .practice, .slumbot]
        #else
        [.practice, .slumbot]
        #endif
    }

    var table: EnvironmentInfo { Self.tables.first { $0.id == preferences.tableID } ?? Self.tables[0] }

    func start() {
        let environment: any PokerEnvironment
        switch table {
        case .slumbot: environment = SlumbotEnvironment()
        #if os(macOS)
        case .mirroredPractice:
            environment = ScreenEnvironment.mirroredPractice { [weak self] in self?.session.stopNow(title: "You pressed Escape to stop.") }
        #endif
        default:
            newPracticeGame()
            environment = ScreenEnvironment.practice(practice)
        }
        isShowingSession = true
        session.start(environment, engine: EquityEngine(style: preferences.style), limits: preferences.limits)
    }

    func newPracticeGame() {
        practice.game.reset(.init(opponents: preferences.opponents, seed: testSeed ?? Self.newSeed()))
    }

    var report: String {
        DiagnosticReport.text(session: session, limits: preferences.limits, appVersion: Self.version, system: ProcessInfo.processInfo.operatingSystemVersionString)
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    /// Short enough to read out loud when reporting a problem.
    private static func newSeed() -> UInt64 { .random(in: 1...999_999) }
    private var testSeed: UInt64?

    private func save() {
        if let data = try? JSONEncoder().encode(preferences) { storage.set(data, forKey: Self.key) }
    }

    #if DEBUG
    /// UI tests start from known settings. This is not part of release builds.
    private func applyTestSettings() {
        let arguments = ProcessInfo.processInfo.arguments
        func value(_ name: String) -> String? {
            arguments.firstIndex(of: name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        guard arguments.contains("-uitest") else { return }
        preferences = Preferences()
        session.log.clear()
        preferences.hasFinishedWelcome = !arguments.contains("-welcome")
        if let table = value("-table") { preferences.tableID = table }
        if let hands = value("-hands").flatMap(Int.init) { preferences.limits.maximumHands = hands }
        if let minutes = value("-minutes").flatMap(Int.init) { preferences.limits.maximumMinutes = minutes }
        if let opponents = value("-opponents").flatMap(Int.init) { preferences.opponents = opponents }
        preferences.limits.secondsBetweenActions = 0.5
        testSeed = value("-seed").flatMap(UInt64.init)
        practice.game.opponentDelay = 0.1
    }
    #endif
}
