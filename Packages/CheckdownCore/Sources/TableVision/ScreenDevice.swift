import CoreGraphics
import Foundation
import SessionKit

/// Something with a screen that can be looked at and tapped. It has no other way to learn about the game.
@MainActor public protocol ScreenDevice: AnyObject {
    func connect() async throws
    func capture() async throws -> CGImage
    /// The point is a fraction of the captured picture, measured from its top left corner.
    func tap(_ point: CGPoint, permit: ActionPermit) async throws
    func disconnect() async
}

/// Turns a picture of one app's table into game facts. Each supported app has its own reader.
public protocol TableReader: Sendable {
    func read(_ image: CGImage) async throws -> ScreenReading
}
