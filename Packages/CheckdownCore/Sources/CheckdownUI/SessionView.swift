import SwiftUI
import PokerKit
import PracticeTable
import SessionKit

/// A running session, and its summary when it ends.
struct SessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let session = model.session
        VStack(spacing: 0) {
            StatusHeader(session: session, limits: model.preferences.limits)
            if case .stopped(let reason) = session.phase {
                SummaryView(reason: reason, statistics: session.statistics)
                HStack {
                    BigButton(title: "Play again", symbol: "arrow.clockwise", color: .primary, isProminent: false) { model.start() }
                    BigButton(title: "Done", symbol: "checkmark") { dismiss() }.accessibilityIdentifier("done")
                }
                .padding()
            } else {
                Group {
                    if model.table == .practice { PracticeTableView(screen: model.practice).allowsHitTesting(false) }
                    else { TableSummary(session: session) }
                }
                .frame(maxHeight: .infinity)
                HStack {
                    BigButton(title: session.isStoppingAfterHand ? "Stopping…" : "Stop after hand", symbol: "flag.checkered", color: .primary, isProminent: false) { session.stopAfterHand() }
                        .disabled(session.isStoppingAfterHand)
                    BigButton(title: "Stop Now", symbol: "stop.fill", color: .red) { session.stopNow() }
                        .accessibilityIdentifier("stopNow")
                        .keyboardShortcut(.cancelAction)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal).padding(.vertical, 8)
            }
        }
        .interactiveDismissDisabled()
    }
}

private struct StatusHeader: View {
    let session: SessionController
    let limits: SessionLimits

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Circle().fill(color).frame(width: 11, height: 11).accessibilityHidden(true)
                Text(title).font(.headline).accessibilityIdentifier("phase")
                Spacer()
                Text(session.environmentName ?? "").font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                Text("Hand \(min(session.statistics.hands + (session.phase.isActive ? 1 : 0), limits.maximumHands)) of \(limits.maximumHands)")
                Spacer()
                Text("\(session.statistics.net >= 0 ? "+" : "")\(session.statistics.net) chips")
                Spacer()
                if let start = session.startedAt, session.phase.isActive { Text(start, style: .timer).accessibilityLabel("Time playing") }
            }
            .font(.subheadline).monospacedDigit()
            if session.phase.isActive {
                Text(session.decision?.reason ?? session.status).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal).padding(.vertical, 8)
        .accessibilityElement(children: .contain)
    }

    private var title: String {
        if session.isPaused, session.phase.isActive { return "Paused" }
        return switch session.phase {
        case .idle: "Ready"
        case .connecting: "Connecting"
        case .playing: "Playing"
        case .recovering(let attempt, let total): "Reconnecting (\(attempt) of \(total))"
        case .stopped: "Stopped"
        }
    }

    private var color: Color {
        switch session.phase {
        case .playing: .green
        case .connecting, .recovering: .orange
        case .stopped(let reason): reason.kind == .problem ? .red : .gray
        case .idle: .gray
        }
    }
}

private struct SummaryView: View {
    let reason: StopReason
    let statistics: SessionStatistics

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: reason.kind == .problem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 52)).foregroundStyle(reason.kind == .problem ? .orange : Color.felt).accessibilityHidden(true)
                Text(reason.title).font(.title3.bold()).multilineTextAlignment(.center).accessibilityIdentifier("stopReason")
                if !reason.steps.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("What to do").font(.headline)
                        ForEach(Array(reason.steps.enumerated()), id: \.offset) { Text("\($0.offset + 1). \($0.element)") }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding().background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
                }
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                    row("Hands played", "\(statistics.hands)")
                    row("Chips won or lost", "\(statistics.net >= 0 ? "+" : "")\(statistics.net)")
                    row("Actions taken", "\(statistics.actions)")
                    if statistics.recoveries > 0 { row("Times reconnected", "\(statistics.recoveries)") }
                }
                .frame(maxWidth: .infinity)
            }
            .padding().padding(.top, 24)
        }
    }

    private func row(_ name: String, _ value: String) -> some View {
        GridRow { Text(name).foregroundStyle(.secondary); Text(value).monospacedDigit().bold() }
    }
}

/// Shows the hand when the table itself is not on this screen.
private struct TableSummary: View {
    let session: SessionController

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            if let table = session.table {
                Text("Pot \(table.pot)").font(.title2.bold()).monospacedDigit()
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { index in
                        if table.board.indices.contains(index) { CardFace(card: table.board[index], width: 54) }
                        else { RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.3), style: .init(lineWidth: 1.5, dash: [5])).frame(width: 54, height: 76) }
                    }
                }
                Text("Your cards").font(.subheadline)
                HStack(spacing: 8) { ForEach(table.heroCards, id: \.self) { CardFace(card: $0, width: 78) } }
                if let decision = session.decision { Text(decision.action.summary).font(.title3.bold()).foregroundStyle(.yellow) }
            } else {
                ProgressView().tint(.white)
                Text(session.status).multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .background(Color.feltDark)
    }
}

struct CardFace: View {
    let card: Card
    let width: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.09).fill(.white)
            Text(card.rank.label).font(.system(size: width * 0.5, weight: .bold)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(width * 0.07)
            Text(card.suit.symbol + "\u{FE0E}").font(.system(size: width * 0.5)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(width * 0.05)
        }
        .foregroundStyle(card.suit.isRed ? Color(red: 0.81, green: 0.12, blue: 0.18) : .black)
        .frame(width: width, height: width * 1.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.spokenName)
    }
}
