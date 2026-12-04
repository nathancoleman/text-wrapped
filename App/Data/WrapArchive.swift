import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// A finished recap built on the Mac and sent to the iPhone (`.textwrap`, JSON inside).
    static let textWrap = UTType(exportedAs: "dev.nathancoleman.textwrap")
}

struct WrapFile: Codable {
    var version = 1
    var createdAt = Date()
    /// A thread's wrap...
    var stats: WrappedStats?
    /// ...or a whole year across every thread.
    var year: YearInText?
}

enum WrapContent {
    case thread(WrappedStats)
    case year(YearInText)
}

enum WrapArchiveError: LocalizedError {
    case empty
    var errorDescription: String? { "That file doesn't contain a wrap." }
}

enum WrapArchive {
    static func data(for stats: WrappedStats) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(WrapFile(stats: stats))
    }

    static func data(for year: YearInText) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(WrapFile(year: year))
    }

    static func content(_ url: URL) throws -> WrapContent {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file = try decoder.decode(WrapFile.self, from: Data(contentsOf: url))
        if var stats = file.stats {
            stats.id = UUID()
            return .thread(stats)
        }
        if var year = file.year {
            year.id = UUID()
            return .year(year)
        }
        throw WrapArchiveError.empty
    }

    /// A thread's wrap (throws for a year file).
    static func read(_ url: URL) throws -> WrappedStats {
        guard case .thread(let stats) = try content(url) else { throw WrapArchiveError.empty }
        return stats
    }

    static func fileName(for year: YearInText) -> String { "My \(year.year) in text.textwrap" }

    /// Writes the wrap to a temporary file named after the thread, ready to AirDrop or save.
    static func writeTemporary(_ stats: WrappedStats) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: "wraps-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appending(path: fileName(for: stats))
        try data(for: stats).write(to: url)
        return url
    }

    static func fileName(for stats: WrappedStats) -> String {
        let base = stats.isGroup ? stats.title : "You & \(stats.otherName)"
        let safe = base.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return "\(safe).textwrap"
    }
}

/// Opens a thread in the Messages app.
enum MessagesLink {
    static func url(for addresses: [String]) -> URL? {
        let clean = addresses.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !clean.isEmpty else { return nil }
        if clean.count == 1 {
            let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
            return URL(string: "sms:" + (clean[0].addingPercentEncoding(withAllowedCharacters: allowed) ?? clean[0]))
        }
        // Group threads: Messages opens (or starts) the conversation with everyone.
        var c = URLComponents()
        c.scheme = "sms"
        c.host = "open"
        c.queryItems = [URLQueryItem(name: "addresses", value: clean.joined(separator: ","))]
        return c.url
    }
}

/// Saved wraps, in Documents/Wraps: the Files app shows them under On My iPhone › Text Wrapped,
/// which is where the iMessage app picks them from.
enum WrapLibrary {
    static var directory: URL { URL.documentsDirectory.appending(path: "Wraps") }

    static func wraps() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return urls.filter { $0.pathExtension == "textwrap" }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
    }

    /// Older builds briefly used an App Group container; bring anything there back.
    static func migrate() {
        let fm = FileManager.default
        guard let group = fm.containerURL(forSecurityApplicationGroupIdentifier: "group.dev.nathancoleman.TextWrapped")?.appending(path: "Wraps"),
              let files = try? fm.contentsOfDirectory(at: group, includingPropertiesForKeys: nil) else { return }
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        for file in files where !fm.fileExists(atPath: directory.appending(path: file.lastPathComponent).path) {
            try? fm.moveItem(at: file, to: directory.appending(path: file.lastPathComponent))
        }
    }
}
