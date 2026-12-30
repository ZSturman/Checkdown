import SwiftUI
import DecisionKit
import PracticeTable
import SessionKit

/// Choose a table, a style and limits, then start.
struct PlayView: View {
    @Environment(AppModel.self) private var model
    @State private var isPlayingManually = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("Table") {
                    ForEach(AppModel.tables) { table in
                        Button { model.preferences.tableID = table.id } label: { TableRow(table: table, isSelected: table == model.table) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(table == model.table ? .isSelected : [])
                    }
                }
                if model.table == .practice {
                    Section("Practice Table") {
                        Stepper("Opponents: \(model.preferences.opponents)", value: $model.preferences.opponents, in: 1...5)
                        #if os(iOS)
                        Button("Play it yourself", systemImage: "hand.tap") { model.newPracticeGame(); isPlayingManually = true }
                        #endif
                    }
                }
                #if os(macOS)
                if model.table == .mirroredPractice { MirrorSetup() }
                #endif
                Section {
                    Picker("Style", selection: $model.preferences.style) { ForEach(PlayStyle.allCases) { Text($0.name).tag($0) } }
                } footer: { Text(model.preferences.style.summary) }
                LimitsSection(limits: $model.preferences.limits, chips: model.table.startingChips)
            }
            .formStyle(.grouped)
            .navigationTitle("Checkdown")
            .safeAreaInset(edge: .bottom) {
                BigButton(title: "Start", symbol: "play.fill") { model.start() }
                    .accessibilityIdentifier("start")
                    .padding(.horizontal).padding(.vertical, 10)
                    .background(.bar)
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $isPlayingManually) { ManualTableView() }
        #endif
    }
}

private struct TableRow: View {
    let table: EnvironmentInfo
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle").foregroundStyle(isSelected ? Color.felt : .secondary).font(.title3)
            VStack(alignment: .leading, spacing: 3) {
                Text(table.name).font(.headline)
                Text(table.summary).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct LimitsSection: View {
    @Binding var limits: SessionLimits
    let chips: Int

    var body: some View {
        Section {
            Stepper("Hands: \(limits.maximumHands)", value: $limits.maximumHands, in: SessionLimits.handsRange, step: limits.maximumHands < 10 ? 1 : 5)
            Stepper("Minutes: \(limits.maximumMinutes)", value: $limits.maximumMinutes, in: SessionLimits.minutesRange, step: limits.maximumMinutes < 10 ? 1 : 5)
            OptionalAmount(title: "Loss limit", amount: $limits.maximumLoss, suggestion: chips / 2, step: chips / 20)
            OptionalAmount(title: "Win target", amount: $limits.winTarget, suggestion: chips / 2, step: chips / 20)
            OptionalAmount(title: "Largest bet", amount: $limits.largestBet, suggestion: chips / 10, step: chips / 100)
            VStack(alignment: .leading) {
                Text("Pause before each action: \(limits.secondsBetweenActions.formatted(.number.precision(.fractionLength(1)))) seconds")
                Slider(value: $limits.secondsBetweenActions, in: 0.5...5, step: 0.5) { Text("Pause before each action") }.labelsHidden()
            }
        } header: { Text("When to stop") } footer: { Text("The session ends as soon as it reaches any of these. All chips are play money.") }
    }
}

private struct OptionalAmount: View {
    let title: String
    @Binding var amount: Int?
    let suggestion: Int
    let step: Int

    var body: some View {
        Toggle(title, isOn: Binding(get: { amount != nil }, set: { amount = $0 ? suggestion : nil }))
        if let value = amount {
            Stepper("\(value) chips", value: Binding(get: { value }, set: { amount = $0 }), in: step...(suggestion * 20), step: step)
        }
    }
}

/// The Practice Table without the automatic player. Checkdown for Mac can also play this through iPhone Mirroring.
struct ManualTableView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("You are playing").font(.headline).foregroundStyle(.white)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.bordered).tint(.white)
            }
            .padding(.horizontal).padding(.vertical, 8)
            PracticeTableView(screen: model.practice)
        }
        .background(Color.feltDark)
    }
}
