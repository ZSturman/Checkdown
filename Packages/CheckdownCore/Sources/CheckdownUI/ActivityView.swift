import SwiftUI
import SessionKit

/// Everything the player did and why, newest first.
struct ActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirmingClear = false

    var body: some View {
        let log = model.session.log
        NavigationStack {
            Group {
                if log.entries.isEmpty {
                    ContentUnavailableView("Nothing yet", systemImage: "list.bullet.rectangle", description: Text("Start a session and each decision appears here with its reason."))
                } else {
                    List(log.entries.reversed()) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: symbol(entry.kind)).foregroundStyle(color(entry.kind)).frame(width: 22).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.text)
                                Text(entry.date, format: .dateTime.month().day().hour().minute().second()).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .navigationTitle("Activity")
            .toolbar {
                ToolbarItem { ShareLink(item: model.report, subject: Text("Checkdown report")) { Label("Share report", systemImage: "square.and.arrow.up") } }
                ToolbarItem { Button("Clear", systemImage: "trash") { isConfirmingClear = true }.disabled(log.entries.isEmpty || model.session.phase.isActive) }
            }
            .confirmationDialog("Delete all activity?", isPresented: $isConfirmingClear) { Button("Delete All", role: .destructive) { log.clear() } }
        }
    }

    private func symbol(_ kind: ActivityEntry.Kind) -> String {
        switch kind {
        case .session: "play.circle"
        case .table: "suit.spade"
        case .decision: "lightbulb"
        case .action: "hand.tap"
        case .result: "flag.checkered"
        case .warning: "exclamationmark.triangle"
        case .problem: "xmark.octagon"
        }
    }

    private func color(_ kind: ActivityEntry.Kind) -> Color {
        switch kind {
        case .warning: .orange
        case .problem: .red
        case .action, .result: .felt
        default: .secondary
        }
    }
}
