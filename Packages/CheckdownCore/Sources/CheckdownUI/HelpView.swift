import SwiftUI
import PracticeTable
import SessionKit

/// Answers to common problems, in the words a person would use.
struct HelpView: View {
    @Environment(AppModel.self) private var model
    @State private var isChecking = false

    private struct Topic: Identifiable { var id: String { question }; let question: String; let steps: [String] }

    private let topics: [Topic] = [
        .init(question: "How do I stop it?", steps: [
            "Press the red Stop Now button. Nothing more is tapped or sent.", "Stop after hand finishes the current hand first.",
            stopTip]),
        .init(question: "It says the connection was lost", steps: [
            "Only Slumbot needs the internet. Check that a web page opens in Safari.", "Checkdown tries again five times by itself.",
            "If it still fails, wait a few minutes. Slumbot is a free research site and is sometimes busy or offline.", "The Practice Table always works without the internet."]),
        .init(question: "It says it could not read the table", steps: [
            "Checkdown never taps when it is unsure, so nothing was pressed.", "Make sure nothing covers the table, then start again.",
            "Run Check screen reading below. If it reports a problem, share the report from Activity."]),
        .init(question: "It keeps losing", steps: [
            "Chips are play money and cannot be bought, sold or cashed out.", "Slumbot is one of the strongest free computer opponents. Checkdown's player is simple and is expected to lose to it over time.",
            "Try the Cautious style, or set a loss limit."]),
        .init(question: "It paused when I left the app", steps: [
            "Checkdown can play only while it is on the screen. This is a rule for all iPhone apps.", "Open Checkdown again and the session continues."]),
        .init(question: "Can it play in my other poker app?", steps: [
            "No. iPhone apps cannot see or control other apps, and most poker apps forbid automated players.",
            "Checkdown plays only at the tables in its list, where automated play is allowed. There is no setting to add others."]),
    ]

    #if os(macOS)
    private static let stopTip = "On a Mac you can also press Escape in any app, or pick up and unlock your iPhone."
    #else
    private static let stopTip = "Leaving the app pauses the session. Closing it ends the session."
    #endif

    var body: some View {
        NavigationStack {
            Form {
                Section("Common questions") {
                    ForEach(topics) { topic in
                        DisclosureGroup(topic.question) {
                            VStack(alignment: .leading, spacing: 8) { ForEach(topic.steps, id: \.self) { Text($0) } }
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
                        }
                    }
                }
                Section {
                    Button("Check screen reading", systemImage: "eye") { isChecking = true }.accessibilityIdentifier("checkReading")
                } footer: { Text("Deals practice hands and compares what Checkdown reads with the real cards and chips.") }
                Section("Where it may play, and why") {
                    ForEach(AppModel.tables) { table in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(table.name).font(.headline)
                            Text(table.permissionSource == nil ? table.permission : "“\(table.permission)”").font(.subheadline)
                            if let source = table.permissionSource { Link("Read it on their website", destination: source).font(.subheadline) }
                            Text("Checked \(table.permissionChecked)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("About") {
                    LabeledContent("Version", value: AppModel.version)
                    Text("Play money only. Checkdown has no ads, accounts or tracking. Your activity stays on this device unless you share it.").font(.subheadline)
                    Button("Show the introduction again") { model.preferences.hasFinishedWelcome = false }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Help")
        }
        .sheet(isPresented: $isChecking) { ReadingCheckView { isChecking = false } }
    }
}
