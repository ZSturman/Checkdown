import SwiftUI
import PracticeTable
import SessionKit

/// First launch: what it does, where it may play, and a check that it can read a table on this device.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var page = 0

    var body: some View {
        Group {
            switch page {
            case 0:
                WelcomePage(symbol: "suit.spade.fill", title: "Welcome to Checkdown", points: [
                    ("play.circle", "It plays poker by itself", "You choose a table and press Start. Checkdown looks at the cards, decides, and acts."),
                    ("dollarsign.circle", "Play money only", "The chips have no value. They cannot be bought, sold or cashed out."),
                    ("stop.circle", "You stay in control", "A red Stop Now button is always on the screen, and every session has limits."),
                ]) { page = 1 }
            case 1:
                WelcomePage(symbol: "checkmark.shield.fill", title: "Only where it is allowed", points: AppModel.tables.map { table in
                    (table.method == .screen ? "rectangle.on.rectangle" : "network", table.name, table.summary)
                } + [("hand.raised", "Nowhere else", "Most poker apps forbid automated players, so Checkdown cannot be pointed at them.")]) { page = 2 }
            default:
                ReadingCheckView(finishTitle: "Finish") { model.preferences.hasFinishedWelcome = true }
            }
        }
        .animation(.default, value: page)
    }
}

private struct WelcomePage: View {
    let symbol: String
    let title: String
    let points: [(symbol: String, title: String, text: String)]
    let next: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                Image(systemName: symbol).font(.system(size: 60)).foregroundStyle(Color.felt).padding(.top, 44).accessibilityHidden(true)
                Text(title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(points, id: \.title) { point in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: point.symbol).font(.title2).foregroundStyle(Color.felt).frame(width: 34).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) { Text(point.title).font(.headline); Text(point.text).foregroundStyle(.secondary) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(.horizontal, 28).frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            BigButton(title: "Continue", symbol: "arrow.right", action: next).accessibilityIdentifier("continue").padding().frame(maxWidth: 520).background(.bar)
        }
    }
}

/// Runs the reading check where the person can watch it.
struct ReadingCheckView: View {
    @Environment(AppModel.self) private var model
    var finishTitle = "Done"
    let finish: () -> Void
    @State private var result = ReadingCheck.Result()
    @State private var isFinished = false
    @State private var problem: String?
    private static var pictures: Int {
        #if DEBUG
        if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-pictures"), let count = Int(ProcessInfo.processInfo.arguments[index + 1]) { return count }
        #endif
        return 12
    }

    var body: some View {
        VStack(spacing: 10) {
            Text("Checking screen reading").font(.title2.bold()).padding(.top)
            Text(message).multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal).accessibilityIdentifier("checkResult")
            ProgressView(value: Double(result.pictures), total: Double(Self.pictures)).padding(.horizontal)
            PracticeTableView(screen: model.practice).allowsHitTesting(false).frame(minHeight: 420)
            BigButton(title: isFinished ? finishTitle : "Skip", symbol: isFinished ? "checkmark" : "forward", isProminent: isFinished, action: finish)
                .accessibilityIdentifier("finishCheck").padding(.horizontal).padding(.bottom, 8)
        }
        .frame(idealWidth: 440, idealHeight: 780)
        .task {
            model.newPracticeGame()
            do {
                result = try await ReadingCheck.run(on: model.practice, pictures: Self.pictures) { result = $0 }
                model.session.log.add(result.misread == 0 ? .session : .problem,
                    "Screen reading check: \(result.correct) of \(result.pictures) correct, \(result.unreadable) unreadable, \(result.misread) wrong, \(result.averageMilliseconds) ms each.")
            } catch is CancellationError { return } catch { problem = error.localizedDescription }
            isFinished = true
        }
    }

    private var message: String {
        if let problem { return problem }
        guard isFinished else { return "Checkdown is reading practice hands and comparing them with the real cards. This takes a few seconds." }
        if result.correct == result.pictures { return "All \(result.pictures) tables were read correctly. You are ready to play." }
        return "\(result.correct) of \(result.pictures) tables were read correctly. Checkdown waits when it is unsure. If a session does not work, share the report from Activity."
    }
}
