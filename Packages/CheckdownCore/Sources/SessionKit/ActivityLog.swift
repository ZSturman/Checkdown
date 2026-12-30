import Foundation
import Observation

public struct ActivityEntry: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable { case session, table, decision, action, result, warning, problem }
    public var id = UUID()
    public var date: Date
    public var kind: Kind
    public var text: String
}

/// What happened, in plain words. Kept on this device only.
@MainActor @Observable public final class ActivityLog {
    public private(set) var entries: [ActivityEntry] = []
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private let limit: Int
    @ObservationIgnored private var linesInFile = 0

    /// Pass nil to keep the log in memory only.
    public init(file: URL?, limit: Int = 2000) {
        self.file = file
        self.limit = limit
        guard let file, let data = try? Data(contentsOf: file) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let lines = data.split(separator: UInt8(ascii: "\n"))
        linesInFile = lines.count
        // A line cut short by a crash is skipped; the rest of the log is still good.
        entries = lines.suffix(limit).compactMap { try? decoder.decode(ActivityEntry.self, from: $0) }
    }

    public static var defaultFile: URL {
        URL.applicationSupportDirectory.appending(path: "Checkdown/activity.jsonl")
    }

    public func add(_ kind: ActivityEntry.Kind, _ text: String, date: Date = .now) {
        let entry = ActivityEntry(date: date, kind: kind, text: text)
        entries.append(entry)
        if entries.count > limit { entries.removeFirst(entries.count - limit) }
        save(entry)
    }

    public func clear() {
        entries = []
        linesInFile = 0
        if let file { try? FileManager.default.removeItem(at: file) }
    }

    private func save(_ entry: ActivityEntry) {
        guard let file else { return }
        do {
            if linesInFile >= limit * 2 || !FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try entries.reduce(into: Data()) { $0.append(try Self.line($1)) }.write(to: file, options: .atomic)
                linesInFile = entries.count
            } else {
                let handle = try FileHandle(forWritingTo: file)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Self.line(entry))
                linesInFile += 1
            }
        } catch {
            // A full disk must not interrupt a session. The entry is still shown on screen.
        }
    }

    private static func line(_ entry: ActivityEntry) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(entry) + Data("\n".utf8)
    }
}
