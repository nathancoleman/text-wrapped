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
    }

    var phase: Phase = .empty
    var conversations: [Conversation] = []
    private var database: MessagesDatabase?
    private let contacts = ContactResolver()

    static var storedURL: URL { URL.documentsDirectory.appending(path: "chat.db") }

    var hasImport: Bool { database != nil }

    func start() async {
        guard database == nil, FileManager.default.fileExists(atPath: Self.storedURL.path) else { return }
        await open(Self.storedURL)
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
                try fm.copyItem(at: url, to: dest)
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

    func open(_ url: URL) async {
        phase = .loading("Reading your threads…")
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

    func wrapped(for conversation: Conversation) async throws -> WrappedStats {
        let contacts = contacts
        let isGroup = conversation.isGroup
        let title = conversation.title
        let otherName = isGroup ? title : contacts.firstName(for: conversation.handles.first ?? "")

        if conversation.id == DemoThread.conversation.id {
            return await Task.detached(priority: .userInitiated) {
                WrappedStats.compute(messages: DemoThread.messages(), title: DemoThread.name, otherName: DemoThread.name,
                                     isGroup: false, nameFor: { _ in DemoThread.name })
            }.value
        }

        guard let database else { throw MessagesDatabaseError.notMessagesDatabase }
        return try await Task.detached(priority: .userInitiated) {
            let messages = try database.messages(in: conversation)
            return WrappedStats.compute(messages: messages, title: title, otherName: otherName,
                                        isGroup: isGroup, nameFor: contacts.firstName(for:))
        }.value
    }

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
