#if os(macOS)
import AppKit
import ScreenCaptureKit
import PracticeTable
import SessionKit
import TableVision

/// The iPhone's screen as shown by Apple's iPhone Mirroring app. Taps are ordinary mouse clicks in that window.
/// It never opens, unlocks or navigates the iPhone: the person does that.
@MainActor public final class MirroredPhone: ScreenDevice {
    public static let mirroringApp = "com.apple.ScreenContinuity"
    private var stopMonitor: Any?
    private let onEscape: @MainActor () -> Void

    /// `onEscape` is called when the person presses Escape in any app while a session runs.
    public init(onEscape: @escaping @MainActor () -> Void) { self.onEscape = onEscape }

    // MARK: Setup checks

    public static var isMirroringInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: mirroringApp) != nil }
    public static var isMirroringRunning: Bool { runningApp != nil }
    public static var canRecordScreen: Bool { CGPreflightScreenCaptureAccess() }
    public static var canClick: Bool { AXIsProcessTrusted() }
    private static var runningApp: NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: mirroringApp).first }

    public static func openMirroring() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: mirroringApp) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    /// macOS shows its own permission question the first time, then the person switches it on in System Settings.
    public static func askToRecordScreen() {
        if !CGRequestScreenCaptureAccess() { openSettings("Privacy_ScreenCapture") }
    }

    public static func askToClick() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) { openSettings("Privacy_Accessibility") }
    }

    private static func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }

    // MARK: ScreenDevice

    public func connect() async throws {
        guard Self.canRecordScreen, Self.canClick else {
            throw EnvironmentError.needsAttention(title: "Checkdown for Mac needs two permissions.", steps: ["Open Setup and finish each step.", "Then press Start again."])
        }
        guard Self.isMirroringRunning else {
            throw EnvironmentError.needsAttention(title: "iPhone Mirroring is not open.", steps: ["Open iPhone Mirroring on your Mac.", "Open Checkdown on your iPhone and choose Play it yourself.", "Then press Start again."])
        }
        if stopMonitor == nil {
            stopMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                if event.keyCode == 53 { MainActor.assumeIsolated { self?.onEscape() } }
            }
        }
    }

    public func disconnect() async {
        if let stopMonitor { NSEvent.removeMonitor(stopMonitor) }
        stopMonitor = nil
    }

    public func capture() async throws -> CGImage {
        let window = try await phoneWindow()
        let configuration = SCStreamConfiguration()
        let filter = SCContentFilter(desktopIndependentWindow: window)
        configuration.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        configuration.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        do { return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration) } catch {
            throw EnvironmentError.connectionLost("The iPhone Mirroring window could not be read.")
        }
    }

    public func tap(_ point: CGPoint, permit: ActionPermit) async throws {
        guard let app = Self.runningApp else { throw EnvironmentError.connectionLost("iPhone Mirroring was closed.") }
        if !app.isActive {
            // A click on a window in the background only brings it forward, so bring it forward first.
            app.activate()
            for _ in 0..<20 where !app.isActive { try await Task.sleep(for: .milliseconds(50)) }
        }
        let frame = try await phoneWindow().frame
        let target = CGPoint(x: frame.minX + point.x * frame.width, y: frame.minY + point.y * frame.height)
        guard app.isActive, Self.frontOwner(at: target) == app.processIdentifier else {
            throw EnvironmentError.actionNotAccepted("Another window is covering the iPhone.")
        }
        let original = CGEvent(source: nil)?.location
        try permit.check()
        Self.post(.mouseMoved, at: target)
        try await Task.sleep(for: .milliseconds(40))
        try permit.check()
        Self.post(.leftMouseDown, at: target)
        try? await Task.sleep(for: .milliseconds(70))
        Self.post(.leftMouseUp, at: target) // Always released, even when the session stops during the click.
        if let original { Self.post(.mouseMoved, at: original) }
    }

    private static func post(_ type: CGEventType, at point: CGPoint) {
        CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    }

    /// The app whose window is on top at a point, so that a click can never land in something else.
    private static func frontOwner(at point: CGPoint) -> pid_t? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.first { window in
            guard (window[kCGWindowLayer as String] as? Int ?? 0) >= 0, (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds) else { return false }
            return frame.contains(point)
        }?[kCGWindowOwnerPID as String] as? pid_t
    }

    private func phoneWindow() async throws -> SCWindow {
        let content: SCShareableContent
        do { content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true) } catch {
            throw EnvironmentError.needsAttention(title: "macOS did not allow Checkdown to read the screen.", steps: ["Open Setup and switch on Screen Recording.", "Quit and reopen Checkdown."])
        }
        let windows = content.windows.filter { $0.owningApplication?.bundleIdentifier == Self.mirroringApp && $0.frame.width > 150 && $0.frame.height > 300 }
        guard let window = windows.max(by: { $0.frame.height < $1.frame.height }) else {
            throw EnvironmentError.connectionLost("The iPhone Mirroring window is not visible.")
        }
        return window
    }
}

extension ScreenEnvironment {
    /// The Practice Table on a real iPhone, seen through iPhone Mirroring.
    public static func mirroredPractice(onEscape: @escaping @MainActor () -> Void) -> ScreenEnvironment {
        ScreenEnvironment(info: .mirroredPractice, device: MirroredPhone(onEscape: onEscape), reader: PracticeTableReader.standard)
    }
}
#endif
