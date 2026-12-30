import CoreGraphics
import PokerKit

public enum ScreenReading: Hashable, Sendable {
    case table(TableScreen)
    case notATable(String)
}

/// What was found on one picture of a table. Positions are fractions of the picture from the top left.
public struct TableScreen: Hashable, Sendable {
    public enum Moment: Hashable, Sendable {
        case myTurn, waiting
        /// The hand is over, with the chips won or lost.
        case finished(net: Int)
    }
    public struct RaiseSize: Hashable, Sendable {
        public var amount: Int
        public var position: CGPoint
    }

    public var handID: String
    public var moment: Moment
    public var snapshot: TableSnapshot
    public var status: String
    public var foldButton: CGPoint?
    public var checkOrCallButton: CGPoint?
    public var raiseButton: CGPoint?
    /// The amount the raise button would send now.
    public var raiseAmount: Int?
    public var raiseSizes: [RaiseSize] = []
    public var nextHandButton: CGPoint?

    /// True when two pictures show the same game facts, ignoring tiny differences in position.
    func matches(_ other: TableScreen) -> Bool {
        handID == other.handID && moment == other.moment && snapshot == other.snapshot && raiseAmount == other.raiseAmount
    }
}
