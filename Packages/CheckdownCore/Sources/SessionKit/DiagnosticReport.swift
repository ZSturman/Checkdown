import Foundation

/// A plain-text report the person can read before choosing to share it. It holds no account details or identifiers.
public enum DiagnosticReport {
    @MainActor public static func text(session: SessionController, limits: SessionLimits, appVersion: String, system: String,
                                       date: Date = .now) -> String {
        let stats = session.statistics
        var lines = [
            "Checkdown report", "Created: \(date.formatted(.iso8601))", "App: \(appVersion)", "System: \(system)", "",
            "Table: \(session.environmentName ?? "none yet")", "Status: \(session.status)",
            "Hands: \(stats.hands)", "Chips won or lost: \(stats.net)", "Actions: \(stats.actions)",
            "Reconnected: \(stats.recoveries)", "Actions not accepted: \(stats.rejectedActions)",
            "Actions changed by safety checks: \(stats.changedActions)", "Screens it could not read: \(stats.unknownScreens)", "",
            "Limits: \(limits.maximumHands) hands, \(limits.maximumMinutes) minutes, loss \(limits.maximumLoss.map(String.init) ?? "off"), "
                + "win \(limits.winTarget.map(String.init) ?? "off"), largest bet \(limits.largestBet.map(String.init) ?? "off")", "",
            "Activity (newest last)",
        ]
        if case .stopped(let reason) = session.phase { lines += reason.steps.map { "Suggested: \($0)" } }
        lines += session.log.entries.suffix(500).map { "\($0.date.formatted(.iso8601))  [\($0.kind.rawValue)]  \($0.text)" }
        return lines.joined(separator: "\n") + "\n"
    }
}
