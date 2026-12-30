import Foundation
import PokerKit
import SessionKit

/// Plays any table that can be seen and tapped: looks, waits for a steady picture, taps, then checks that the tap worked.
@MainActor public final class ScreenEnvironment: PokerEnvironment {
    public let info: EnvironmentInfo
    private let device: any ScreenDevice
    private let reader: any TableReader
    private var current: TableScreen?

    public init(info: EnvironmentInfo, device: any ScreenDevice, reader: any TableReader) {
        self.info = info
        self.device = device
        self.reader = reader
    }

    public func connect() async throws { try await device.connect() }
    public func disconnect() async { await device.disconnect() }

    public func observe() async throws -> TableReading {
        current = nil
        switch try await look() {
        case .notATable(let reason): return .unrecognized(reason)
        case .table(let screen):
            guard screen.moment != .waiting else { return .waiting(screen.status) }
            // Act only on what two pictures in a row agree about, so a half-drawn screen is never used.
            guard case .table(let again) = try await look(), again.matches(screen) else { return .waiting("Waiting for the table to settle") }
            current = again
            if case .finished(let net) = again.moment { return .handFinished(.init(handID: again.handID, net: net, summary: again.status + ".")) }
            return .yourTurn(again.snapshot)
        }
    }

    public func perform(_ action: PlayerAction, on table: TableSnapshot, permit: ActionPermit) async throws {
        guard var screen = current, screen.snapshot == table, screen.moment == .myTurn else {
            throw EnvironmentError.actionNotAccepted("The table changed before the action.")
        }
        switch action {
        case .fold:
            try await tap(screen.foldButton, permit: permit)
        case .check, .call:
            try await tap(screen.checkOrCallButton, permit: permit)
        case .raise(let total):
            // Tables offer a few sizes. Use the largest one that is not above the approved amount.
            guard let size = screen.raiseSizes.filter({ $0.amount <= total }).max(by: { $0.amount < $1.amount }) else {
                throw EnvironmentError.actionNotAccepted("That raise size is not on the screen.")
            }
            if screen.raiseAmount != size.amount {
                try await tap(size.position, permit: permit)
                guard case .table(let updated) = try await look(), updated.moment == .myTurn, updated.snapshot == table, updated.raiseAmount == size.amount else {
                    throw EnvironmentError.actionNotAccepted("The raise size did not change.")
                }
                screen = updated
            }
            try await tap(screen.raiseButton, permit: permit)
        }
        try await confirmChange(from: screen, what: action.summary)
    }

    public func nextHand(permit: ActionPermit) async throws {
        guard let screen = current, let button = screen.nextHandButton else { return }
        try await tap(button, permit: permit)
        try await confirmChange(from: screen, what: "Next hand")
    }

    private func tap(_ point: CGPoint?, permit: ActionPermit) async throws {
        guard let point else { throw EnvironmentError.actionNotAccepted("The button is not on the screen.") }
        try permit.check()
        try await device.tap(point, permit: permit)
    }

    private func look() async throws -> ScreenReading {
        let image = try await device.capture()
        return try await reader.read(image)
    }

    private func confirmChange(from screen: TableScreen, what: String) async throws {
        current = nil
        for _ in 0..<8 {
            try await Task.sleep(for: .milliseconds(150))
            guard case .table(let now) = try await look() else { continue }
            if !now.matches(screen) { return }
        }
        throw EnvironmentError.actionNotAccepted("\(what) had no effect.")
    }
}
