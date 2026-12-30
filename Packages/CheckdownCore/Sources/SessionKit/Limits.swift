import Foundation
import PokerKit

/// Rules that end a session or shrink a bet, whatever the decision engine says.
public struct SessionLimits: Hashable, Codable, Sendable {
    public var maximumHands = 25
    public var maximumMinutes = 30
    /// Stop after losing this many chips. Nil means no limit.
    public var maximumLoss: Int? = nil
    /// Stop after winning this many chips. Nil means no limit.
    public var winTarget: Int? = nil
    /// Never put more than this into the pot in one action. Nil means no limit.
    public var largestBet: Int? = nil
    public var secondsBetweenActions = 1.0

    public init() {}

    public static let handsRange = 1...1000
    public static let minutesRange = 1...480

    /// Settings read from storage may be old or damaged, so keep them inside sensible bounds.
    public var clamped: SessionLimits {
        var copy = self
        copy.maximumHands = min(max(maximumHands, Self.handsRange.lowerBound), Self.handsRange.upperBound)
        copy.maximumMinutes = min(max(maximumMinutes, Self.minutesRange.lowerBound), Self.minutesRange.upperBound)
        copy.maximumLoss = maximumLoss.map { max(1, $0) }
        copy.winTarget = winTarget.map { max(1, $0) }
        copy.largestBet = largestBet.map { max(1, $0) }
        copy.secondsBetweenActions = min(max(secondsBetweenActions, 0.5), 10)
        return copy
    }

    /// The reason to stop now, if a limit has been reached.
    func reached(hands: Int, elapsed: TimeInterval, net: Int) -> String? {
        if hands >= maximumHands { return "Finished \(hands) \(hands == 1 ? "hand" : "hands"), which is your limit." }
        if elapsed >= Double(maximumMinutes) * 60 { return "Reached your time limit of \(maximumMinutes) \(maximumMinutes == 1 ? "minute" : "minutes")." }
        if let maximumLoss, net <= -maximumLoss { return "Down \(-net) chips, which reaches your loss limit." }
        if let winTarget, net >= winTarget { return "Up \(net) chips, which reaches your win target." }
        return nil
    }
}

/// The last check before anything is tapped or sent.
public enum ActionValidator {
    public struct Approved: Hashable, Sendable {
        public var action: PlayerAction
        /// Why the action differs from the one requested, if it does.
        public var change: String?
    }

    public static func approve(_ action: PlayerAction, on table: TableSnapshot, limits: SessionLimits) -> Approved {
        let safe: PlayerAction = table.canCheck ? .check : .fold
        let largest = limits.largestBet ?? .max
        switch action {
        case .fold where table.canCheck:
            return Approved(action: .check, change: "Checking is free, so it checks instead of folding.")
        case .fold:
            return Approved(action: .fold)
        case .check:
            return table.canCheck ? Approved(action: .check) : Approved(action: safe, change: "There is a bet to call, so checking is not allowed.")
        case .call:
            if table.canCheck { return Approved(action: .check, change: "There is nothing to call, so it checks.") }
            if table.toCall > largest { return Approved(action: .fold, change: "The call is above your largest-bet limit, so it folds.") }
            return Approved(action: .call)
        case .raise(let total):
            guard let range = table.raiseRange else {
                return approve(table.canCheck ? .check : .call, on: table, limits: limits).adding("Raising is not possible here.")
            }
            let legal = min(max(total, range.lowerBound), range.upperBound)
            let cap = largest == .max ? Int.max : table.heroStreetBet + largest
            if legal <= cap {
                return Approved(action: .raise(to: legal), change: legal == total ? nil : "Changed the raise to the nearest allowed amount.")
            }
            if range.lowerBound <= cap { return Approved(action: .raise(to: cap), change: "Lowered the raise to your largest-bet limit.") }
            return approve(table.canCheck ? .check : .call, on: table, limits: limits).adding("Raising would go above your largest-bet limit.")
        }
    }
}

private extension ActionValidator.Approved {
    func adding(_ reason: String) -> Self { .init(action: action, change: [reason, change].compactMap(\.self).joined(separator: " ")) }
}
