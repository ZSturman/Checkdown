import SwiftUI
import WebKit
import PokerKit
import SessionKit
import TableVision

/// Shows the Practice Table page, and is the screen that Checkdown looks at and taps.
@MainActor public final class PracticeScreen: NSObject, ScreenDevice {
    public let game: PracticeGame
    public let webView: WKWebView
    private var isLoaded = false
    private var lastDrawn: PracticeGame.Screen?

    public init(game: PracticeGame) {
        self.game = game
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 402, height: 700), configuration: configuration)
        super.init()
        configuration.userContentController.add(MessageRelay(self), name: "table")
        webView.navigationDelegate = self
        #if os(iOS)
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0x0d / 255, green: 0x3b / 255, blue: 0x2e / 255, alpha: 1)
        #endif
        load()
        drawChanges()
    }

    private func load() {
        isLoaded = false
        lastDrawn = nil
        let page = try! String(contentsOf: Bundle.module.url(forResource: "table", withExtension: "html")!, encoding: .utf8)
        webView.loadHTMLString(page, baseURL: nil)
    }

    /// Redraws whenever the game changes.
    private func drawChanges() {
        withObservationTracking { _ = game.screen } onChange: { [weak self] in
            Task { @MainActor in self?.drawChanges() }
        }
        draw()
    }

    private func draw() {
        guard isLoaded, game.screen != lastDrawn, let data = try? JSONEncoder().encode(game.screen) else { return }
        lastDrawn = game.screen
        webView.evaluateJavaScript("render(\(String(decoding: data, as: UTF8.self)))", completionHandler: nil)
    }

    // MARK: ScreenDevice

    public func connect() async throws {
        for _ in 0..<100 where !isLoaded { try await Task.sleep(for: .milliseconds(50)) }
        guard isLoaded else { throw EnvironmentError.connectionLost("The Practice Table did not open.") }
    }

    public func capture() async throws -> CGImage {
        guard webView.bounds.width > 100, webView.bounds.height > 100 else { throw EnvironmentError.connectionLost("The Practice Table is not on the screen.") }
        let image: PlatformImage
        do { image = try await webView.takeSnapshot(configuration: nil) } catch {
            throw EnvironmentError.connectionLost("The Practice Table is not on the screen.")
        }
        #if os(iOS)
        let picture = image.cgImage
        #else
        let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
        guard let picture else { throw EnvironmentError.connectionLost("The picture of the table was empty.") }
        return picture
    }

    /// Presses whatever button is at the point. Like a finger, it does not know what the button says.
    public func tap(_ point: CGPoint, permit: ActionPermit) async throws {
        try permit.check()
        let script = """
        const target = document.elementFromPoint(x * innerWidth, y * innerHeight)?.closest('button');
        if (!target) return false;
        target.click();
        return true;
        """
        let result = try? await webView.callAsyncJavaScript(script, arguments: ["x": point.x, "y": point.y], in: nil, contentWorld: .defaultClient)
        guard result as? Bool == true else { throw EnvironmentError.actionNotAccepted("There was no button at that place.") }
    }

    public func disconnect() async {}

    fileprivate func receive(_ body: Any) {
        guard let message = body as? [String: Any], let action = message["action"] as? String,
              let step = message["step"] as? Int, let amount = message["amount"] as? Int else { return }
        game.receive(action: action, amount: amount, step: step)
    }
}

extension PracticeScreen: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoaded = true
        draw()
    }

    /// Only the built-in page may be shown.
    public func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.request.url?.absoluteString == "about:blank" ? .allow : .cancel
    }

    /// iOS may close the page to free memory. Load it again and draw the hand in progress.
    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { load() }
}

/// Avoids a reference cycle: the web view's configuration keeps its message handler alive.
private final class MessageRelay: NSObject, WKScriptMessageHandler {
    weak var screen: PracticeScreen?
    init(_ screen: PracticeScreen) { self.screen = screen }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { screen?.receive(message.body) }
}

#if os(iOS)
private typealias PlatformImage = UIImage
public struct PracticeTableView: UIViewRepresentable {
    let screen: PracticeScreen
    public init(screen: PracticeScreen) { self.screen = screen }
    public func makeUIView(context: Context) -> WKWebView { screen.webView }
    public func updateUIView(_ view: WKWebView, context: Context) {}
}
#else
private typealias PlatformImage = NSImage
public struct PracticeTableView: NSViewRepresentable {
    let screen: PracticeScreen
    public init(screen: PracticeScreen) { self.screen = screen }
    public func makeNSView(context: Context) -> WKWebView { screen.webView }
    public func updateNSView(_ view: WKWebView, context: Context) {}
}
#endif

extension Bundle {
    static var practiceCards: URL { Bundle.module.url(forResource: "cards", withExtension: "json")! }
}

extension PracticeTableReader {
    /// The reader with the Practice Table's own card artwork.
    public static let standard: PracticeTableReader = {
        let data = try! Data(contentsOf: Bundle.practiceCards)
        return PracticeTableReader(artwork: try! JSONDecoder().decode(CardArtwork.self, from: data), buyIn: PracticeGame.startingStack)
    }()
}

extension ScreenEnvironment {
    /// The Practice Table inside this app.
    public static func practice(_ screen: PracticeScreen) -> ScreenEnvironment {
        ScreenEnvironment(info: .practice, device: screen, reader: PracticeTableReader.standard)
    }
}
