import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case empty
        case loading(String)
        case ready
        case failed(String)
        /// macOS: the app needs Full Disk Access to read ~/Library/Messages.
        case needsAccess
    }

    var phase: Phase = .empty
    var conversations: [Conversation] = []
    private var database: MessagesDatabase?
    private var attachmentsRoot: URL?
    private var avatarCache: [String: [Data]] = [:]
    /// iOS: wraps received from the Mac app.
    var savedWraps: [URL] = []
    #if os(macOS)
    let remote = RemoteServer()
    #else
    let remote = RemoteClient()
    #endif
    private let contacts = ContactResolver()

    #if os(iOS)
    nonisolated static var storedURL: URL { URL.documentsDirectory.appending(path: "chat.db") }
    nonisolated static var storedAttachments: URL { URL.documentsDirectory.appending(path: "Attachments") }
    nonisolated static var wrapsDirectory: URL { URL.documentsDirectory.appending(path: "Wraps") }
    #else
    nonisolated static var storedURL: URL { URL.applicationSupportDirectory.appending(path: "TextWrapped/chat.db") }
    nonisolated static var liveURL: URL { FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Messages/chat.db") }
    #endif

    var hasImport: Bool { database != nil }

    func start() async {
        #if os(macOS)
        remote.start(model: self)
        await refreshLocal()
        #else
        loadSavedWraps()
        remote.connect()
        guard database == nil, FileManager.default.fileExists(atPath: Self.storedURL.path) else { return }
        await open(Self.storedURL)
        #endif
    }

    func importFile(_ url: URL) async {
        phase = .loading("Copying your messages…")
        let dest = Self.storedURL
        do {
            try await Task.detached(priority: .userInitiated) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let fm = FileManager.default
                try? fm.removeItem(at: dest)
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                    // A folder holding chat.db (or sms.db) and, optionally, its Attachments folder.
                    guard let db = ["chat.db", "sms.db"].map({ url.appending(path: $0) }).first(where: { fm.fileExists(atPath: $0.path) }) else {
                        throw MessagesDatabaseError.notMessagesDatabase
                    }
                    try fm.copyItem(at: db, to: dest)
                    #if os(iOS)
                    try? fm.removeItem(at: Self.storedAttachments)
                    let attachments = url.appending(path: "Attachments")
                    if fm.fileExists(atPath: attachments.path) { try fm.copyItem(at: attachments, to: Self.storedAttachments) }
                    #endif
                } else {
                    try fm.copyItem(at: url, to: dest)
                }
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                var mutable = dest
                try? mutable.setResourceValues(values)
            }.value
            database = nil
            await open(dest)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func open(_ url: URL, attachments: URL? = nil) async {
        phase = .loading("Reading your threads…")
        #if os(iOS)
        attachmentsRoot = FileManager.default.fileExists(atPath: Self.storedAttachments.path) ? Self.storedAttachments : nil
        #else
        attachmentsRoot = attachments
        #endif
        await contacts.load()
        do {
            let (db, list) = try await Task.detached(priority: .userInitiated) {
                let db = try MessagesDatabase(url: url)
                return (db, try db.conversations())
            }.value
            database = db
            conversations = list.map { conversation in
                var c = conversation
                c.title = title(for: c)
                return c
            }
            phase = .ready
        } catch {
            try? FileManager.default.removeItem(at: url)
            phase = .failed(error.localizedDescription)
        }
    }

    #if os(macOS)
    /// Snapshots the live Messages database on this Mac and opens the snapshot.
    func refreshLocal() async {
        // `-demoOnly YES` serves just the demo thread, without Full Disk Access (for testing remote control).
        if UserDefaults.standard.bool(forKey: "demoOnly") {
            var demo = DemoThread.conversation
            demo.messageCount = await Task.detached { DemoThread.messages().count }.value
            conversations = [demo]
            phase = .ready
            return
        }
        phase = .loading("Reading Messages on this Mac…")
        let src = Self.liveURL
        let dest = Self.storedURL
        let access = await Task.detached { MessagesDatabase.checkReadable(src) }.value
        switch access {
        case .denied:
            phase = .needsAccess
            return
        case .missing:
            phase = .failed("There's no Messages history on this Mac. Turn on Messages in iCloud, or import a chat.db file.")
            return
        case .ok:
            break
        }
        do {
            try await Task.detached(priority: .userInitiated) {
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try MessagesDatabase.snapshot(from: src, to: dest)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                var mutable = dest
                try? mutable.setResourceValues(values)
            }.value
            database = nil
            await open(dest, attachments: src.deletingLastPathComponent().appending(path: "Attachments"))
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Builds a `.textwrap` file with photos embedded, to send to an iPhone.
    func makeWrapFile(_ stats: WrappedStats) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            var portable = stats
            portable.embedPhotos()
            return try WrapArchive.writeTemporary(portable)
        }.value
    }
    #endif

    #if os(iOS)
    func loadSavedWraps() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: Self.wrapsDirectory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        savedWraps = urls.filter { $0.pathExtension == "textwrap" }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
    }

    /// Saves a wrap opened from AirDrop, Files, or Messages into the library and returns it.
    func receiveWrap(_ url: URL) async throws -> WrappedStats {
        let dir = Self.wrapsDirectory
        let saved = try await Task.detached(priority: .userInitiated) { () -> URL in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let fm = FileManager.default
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            if url.deletingLastPathComponent().standardizedFileURL == dir.standardizedFileURL { return url }
            let dest = dir.appending(path: url.lastPathComponent)
            try? fm.removeItem(at: dest)
            try fm.copyItem(at: url, to: dest)
            if url.path.contains("/Inbox/") { try? fm.removeItem(at: url) }
            return dest
        }.value
        loadSavedWraps()
        return try await openWrap(saved)
    }

    /// Saves a wrap the Mac sent over the network and returns where it landed.
    func saveWrap(_ data: Data, named title: String) throws -> URL {
        try FileManager.default.createDirectory(at: Self.wrapsDirectory, withIntermediateDirectories: true)
        let safe = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let url = Self.wrapsDirectory.appending(path: "\(safe).textwrap")
        try data.write(to: url, options: .atomic)
        loadSavedWraps()
        return url
    }

    func openWrap(_ url: URL) async throws -> WrappedStats {
        try await Task.detached(priority: .userInitiated) { try WrapArchive.read(url) }.value
    }

    func deleteWrap(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        loadSavedWraps()
    }
    #endif

    /// The photos Messages would show for a thread: its group photo, else up to two contact photos.
    func threadAvatars(for conversation: Conversation) async -> [Data] {
        if let cached = avatarCache[conversation.id] { return cached }
        let contacts = contacts, root = attachmentsRoot
        let result = await Task.detached(priority: .utility) { () -> [Data] in
            if conversation.id == DemoThread.conversation.id {
                return DemoThread.avatar("😎", 0xFF4F8B, 0xFFB86B).map { [$0] } ?? []
            }
            if let path = conversation.groupPhotoPath, let root {
                let fm = FileManager.default
                if let url = [root.appending(path: path), root.appending(path: path + ".jpg")].first(where: { fm.fileExists(atPath: $0.path) }),
                   let data = PhotoLoader.jpegData(url, maxPixel: 160) {
                    return [data]
                }
            }
            return conversation.handles.lazy.compactMap { contacts.thumbnail(for: $0) }
                .prefix(2).compactMap { PhotoLoader.jpegData($0, maxPixel: 160) }
        }.value
        avatarCache[conversation.id] = result
        return result
    }

    func wrapped(for conversation: Conversation) async throws -> WrappedStats {
        let contacts = contacts
        let isGroup = conversation.isGroup
        let title = conversation.title
        let otherName = isGroup ? title : contacts.firstName(for: conversation.handles.first ?? "")

        if conversation.id == DemoThread.conversation.id {
            return await Task.detached(priority: .userInitiated) {
                var stats = WrappedStats.compute(messages: DemoThread.messages(), title: DemoThread.name, otherName: DemoThread.name,
                                                 isGroup: false, nameFor: { _ in DemoThread.name })
                stats.resolvePhotos(root: DemoThread.preparePhotos())
                stats.avatars = [Avatar(name: "You", isMe: true, imageData: contacts.myPhoto() ?? DemoThread.avatar("🙂", 0x2B6BFF, 0x7FD1FF)),
                                 Avatar(name: DemoThread.name, isMe: false, imageData: DemoThread.avatar("😎", 0xFF4F8B, 0xFFB86B))]
                return stats
            }.value
        }

        guard let database else { throw MessagesDatabaseError.notMessagesDatabase }
        let root = attachmentsRoot
        return try await Task.detached(priority: .userInitiated) {
            let messages = try database.messages(in: conversation)
            var stats = WrappedStats.compute(messages: messages, title: title, otherName: otherName,
                                             isGroup: isGroup, nameFor: contacts.firstName(for:))
            stats.resolvePhotos(root: root)
            stats.avatars = [Avatar(name: "You", isMe: true, imageData: contacts.myPhoto())]
                + conversation.handles.prefix(4).map { Avatar(name: contacts.name(for: $0), isMe: false, imageData: contacts.photo(for: $0)) }
            return stats
        }.value
    }

    #if os(iOS)
    /// iOS can't read your own contact card, so you pick your photo once in the app.
    var hasMyPhoto: Bool { FileManager.default.fileExists(atPath: ContactResolver.myPhotoURL.path) }

    func setMyPhoto(_ data: Data?) {
        if let data, let jpeg = PhotoLoader.jpegData(data, maxPixel: 480) {
            try? jpeg.write(to: ContactResolver.myPhotoURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: ContactResolver.myPhotoURL)
        }
    }
    #endif

    func reset() {
        database = nil
        conversations = []
        try? FileManager.default.removeItem(at: Self.storedURL)
        phase = .empty
    }

    private func title(for c: Conversation) -> String {
        if !c.groupName.isEmpty { return c.groupName }
        if c.handles.count == 1 { return contacts.name(for: c.handles[0]) }
        let names = c.handles.map(contacts.firstName(for:))
        return names.count > 3 ? names.prefix(3).joined(separator: ", ") + " +\(names.count - 3)" : names.joined(separator: ", ")
    }
}
