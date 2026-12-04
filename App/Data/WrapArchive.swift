import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// A finished recap built on the Mac and sent to the iPhone (`.textwrap`, JSON inside).
    static let textWrap = UTType(exportedAs: "dev.nathancoleman.textwrap")
}

struct WrapFile: Codable {
    var version = 1
    var createdAt = Date()
    var stats: WrappedStats
}

enum WrapArchive {
    static func data(for stats: WrappedStats) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(WrapFile(stats: stats))
    }

    static func read(_ url: URL) throws -> WrappedStats {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var stats = try decoder.decode(WrapFile.self, from: Data(contentsOf: url)).stats
        stats.id = UUID()
        return stats
    }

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
