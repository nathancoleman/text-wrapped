import Foundation
import SQLite3

struct Conversation: Identifiable, Hashable, Sendable {
    var id: String
    var chatIDs: [Int64]
    var handles: [String]
    var groupName: String
    var title: String
    var messageCount: Int
    var firstDate: Date?
    var lastDate: Date?
    /// The group photo set in Messages, relative to the Attachments folder.
    var groupPhotoPath: String? = nil
    /// The phone numbers / emails as Messages stores them, for opening the thread in Messages.
    var addresses: [String] = []

    var isGroup: Bool { handles.count > 1 }
}

enum MessagesDatabaseError: LocalizedError {
    case cannotOpen(String)
    case notMessagesDatabase
    case query(String)

    var errorDescription: String? {
        switch self {
        case .cannotOpen(let msg): "Couldn't open the file: \(msg)"
        case .notMessagesDatabase: "That file isn't a Messages database. Pick chat.db from your Mac or sms.db from an iPhone backup."
        case .query(let msg): "Couldn't read the database: \(msg)"
        }
    }
}

/// Read-only access to a copy of the Messages database (`chat.db` on a Mac, `sms.db` in an iPhone backup).
final class MessagesDatabase: @unchecked Sendable {
    private var db: OpaquePointer?
    private let messageColumns: Set<String>
    private let hasAttachmentTables: Bool
    private let chatColumns: Set<String>

    init(url: URL) throws {
        let path = url.path(percentEncoded: true)
        // immutable=1 lets SQLite read a WAL-mode file without -wal/-shm siblings or write access.
        let uri = "file:\(path)?immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            sqlite3_close(db)
            db = nil
            throw MessagesDatabaseError.cannotOpen(msg)
        }

        var tables = Set<String>()
        var columns = Set<String>()
        var chatCols = Set<String>()
        do {
            try Self.run(db, "SELECT name FROM sqlite_master WHERE type = 'table'") { tables.insert(Self.string($0, 0)) }
            try Self.run(db, "PRAGMA table_info(message)") { columns.insert(Self.string($0, 1)) }
            try Self.run(db, "PRAGMA table_info(chat)") { chatCols.insert(Self.string($0, 1)) }
        } catch {
            sqlite3_close(db)
            throw MessagesDatabaseError.notMessagesDatabase
        }
        guard ["message", "chat", "chat_message_join", "handle", "chat_handle_join"].allSatisfy(tables.contains) else {
            sqlite3_close(db)
            throw MessagesDatabaseError.notMessagesDatabase
        }
        messageColumns = columns
        chatColumns = chatCols
        hasAttachmentTables = tables.contains("attachment") && tables.contains("message_attachment_join")
    }

    deinit { sqlite3_close(db) }

    func conversations() throws -> [Conversation] {
        struct Row { var identifier: String; var name: String; var count: Int; var first: Int64; var last: Int64; var properties: Data? }
        var rows: [Int64: Row] = [:]
        let properties = chatColumns.contains("properties") ? "c.properties" : "NULL"
        try Self.run(db, """
            SELECT c.ROWID, IFNULL(c.chat_identifier, ''), IFNULL(c.display_name, ''),
                   COUNT(*), MIN(m.date), MAX(m.date), \(properties)
            FROM chat c
            JOIN chat_message_join j ON j.chat_id = c.ROWID
            JOIN message m ON m.ROWID = j.message_id
            GROUP BY c.ROWID
            """) { stmt in
            rows[sqlite3_column_int64(stmt, 0)] = Row(
                identifier: Self.string(stmt, 1), name: Self.string(stmt, 2),
                count: Int(sqlite3_column_int64(stmt, 3)),
                first: sqlite3_column_int64(stmt, 4), last: sqlite3_column_int64(stmt, 5), properties: Self.blob(stmt, 6))
        }

        // Group photos: chat.properties is a plist whose groupPhotoGuid names an attachment.
        var groupPhotoGUIDs: [Int64: String] = [:]
        for (chatID, row) in rows {
            guard let data = row.properties,
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  let guid = plist["groupPhotoGuid"] as? String, !guid.isEmpty else { continue }
            groupPhotoGUIDs[chatID] = guid
        }
        var attachmentPaths: [String: String] = [:]
        if hasAttachmentTables, !groupPhotoGUIDs.isEmpty {
            let guids = Array(Set(groupPhotoGUIDs.values))
            let list = guids.map { "'" + $0.replacingOccurrences(of: "'", with: "''") + "'" }.joined(separator: ",")
            try? Self.run(db, "SELECT guid, IFNULL(filename, '') FROM attachment WHERE guid IN (\(list))") { stmt in
                let filename = Self.string(stmt, 1)
                if let range = filename.range(of: "Attachments/") { attachmentPaths[Self.string(stmt, 0)] = String(filename[range.upperBound...]) }
            }
        }

        var handlesByChat: [Int64: Set<String>] = [:]
        var addressesByChat: [Int64: Set<String>] = [:]
        try Self.run(db, "SELECT chj.chat_id, h.id FROM chat_handle_join chj JOIN handle h ON h.ROWID = chj.handle_id") { stmt in
            let raw = Self.string(stmt, 1)
            handlesByChat[sqlite3_column_int64(stmt, 0), default: []].insert(Handle.normalize(raw))
            addressesByChat[sqlite3_column_int64(stmt, 0), default: []].insert(raw)
        }

        // iMessage and SMS threads with the same people are separate chats; merge them.
        var merged: [String: Conversation] = [:]
        for (chatID, row) in rows {
            var handles = handlesByChat[chatID].map { Array($0).sorted() } ?? []
            if handles.isEmpty { handles = [Handle.normalize(row.identifier)] }
            let key = handles.count > 1 ? "g:\(row.name)|\(handles.joined(separator: ","))" : "p:\(handles[0])"
            let first = Self.date(fromAppleTime: row.first)
            let last = Self.date(fromAppleTime: row.last)
            if var existing = merged[key] {
                existing.chatIDs.append(chatID)
                existing.messageCount += row.count
                existing.firstDate = min(existing.firstDate ?? first, first)
                existing.lastDate = max(existing.lastDate ?? last, last)
                if existing.addresses.isEmpty { existing.addresses = Array(addressesByChat[chatID] ?? []).sorted() }
                if existing.groupPhotoPath == nil { existing.groupPhotoPath = groupPhotoGUIDs[chatID].flatMap { attachmentPaths[$0] } }
                merged[key] = existing
            } else {
                merged[key] = Conversation(
                    id: key, chatIDs: [chatID], handles: handles, groupName: row.name, title: row.name,
                    messageCount: row.count, firstDate: first, lastDate: last,
                    groupPhotoPath: groupPhotoGUIDs[chatID].flatMap { attachmentPaths[$0] },
                    addresses: Array(addressesByChat[chatID] ?? []).sorted())
            }
        }
        return merged.values.sorted { $0.messageCount > $1.messageCount }
    }

    func messages(in conversation: Conversation) throws -> [ChatMessage] {
        let placeholders = conversation.chatIDs.map { _ in "?" }.joined(separator: ",")
        let photos = try photoPaths(chatIDs: conversation.chatIDs, placeholders: placeholders)
        return try fetch(where: "j.chat_id IN (\(placeholders))", bind: conversation.chatIDs, photos: photos, capacity: conversation.messageCount)
            .map(\.message)
    }

    /// Every message in a date range, across all threads, tagged with its chat.
    func messages(from start: Date, to end: Date) throws -> [(chatID: Int64, message: ChatMessage)] {
        // Older databases store seconds, newer ones nanoseconds since 2001; match either.
        let s = Int64(start.timeIntervalSinceReferenceDate), e = Int64(end.timeIntervalSinceReferenceDate)
        return try fetch(where: "((m.date >= ? AND m.date < ?) OR (m.date >= ? AND m.date < ?))",
                         bind: [s, e, s * 1_000_000_000, e * 1_000_000_000], photos: [:], capacity: 50_000)
    }

    /// Each chat's last message before a date (to spot people you got back in touch with).
    func lastMessageDates(before date: Date) throws -> [Int64: Date] {
        let s = Int64(date.timeIntervalSinceReferenceDate)
        var result: [Int64: Date] = [:]
        try Self.run(db, """
            SELECT j.chat_id, MAX(m.date) FROM chat_message_join j JOIN message m ON m.ROWID = j.message_id
            WHERE m.date < ? OR (m.date > 100000000000 AND m.date < ?)
            GROUP BY j.chat_id
            """, bind: [s, s * 1_000_000_000]) { stmt in
            let raw = sqlite3_column_int64(stmt, 1)
            // Mixed units: keep only values that are actually before the cutoff once converted.
            let d = Self.date(fromAppleTime: raw)
            if d < date { result[sqlite3_column_int64(stmt, 0)] = d }
        }
        return result
    }

    private func fetch(where condition: String, bind: [Int64], photos photosByMessage: [Int64: [String]], capacity: Int) throws -> [(chatID: Int64, message: ChatMessage)] {
        let body = messageColumns.contains("attributedBody") ? "m.attributedBody" : "NULL"
        let assoc = messageColumns.contains("associated_message_type") ? "m.associated_message_type" : "0"
        let itemType = messageColumns.contains("item_type") ? "m.item_type" : "0"
        let attach = messageColumns.contains("cache_has_attachments") ? "m.cache_has_attachments" : "0"
        let guid = messageColumns.contains("guid") ? "IFNULL(m.guid, '')" : "''"
        let assocGUID = messageColumns.contains("associated_message_guid") ? "IFNULL(m.associated_message_guid, '')" : "''"
        let dateRead = messageColumns.contains("date_read") ? "IFNULL(m.date_read, 0)" : "0"
        let dateEdited = messageColumns.contains("date_edited") ? "IFNULL(m.date_edited, 0)" : "0"
        let dateRetracted = messageColumns.contains("date_retracted") ? "IFNULL(m.date_retracted, 0)" : "0"
        let sql = """
            SELECT m.ROWID, m.date, m.is_from_me, IFNULL(h.id, ''), m.text, \(body), \(assoc), \(attach), \(itemType), \(guid), \(assocGUID), \(dateRead), \(dateEdited), \(dateRetracted), MIN(j.chat_id)
            FROM chat_message_join j
            JOIN message m ON m.ROWID = j.message_id
            LEFT JOIN handle h ON h.ROWID = m.handle_id
            WHERE \(condition)
            GROUP BY m.ROWID
            ORDER BY m.date
            """

        var result: [(chatID: Int64, message: ChatMessage)] = []
        result.reserveCapacity(capacity)
        try Self.run(db, sql, bind: bind) { stmt in
            guard sqlite3_column_int64(stmt, 8) == 0 else { return } // group renames, member changes
            let assocType = Int(sqlite3_column_int64(stmt, 6))
            if assocType >= 3000 { return } // removed tapbacks

            var text = Self.optionalString(stmt, 4) ?? ""
            if text.isEmpty, let blob = Self.blob(stmt, 5) {
                text = AttributedBodyDecoder.text(from: blob) ?? ""
            }
            text = text.replacingOccurrences(of: "\u{FFFC}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)

            let hasAttachment = sqlite3_column_int64(stmt, 7) != 0
            var reaction = Reaction(rawValue: assocType)
            var reactsTo: String?
            if reaction != nil {
                // "p:0/GUID" (part 0 of GUID) or "bp:GUID".
                let assoc = Self.string(stmt, 10)
                if let slash = assoc.firstIndex(of: "/") {
                    reactsTo = String(assoc[assoc.index(after: slash)...])
                } else if let colon = assoc.firstIndex(of: ":") {
                    reactsTo = String(assoc[assoc.index(after: colon)...])
                }
            } else if assocType == 0, let fallback = Reaction.fromFallbackText(text) {
                reaction = fallback
                text = Reaction.quotedText(text) ?? ""
            }
            let photos = photosByMessage[sqlite3_column_int64(stmt, 0)] ?? []
            let unsent = sqlite3_column_int64(stmt, 13) != 0
            if reaction == nil, text.isEmpty, !hasAttachment, photos.isEmpty, !unsent { return }
            let readRaw = sqlite3_column_int64(stmt, 11)

            let fromMe = sqlite3_column_int64(stmt, 2) != 0
            result.append((sqlite3_column_int64(stmt, 14), ChatMessage(
                guid: Self.string(stmt, 9),
                date: Self.date(fromAppleTime: sqlite3_column_int64(stmt, 1)),
                isFromMe: fromMe,
                sender: fromMe ? "" : Handle.normalize(Self.string(stmt, 3)),
                text: text,
                reaction: reaction,
                hasAttachment: hasAttachment || !photos.isEmpty,
                reactsTo: reactsTo,
                photos: reaction == nil ? photos : [],
                dateRead: readRaw > 0 ? Self.date(fromAppleTime: readRaw) : nil,
                edited: sqlite3_column_int64(stmt, 12) != 0 ? true : nil,
                unsent: unsent ? true : nil)))
        }
        return result
    }

    /// Image attachments per message ROWID, as paths relative to the Attachments folder.
    private func photoPaths(chatIDs: [Int64], placeholders: String) throws -> [Int64: [String]] {
        guard hasAttachmentTables else { return [:] }
        var result: [Int64: [String]] = [:]
        try Self.run(db, """
            SELECT maj.message_id, IFNULL(a.filename, ''), IFNULL(a.mime_type, '')
            FROM message_attachment_join maj
            JOIN attachment a ON a.ROWID = maj.attachment_id
            WHERE maj.message_id IN (SELECT message_id FROM chat_message_join WHERE chat_id IN (\(placeholders)))
            ORDER BY maj.attachment_id
            """, bind: chatIDs) { stmt in
            let filename = Self.string(stmt, 1)
            let mime = Self.string(stmt, 2).lowercased()
            let ext = (filename as NSString).pathExtension.lowercased()
            guard mime.hasPrefix("image/") || ["jpg", "jpeg", "heic", "png"].contains(ext), mime != "image/gif",
                  let range = filename.range(of: "Attachments/") else { return }
            result[sqlite3_column_int64(stmt, 0), default: []].append(String(filename[range.upperBound...]))
        }
        return result
    }

    // MARK: - Live database (macOS)

    enum Access { case ok, denied, missing }

    /// The Messages folder is protected by Full Disk Access; a denied open fails with EPERM.
    static func checkReadable(_ url: URL) -> Access {
        let fd = Darwin.open(url.path, O_RDONLY)
        if fd >= 0 {
            close(fd)
            return .ok
        }
        return errno == ENOENT ? .missing : .denied
    }

    /// Copies a live (WAL-mode, in-use) database into a standalone file with SQLite's online backup API,
    /// so the snapshot includes messages still sitting in the write-ahead log.
    static func snapshot(from source: URL, to destination: URL) throws {
        var src: OpaquePointer?
        var dst: OpaquePointer?
        defer {
            sqlite3_close(src)
            sqlite3_close(dst)
        }
        guard sqlite3_open_v2(source.path, &src, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw MessagesDatabaseError.cannotOpen(src.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error")
        }
        try? FileManager.default.removeItem(at: destination)
        guard sqlite3_open(destination.path, &dst) == SQLITE_OK else {
            throw MessagesDatabaseError.cannotOpen(dst.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error")
        }
        guard let backup = sqlite3_backup_init(dst, "main", src, "main") else {
            throw MessagesDatabaseError.query(String(cString: sqlite3_errmsg(dst)))
        }
        let rc = sqlite3_backup_step(backup, -1)
        sqlite3_backup_finish(backup)
        guard rc == SQLITE_DONE else { throw MessagesDatabaseError.query(String(cString: sqlite3_errstr(rc))) }
    }

    // MARK: - SQLite helpers

    /// chat.db stores dates as seconds (older) or nanoseconds (newer) since 2001-01-01.
    static func date(fromAppleTime value: Int64) -> Date {
        let seconds = value > 100_000_000_000 ? Double(value) / 1_000_000_000 : Double(value)
        return Date(timeIntervalSinceReferenceDate: seconds)
    }

    private static func run(_ db: OpaquePointer?, _ sql: String, bind: [Int64] = [], row: (OpaquePointer) -> Void) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw MessagesDatabaseError.query(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        for (i, value) in bind.enumerated() { sqlite3_bind_int64(stmt, Int32(i + 1), value) }
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW { row(stmt) } else if rc == SQLITE_DONE { break } else {
                throw MessagesDatabaseError.query(String(cString: sqlite3_errmsg(db)))
            }
        }
    }

    private static func string(_ stmt: OpaquePointer, _ col: Int32) -> String {
        optionalString(stmt, col) ?? ""
    }

    private static func optionalString(_ stmt: OpaquePointer, _ col: Int32) -> String? {
        guard let cString = sqlite3_column_text(stmt, col) else { return nil }
        return String(cString: cString)
    }

    private static func blob(_ stmt: OpaquePointer, _ col: Int32) -> Data? {
        guard let ptr = sqlite3_column_blob(stmt, col) else { return nil }
        let count = Int(sqlite3_column_bytes(stmt, col))
        return count > 0 ? Data(bytes: ptr, count: count) : nil
    }
}

extension Conversation {
    /// Messages keeps a separate sender (and often a separate thread) per phone number and email.
    /// `canonical` maps every handle of one contact to a single handle, so the same person, or the
    /// same group of people, becomes one thread.
    static func mergedByPerson(_ list: [Conversation], canonical: (String) -> String) -> [Conversation] {
        var merged: [String: Conversation] = [:]
        for var c in list {
            let people = Array(Set(c.handles.map(canonical))).sorted()
            let key = people.count > 1 ? "g:\(c.groupName)|\(people.joined(separator: ","))" : "p:\(people.first ?? c.id)"
            c.handles = people
            c.id = key
            guard var e = merged[key] else { merged[key] = c; continue }
            if people.count <= 1, c.messageCount > e.messageCount {
                // One-on-one: open the busier of the person's threads in Messages, not a group of both addresses.
                e.addresses = c.addresses
            } else if people.count > 1 {
                e.addresses = Array(Set(e.addresses + c.addresses)).sorted()
            }
            e.chatIDs += c.chatIDs
            e.messageCount += c.messageCount
            e.firstDate = [e.firstDate, c.firstDate].compactMap { $0 }.min()
            e.lastDate = [e.lastDate, c.lastDate].compactMap { $0 }.max()
            if e.groupPhotoPath == nil { e.groupPhotoPath = c.groupPhotoPath }
            if e.groupName.isEmpty { e.groupName = c.groupName }
            merged[key] = e
        }
        return merged.values.sorted { $0.messageCount > $1.messageCount }
    }
}
