import SwiftUI
import SessionKit

public struct RootView: View {
    @State private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    public init(model: AppModel) { _model = State(initialValue: model) }

    public var body: some View {
        Group {
            if model.preferences.hasFinishedWelcome {
                TabView {
                    Tab("Play", systemImage: "play.circle") { PlayView() }
                    Tab("Activity", systemImage: "list.bullet.rectangle") { ActivityView() }
                    Tab("Help", systemImage: "questionmark.circle") { HelpView() }
                }
            } else {
                WelcomeView()
            }
        }
        .environment(model)
        .tint(.felt)
        #if os(iOS)
        .fullScreenCover(isPresented: $model.isShowingSession) { SessionView().environment(model).tint(.felt) }
        .onChange(of: scenePhase) { _, phase in
            // iOS stops the app shortly after it leaves the screen, and the table could not be read anyway.
            model.session.isPaused = phase == .background
        }
        .onChange(of: model.session.phase.isActive) { _, isActive in UIApplication.shared.isIdleTimerDisabled = isActive }
        #else
        .sheet(isPresented: $model.isShowingSession) { SessionView().environment(model).tint(.felt).frame(width: 460).frame(minHeight: 560, idealHeight: 760) }
        #endif
    }
}

extension Color {
    static let felt = Color(red: 0.08, green: 0.50, blue: 0.36)
    static let feltDark = Color(red: 0x0d / 255, green: 0x3b / 255, blue: 0x2e / 255)
}

/// A wide button that looks the same on both platforms.
struct BigButton: View {
    let title: String
    let symbol: String
    var color: Color = .felt
    var isProminent = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.headline).frame(maxWidth: .infinity, minHeight: 32)
        }
        .modifier(Style(isProminent: isProminent))
        .tint(color)
        .controlSize(.large)
    }

    private struct Style: ViewModifier {
        let isProminent: Bool
        func body(content: Content) -> some View {
            if isProminent { content.buttonStyle(.borderedProminent) } else { content.buttonStyle(.bordered) }
        }
    }
}
