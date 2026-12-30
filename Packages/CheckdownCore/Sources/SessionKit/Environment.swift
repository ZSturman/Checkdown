import Foundation
import PokerKit

/// A place Checkdown is allowed to play, with the evidence for that permission.
/// The list is part of the program on purpose: there is no setting that adds an app or website.
public struct EnvironmentInfo: Identifiable, Hashable, Sendable {
    public enum Method: String, Sendable { case screen, service }

    public let id: String
    public let name: String
    public let summary: String
    public let method: Method
    /// Why automated play is allowed here, in words the user can check.
    public let permission: String
    public let permissionSource: URL?
    public let permissionChecked: String
    /// The only internet hosts the connector may contact.
    public let allowedHosts: Set<String>
    public let startingChips: Int

    public static let practice = EnvironmentInfo(
        id: "practice", name: "Practice Table",
        summary: "A table inside Checkdown. Works without the internet. Checkdown reads the screen and taps the buttons.",
        method: .screen, permission: "This table is part of Checkdown and exists for automated play.",
        permissionSource: nil, permissionChecked: "30 December 2026", allowedHosts: [], startingChips: 1000)

    public static let slumbot = EnvironmentInfo(
        id: "slumbot", name: "Slumbot",
        summary: "A free research website with a strong computer opponent. One against one, no money and no account.",
        method: .service,
        permission: "Slumbot now offers an API so that researchers and hobbyists can test their bots against Slumbot.",
        permissionSource: URL(string: "https://www.slumbot.com/"), permissionChecked: "30 December 2026",
        allowedHosts: ["slumbot.com", "www.slumbot.com"], startingChips: 20000)

    public static let mirroredPractice = EnvironmentInfo(
        id: "mirrored-practice", name: "Practice Table on your iPhone",
        summary: "Checkdown for Mac reads your iPhone through iPhone Mirroring and taps the Practice Table for you.",
        method: .screen, permission: "The Practice Table is part of Checkdown and exists for automated play.",
        permissionSource: nil, permissionChecked: "30 December 2026", allowedHosts: [], startingChips: 1000)

    /// Everything that may be automated. A session refuses to start anywhere else.
    public static let authorized: [EnvironmentInfo] = [.practice, .slumbot, .mirroredPractice]
}

public struct HandOutcome: Hashable, Sendable {
    public var handID: String
    /// Chips won or lost, when the environment reports it.
    public var net: Int?
    public var summary: String

    public init(handID: String, net: Int?, summary: String) {
        self.handID = handID
        self.net = net
        self.summary = summary
    }
}

public enum TableReading: Hashable, Sendable {
    case yourTurn(TableSnapshot)
    /// The table is fine, but there is nothing to do yet.
    case waiting(String)
    case handFinished(HandOutcome)
    /// The screen is not a table Checkdown knows. It must not touch anything.
    case unrecognized(String)
}

public enum EnvironmentError: Error, Equatable {
    /// Worth trying again.
    case connectionLost(String)
    /// The action did not take effect. The table is read again before anything else happens.
    case actionNotAccepted(String)
    /// The person has to fix something first.
    case needsAttention(title: String, steps: [String])
    case notAuthorized(String)
}

extension EnvironmentError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .connectionLost(let text), .actionNotAccepted(let text), .notAuthorized(let text): text
        case .needsAttention(let title, _): title
        }
    }
}

/// Checked immediately before every tap or request, so that Stop Now also works in the middle of an action.
public final class ActionPermit: @unchecked Sendable {
    private let lock = NSLock()
    private var isRevoked = false

    public init() {}

    public func revoke() { lock.withLock { isRevoked = true } }
    public var isValid: Bool { lock.withLock { !isRevoked } }
    public func check() throws { if !isValid { throw CancellationError() } }
}

/// One supported table. New apps or services are added by writing another type that conforms to this.
@MainActor public protocol PokerEnvironment: AnyObject {
    var info: EnvironmentInfo { get }
    func connect() async throws
    func observe() async throws -> TableReading
    /// Carries out an action that has already been validated. Must call `permit.check()` before each outward effect.
    func perform(_ action: PlayerAction, on table: TableSnapshot, permit: ActionPermit) async throws
    /// Called after a finished hand has been counted and no limit has been reached.
    func nextHand(permit: ActionPermit) async throws
    func disconnect() async
}
