import XCTest
@testable import TextWrapped

final class AttributedBodyDecoderTests: XCTestCase {
    private func archive(_ text: String) -> Data {
        var bytes = Array("\u{04}\u{0B}streamtyped".utf8) + [0x81, 0xE8, 0x03, 0x84, 0x01, 0x40, 0x84, 0x84, 0x84]
        bytes += [0x12] + Array("NSAttributedString".utf8) + [0x00, 0x84, 0x84, 0x08] + Array("NSObject".utf8) + [0x00, 0x85, 0x92, 0x84, 0x84, 0x84, 0x08]
        bytes += Array("NSString".utf8) + [0x01, 0x94, 0x84, 0x01, 0x2B]
        let utf8 = Array(text.utf8)
        if utf8.count < 0x80 {
            bytes += [UInt8(utf8.count)]
        } else {
            bytes += [0x81, UInt8(utf8.count & 0xFF), UInt8(utf8.count >> 8)]
        }
        return Data(bytes + utf8 + [0x86, 0x84, 0x02, 0x69, 0x49])
    }

    func testShortString() {
        XCTAssertEqual(AttributedBodyDecoder.text(from: archive("hello 👋")), "hello 👋")
    }

    func testLongString() {
        let long = String(repeating: "abcdefghij", count: 40)
        XCTAssertEqual(AttributedBodyDecoder.text(from: archive(long)), long)
    }

    func testGarbage() {
        XCTAssertNil(AttributedBodyDecoder.text(from: Data([1, 2, 3])))
    }
}

final class HandleTests: XCTestCase {
    func testNormalize() {
        XCTAssertEqual(Handle.normalize("+1 (555) 123-4567"), "5551234567")
        XCTAssertEqual(Handle.normalize("Someone@Example.com"), "someone@example.com")
        XCTAssertEqual(Handle.display("5551234567"), "(555) 123-4567")
    }

    func testAppleTime() {
        XCTAssertEqual(MessagesDatabase.date(fromAppleTime: 0), Date(timeIntervalSinceReferenceDate: 0))
        XCTAssertEqual(MessagesDatabase.date(fromAppleTime: 700_000_000_000_000_000).timeIntervalSinceReferenceDate, 700_000_000, accuracy: 1)
        XCTAssertEqual(MessagesDatabase.date(fromAppleTime: 700_000_000).timeIntervalSinceReferenceDate, 700_000_000)
    }
}

final class StatsTests: XCTestCase {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func msg(_ day: Int, _ hour: Int, _ minute: Int = 0, me: Bool, _ text: String, reaction: Reaction? = nil) -> ChatMessage {
        let date = cal.date(from: DateComponents(year: 2024, month: 1, day: day, hour: hour, minute: minute))!
        return ChatMessage(date: date, isFromMe: me, sender: me ? "" : "5551234567", text: text, reaction: reaction, hasAttachment: false)
    }

    func testCoreStats() {
        let messages = [
            msg(1, 9, me: true, "good morning pizza tonight? 🍕"),
            msg(1, 9, 5, me: false, "hahaha yes pizza 😂"),
            msg(1, 9, 6, me: false, "", reaction: .love),
            msg(2, 22, me: false, "love you"),
            msg(2, 22, 1, me: true, "love you too"),
            msg(3, 1, me: true, "pizza again"),
            msg(6, 12, me: false, "hey"),
        ]
        let s = WrappedStats.compute(messages: messages, title: "Alex", otherName: "Alex", isGroup: false, nameFor: { _ in "Alex" }, calendar: cal)

        XCTAssertEqual(s.total, 6)
        XCTAssertEqual(s.me.messages, 3)
        XCTAssertEqual(s.them.messages, 3)
        XCTAssertEqual(s.them.reactions[.love], 1)
        XCTAssertEqual(s.longestStreak?.days, 3)
        XCTAssertEqual(s.spanDays, 6)
        XCTAssertEqual(s.activeDays, 4)
        XCTAssertEqual(s.topWords.first?.label, "pizza")
        XCTAssertEqual(s.me.loveYous, 1)
        XCTAssertEqual(s.them.loveYous, 1)
        XCTAssertEqual(s.them.laughs, 2)
        XCTAssertEqual(s.me.lateNight, 1)
        XCTAssertEqual(s.them.medianReply, 300)
        XCTAssertEqual(s.me.starters + s.them.starters, 3)
        XCTAssertEqual(Set(s.topEmojis.map(\.label)), ["🍕", "😂"])
        XCTAssertEqual(s.firstMessageSender, "You")
    }

    func testFallbackReactionText() {
        XCTAssertEqual(Reaction.fromFallbackText("Loved “see you soon”"), .love)
        XCTAssertNil(Reaction.fromFallbackText("Loved it"))
    }

    func testDemoThreadProducesEveryPage() {
        let s = WrappedStats.compute(messages: DemoThread.messages(), title: "Alex", otherName: "Alex", isGroup: false, nameFor: { _ in "Alex" })
        XCTAssertGreaterThan(s.total, 1000)
        var withPhotos = s
        withPhotos.resolvePhotos(root: DemoThread.preparePhotos())
        XCTAssertEqual(withPhotos.pages.filter { if case .year = $0 { false } else { true } }.count, StoryPage.recap.count + 3)
        // One chapter per year, 2011 through this year, each with a moment.
        let years = withPhotos.pages.compactMap { if case .year(let y) = $0 { y } else { nil } }
        XCTAssertEqual(years.first, 2011)
        XCTAssertEqual(years.count, Calendar.current.component(.year, from: Date()) - 2011 + 1)
        XCTAssertTrue(withPhotos.chapters.allSatisfy { $0.moment != nil })
        XCTAssertGreaterThan(withPhotos.chapters.filter { $0.photoPath != nil }.count, 10)
        XCTAssertEqual(Set(years.map(Era.of(year:))), [.classic, .flat, .bold, .boldDark, .widget, .glass])
    }
}

import SQLite3

final class MessagesDatabaseTests: XCTestCase {
    func testReadsChatDBSchema() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "fixture-\(UUID().uuidString).db")
        defer { try? FileManager.default.removeItem(at: url) }
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        let ns: Int64 = 1_000_000_000
        let sql = """
            PRAGMA journal_mode=WAL;
            CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
            CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, chat_identifier TEXT, display_name TEXT, style INTEGER);
            CREATE TABLE chat_handle_join (chat_id INTEGER, handle_id INTEGER);
            CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
            CREATE TABLE message (ROWID INTEGER PRIMARY KEY, text TEXT, attributedBody BLOB, handle_id INTEGER, is_from_me INTEGER,
                date INTEGER, associated_message_type INTEGER, cache_has_attachments INTEGER, item_type INTEGER);
            INSERT INTO handle VALUES (1, '+15551234567'), (2, '5551234567'), (3, 'pal@example.com');
            INSERT INTO chat VALUES (1, '+15551234567', '', 45), (2, '5551234567', '', 45), (3, 'chat99', 'Crew', 43);
            INSERT INTO chat_handle_join VALUES (1, 1), (2, 2), (3, 1), (3, 3);
            INSERT INTO message VALUES
                (1, 'hi', NULL, 1, 0, \(700_000_000 * ns), 0, 0, 0),
                (2, NULL, X'\(hex(attributed: "from body"))', 0, 1, \(700_000_100 * ns), 0, 0, 0),
                (3, '', NULL, 0, 1, \(700_000_200 * ns), 2000, 0, 0),
                (4, '', NULL, 0, 1, \(700_000_300 * ns), 3000, 0, 0),
                (5, NULL, NULL, 1, 0, \(700_000_400 * ns), 0, 0, 1),
                (6, 'sms hello', NULL, 2, 0, \(700_000_500 * ns), 0, 0, 0),
                (7, 'group msg', NULL, 3, 0, \(700_000_600 * ns), 0, 0, 0);
            INSERT INTO chat_message_join VALUES (1,1),(1,2),(1,3),(1,4),(1,5),(2,6),(3,7);
            """
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK, String(cString: sqlite3_errmsg(db)))
        sqlite3_close(db)

        let database = try MessagesDatabase(url: url)
        let conversations = try database.conversations()
        XCTAssertEqual(conversations.count, 2)
        let person = try XCTUnwrap(conversations.first { !$0.isGroup })
        XCTAssertEqual(person.handles, ["5551234567"])
        XCTAssertEqual(Set(person.chatIDs), [1, 2])

        let messages = try database.messages(in: person)
        XCTAssertEqual(messages.map(\.text), ["hi", "from body", "", "sms hello"])
        XCTAssertEqual(messages[2].reaction, .love)
        XCTAssertTrue(messages[1].isFromMe)
        XCTAssertEqual(messages[0].sender, "5551234567")
    }

    func testSnapshotIncludesUncheckpointedWAL() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "snap-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let live = dir.appending(path: "live.db"), copy = dir.appending(path: "copy.db")

        // Keep a writer open so the row stays in the -wal file, like Messages does.
        var writer: OpaquePointer?
        sqlite3_open(live.path, &writer)
        defer { sqlite3_close(writer) }
        sqlite3_exec(writer, "PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0; CREATE TABLE t (x TEXT); INSERT INTO t VALUES ('fresh');", nil, nil, nil)

        XCTAssertEqual(MessagesDatabase.checkReadable(live), .ok)
        XCTAssertEqual(MessagesDatabase.checkReadable(dir.appending(path: "nope.db")), .missing)
        try MessagesDatabase.snapshot(from: live, to: copy)

        var db: OpaquePointer?
        sqlite3_open_v2("file:\(copy.path)?immutable=1", &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil)
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        sqlite3_prepare_v2(db, "SELECT x FROM t", -1, &stmt, nil)
        defer { sqlite3_finalize(stmt) }
        XCTAssertEqual(sqlite3_step(stmt), SQLITE_ROW)
        XCTAssertEqual(String(cString: sqlite3_column_text(stmt, 0)), "fresh")
    }

    func testReadsGroupPhoto() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "group-\(UUID().uuidString).db")
        defer { try? FileManager.default.removeItem(at: url) }
        let plist = try PropertyListSerialization.data(fromPropertyList: ["groupPhotoGuid": "at_0_ABC"], format: .binary, options: 0)
        let hex = plist.map { String(format: "%02X", $0) }.joined()
        var db: OpaquePointer?
        sqlite3_open(url.path, &db)
        let sql = """
            CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
            CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, chat_identifier TEXT, display_name TEXT, style INTEGER, properties BLOB);
            CREATE TABLE chat_handle_join (chat_id INTEGER, handle_id INTEGER);
            CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
            CREATE TABLE message (ROWID INTEGER PRIMARY KEY, text TEXT, handle_id INTEGER, is_from_me INTEGER, date INTEGER);
            CREATE TABLE attachment (ROWID INTEGER PRIMARY KEY, guid TEXT, filename TEXT, mime_type TEXT);
            CREATE TABLE message_attachment_join (message_id INTEGER, attachment_id INTEGER);
            INSERT INTO handle VALUES (1, '+15551112222'), (2, '+15553334444');
            INSERT INTO chat VALUES (1, 'chat1', 'Crew', 43, X'\(hex)');
            INSERT INTO chat_handle_join VALUES (1, 1), (1, 2);
            INSERT INTO message VALUES (1, 'yo', 1, 0, 700000000);
            INSERT INTO chat_message_join VALUES (1, 1);
            INSERT INTO attachment VALUES (1, 'at_0_ABC', '~/Library/Messages/Attachments/aa/01/at_0_ABC/GroupPhoto.jpeg', 'image/jpeg');
            """
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK, String(cString: sqlite3_errmsg(db)))
        sqlite3_close(db)
        let group = try XCTUnwrap(MessagesDatabase(url: url).conversations().first)
        XCTAssertTrue(group.isGroup)
        XCTAssertEqual(group.groupPhotoPath, "aa/01/at_0_ABC/GroupPhoto.jpeg")
    }

    func testRejectsOtherDatabases() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "other-\(UUID().uuidString).db")
        defer { try? FileManager.default.removeItem(at: url) }
        var db: OpaquePointer?
        sqlite3_open(url.path, &db)
        sqlite3_exec(db, "CREATE TABLE foo (x INTEGER)", nil, nil, nil)
        sqlite3_close(db)
        XCTAssertThrowsError(try MessagesDatabase(url: url))
    }

    private func hex(attributed text: String) -> String {
        let bytes = Array("streamtyped".utf8) + [0x84, 0x84, 0x08] + Array("NSString".utf8) + [0x01, 0x94, 0x84, 0x01, 0x2B, UInt8(text.utf8.count)] + Array(text.utf8) + [0x86]
        return bytes.map { String(format: "%02X", $0) }.joined()
    }
}

final class MomentsTests: XCTestCase {
    private func at(_ minutes: Double) -> Date { Date(timeIntervalSinceReferenceDate: 700_000_000 + minutes * 60) }
    private func m(_ guid: String, _ min: Double, me: Bool, _ text: String, reaction: Reaction? = nil, to: String? = nil, photo: String? = nil) -> ChatMessage {
        ChatMessage(guid: guid, date: at(min), isFromMe: me, sender: me ? "" : "5551234567", text: text, reaction: reaction,
                    hasAttachment: photo != nil, reactsTo: to, photos: photo.map { [$0] } ?? [])
    }

    private func stats(_ messages: [ChatMessage]) -> WrappedStats {
        WrappedStats.compute(messages: messages, title: "Alex", otherName: "Alex", isGroup: false, nameFor: { _ in "Alex" })
    }

    func testFindsLovedFunnyPhotosAndMilestones() {
        let s = stats([
            m("a", 0, me: false, "hey it's Alex"),
            m("b", 1, me: true, "hi!"),
            m("c", 60_000, me: false, "I'm so proud of you, you worked so hard for this"),
            m("", 60_000.5, me: true, "", reaction: .love, to: "c"),
            m("d", 120_000, me: true, "the dog stole the whole chicken"),
            m("e", 120_001, me: false, "HAHAHA"),
            m("f", 120_002, me: false, "I'm crying 😂"),
            m("g", 180_000, me: false, "", photo: "ab/cd/IMG_1.HEIC"),
            m("", 180_001, me: true, "", reaction: .love, to: "g"),
            m("h", 180_002, me: true, "omg 😍"),
            m("i", 240_000, me: true, "love you"),
        ])
        XCTAssertEqual(s.mostLoved.first?.message.guid, "c")
        XCTAssertEqual(s.mostLoved.first?.reactionSymbols, "❤️")
        XCTAssertEqual(s.funniest.first?.message.guid, "d")
        XCTAssertEqual(s.funniest.first?.replies.map(\.text), ["HAHAHA", "I'm crying 😂"])
        XCTAssertEqual(s.photos.first?.path, "ab/cd/IMG_1.HEIC")
        XCTAssertGreaterThan(s.photos.first?.score ?? 0, 0)
        XCTAssertEqual(s.firstLoveYou?.sender, "You")
        XCTAssertEqual(s.funniest.first?.after?.map(\.text), ["HAHAHA", "I'm crying 😂"])
        XCTAssertEqual(s.firstPhoto?.path, "ab/cd/IMG_1.HEIC")
        XCTAssertEqual(s.firstMessageAfter?.map(\.text), ["hi!"])
        XCTAssertEqual(s.senderNames?["5551234567"], "Alex")
        XCTAssertEqual(SenderDirectory(names: s.senderNames ?? [:], fallback: "x").name(for: s.firstMessageAfter![0]), "You")
        let group = SenderDirectory(names: ["a": "Ana", "b": "Ben"], photos: ["a": Data([1])], fallbackPhoto: Data([9]))
        let fromBen = ChatMessage(date: Date(), isFromMe: false, sender: "b", text: "hi", reaction: nil, hasAttachment: false)
        XCTAssertNil(group.photo(for: fromBen), "in a group, someone without a photo gets initials, not the fallback face")
        let oneOnOne = SenderDirectory(names: ["b": "Ben"], fallbackPhoto: Data([9]))
        XCTAssertEqual(oneOnOne.photo(for: fromBen), Data([9]))
        XCTAssertEqual(s.milestones.first?.title, "First text")
        XCTAssertTrue(Set(["First photo", "First “love you”", "Your biggest day"]).isSubset(of: Set(s.milestones.map(\.title))))
        XCTAssertEqual(s.milestones.map(\.date), s.milestones.map(\.date).sorted())
    }

    func testFallbackReactionMatchesQuotedText() {
        let s = stats([
            m("a", 0, me: false, "see you at the airport"),
            m("", 1, me: true, "see you at the airport", reaction: .love),
        ])
        XCTAssertEqual(s.mostLoved.first?.message.guid, "a")
    }

    func testResolvePhotosKeepsOnlyExistingFiles() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "att-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appending(path: "x"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data([1]).write(to: root.appending(path: "x/here.heic.jpg"))
        var s = WrappedStats()
        s.photos = ["x/here.heic", "x/gone.heic"].map { PhotoMoment(path: $0, date: Date(), sender: "You", reactions: [:], score: 1) }
        s.resolvePhotos(root: root)
        XCTAssertEqual(s.photos.map(\.path), ["x/here.heic"])
        XCTAssertEqual(s.photos.first?.url?.lastPathComponent, "here.heic.jpg")
    }
}

final class WrapArchiveTests: XCTestCase {
    func testRoundTripCarriesStoryAndPhotos() throws {
        var s = WrappedStats.compute(messages: DemoThread.messages(), title: "Alex", otherName: "Alex", isGroup: false, nameFor: { _ in "Alex" })
        s.resolvePhotos(root: DemoThread.preparePhotos())
        XCTAssertGreaterThanOrEqual(s.photos.count, 3)
        s.embedPhotos(maxPixel: 400)
        XCTAssertTrue(s.photos.allSatisfy { $0.imageData != nil })

        s.avatars = [Avatar(name: "You", isMe: true, imageData: DemoThread.avatar("🙂", 0x2B6BFF, 0x7FD1FF)),
                     Avatar(name: "Alex", isMe: false, imageData: nil)]
        let url = try WrapArchive.writeTemporary(s)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        XCTAssertEqual(url.lastPathComponent, "You & Alex.textwrap")
        let back = try WrapArchive.read(url)

        XCTAssertEqual(back.total, s.total)
        XCTAssertEqual(back.me.medianReply, s.me.medianReply)
        XCTAssertEqual(back.busiestDay?.count, s.busiestDay?.count)
        XCTAssertEqual(back.mostLoved.map(\.message.text), s.mostLoved.map(\.message.text))
        XCTAssertEqual(back.milestones.map(\.title), s.milestones.map(\.title))
        XCTAssertEqual(back.photos.count, s.photos.count)
        XCTAssertNil(back.photos.first?.url)
        XCTAssertNotNil(back.firstPhoto?.imageData, "the first photo travels with the wrap")
        XCTAssertNotNil(back.avatars?.first?.imageData)
        XCTAssertEqual(back.avatars?.last?.initials, "A")
        XCTAssertNotNil(PhotoLoader.thumbnail(back.photos[0], maxPixel: 200))
        XCTAssertEqual(back.pages, s.pages)
        XCTAssertTrue(s.me.replyTimes.isEmpty, "reply times shouldn't be shipped in wraps")
    }
}

final class ThreadSortTests: XCTestCase {
    private func t(_ title: String, _ count: Int, first: Double, last: Double) -> RemoteThread {
        RemoteThread(id: title, title: title, messageCount: count,
                     firstDate: Date(timeIntervalSince1970: first), lastDate: Date(timeIntervalSince1970: last), isGroup: false)
    }

    func testSorts() {
        let threads = [t("Bea", 50, first: 100, last: 900), t("al", 900, first: 500, last: 600), t("Cy", 10, first: 50, last: 1000)]
        XCTAssertEqual(ThreadSort.messages.sorted(threads).map(\.title), ["al", "Bea", "Cy"])
        XCTAssertEqual(ThreadSort.recent.sorted(threads).map(\.title), ["Cy", "Bea", "al"])
        XCTAssertEqual(ThreadSort.longest.sorted(threads).map(\.title), ["Cy", "Bea", "al"])
        XCTAssertEqual(ThreadSort.oldest.sorted(threads).map(\.title), ["Cy", "Bea", "al"])
        XCTAssertEqual(ThreadSort.name.sorted(threads).map(\.title), ["al", "Bea", "Cy"])
    }
}

@MainActor
final class StoryRendererTests: XCTestCase {
    func testLongCardsGrowInsteadOfCutting() throws {
        var s = WrappedStats.compute(messages: DemoThread.messages(), title: "Alex", otherName: "Alex", isGroup: false, nameFor: { _ in "Alex" })
        s.resolvePhotos(root: DemoThread.preparePhotos())
        let short = try XCTUnwrap(StoryRenderer.image(of: .total, stats: s))
        let long = try XCTUnwrap(StoryRenderer.image(of: .lovedMessages, stats: s))
        XCTAssertEqual(short.size.height, 640, accuracy: 1, "short cards stay story-sized")
        XCTAssertGreaterThan(long.size.height, 640, "a card with long messages renders taller rather than truncating")
    }
}

final class HabitsTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ day: Int, _ hour: Double) -> Date {
        cal.date(from: DateComponents(year: 2024, month: 3, day: day))!.addingTimeInterval(hour * 3600)
    }
    private func m(_ day: Int, _ hour: Double, me: Bool, _ text: String, readAfter: Double? = nil, edited: Bool = false, unsent: Bool = false) -> ChatMessage {
        let date = at(day, hour)
        return ChatMessage(guid: UUID().uuidString, date: date, isFromMe: me, sender: me ? "" : "5551234567", text: text, reaction: nil,
                           hasAttachment: false, dateRead: readAfter.map { date.addingTimeInterval($0 * 3600) },
                           edited: edited ? true : nil, unsent: unsent ? true : nil)
    }

    func testHabits() {
        let messages = [
            m(1, 9, me: true, "good morning", readAfter: 0.1),
            m(1, 9.2, me: false, "morning! SO TIRED", readAfter: 0.05),
            m(1, 10, me: true, "sorry, running late", readAfter: 0.5),     // they read at 10:30, reply 18:00 → left on read
            m(1, 18, me: false, "here https://example.com", readAfter: 0.1, edited: true),
            m(1, 18.5, me: false, "hello??"),                              // double text (30 min later, no reply)
            m(1, 18.6, me: true, "", unsent: true),
            m(2, 8, me: false, "yo"),
        ]
        let s = WrappedStats.compute(messages: messages, title: "Alex", otherName: "Alex", isGroup: false, nameFor: { _ in "Alex" }, calendar: cal)
        let me = s.me.habits!, them = s.them.habits!
        XCTAssertEqual(them.leftOnRead, 1, "Alex read 'sorry, running late' and waited 7.5 hours")
        XCTAssertEqual(them.longestOnRead ?? 0, 7.5 * 3600, accuracy: 1)
        XCTAssertEqual(me.leftOnRead, 0)
        XCTAssertEqual(them.doubleTexts, 2, "'hello??' and next morning's 'yo' both follow an unanswered text")
        XCTAssertEqual(me.apologies, 1)
        XCTAssertEqual(them.allCaps, 0, "mixed-case text isn't ALL CAPS")
        XCTAssertEqual(them.links, 1)
        XCTAssertEqual(them.edited, 1)
        XCTAssertEqual(me.unsent, 1)
        XCTAssertEqual(me.dayStarts, 1)
        XCTAssertEqual(them.dayStarts, 1)
        XCTAssertEqual(them.lastWords, 1, "Alex's 'hello??' came before the overnight quiet")
        XCTAssertEqual(s.total, 6, "unsent messages aren't counted as messages")
    }

    func testDemoHasEveryFunFact() {
        let s = WrappedStats.compute(messages: DemoThread.messages(), title: "Alex", otherName: "Alex", isGroup: false, nameFor: { _ in "Alex" })
        XCTAssertTrue(s.hasReadData)
        XCTAssertGreaterThanOrEqual(s.awards.count, 6)
        XCTAssertTrue(s.pages.contains(.leftOnRead) && s.pages.contains(.habits) && s.pages.contains(.awards))
    }
}

final class GroupAwardsTests: XCTestCase {
    func testGroupAwardsNameAPerson() {
        let names = ["1111111111": "Ana", "2222222222": "Ben"]
        var messages: [ChatMessage] = []
        var t = Date(timeIntervalSinceReferenceDate: 700_000_000)
        func add(_ sender: String?, _ text: String, gap: TimeInterval = 60) {
            t.addTimeInterval(gap)
            messages.append(ChatMessage(guid: UUID().uuidString, date: t, isFromMe: sender == nil, sender: sender ?? "", text: text,
                                        reaction: nil, hasAttachment: false))
        }
        for _ in 0..<30 {
            add("1111111111", "this is a long and thoughtful message from ana about the plans for the weekend trip")
            add("2222222222", "hahaha ok", gap: 30)
            add(nil, "sorry, running late", gap: 90)
            add("2222222222", "lol", gap: 3600)
        }
        let s = WrappedStats.compute(messages: messages, title: "Crew", otherName: "Crew", isGroup: true, nameFor: { names[$0] ?? "?" })
        XCTAssertEqual(Set(s.people?.map(\.name) ?? []), ["You", "Ana", "Ben"])
        let winners = Dictionary(uniqueKeysWithValues: s.awards.map { ($0.title, $0.winner) })
        XCTAssertFalse(winners.values.contains("Everyone else"))
        XCTAssertEqual(winners["The Novelist"], "Ana")
        XCTAssertEqual(winners["The Apologizer"], "You")
        XCTAssertEqual(winners["The Laugher"], "Ben")
        // Everyone sent the same number of photos (none): no award. Same number of double texts: everyone named.
        XCTAssertNil(winners["The Paparazzi"])
    }

    func testTiesNameEveryone() {
        let names = ["1111111111": "Ana", "2222222222": "Ben"]
        var messages: [ChatMessage] = []
        var t = Date(timeIntervalSinceReferenceDate: 700_000_000)
        for sender in ["1111111111", "2222222222", ""] {
            for text in ["sorry about that", "sorry again"] {
                t.addTimeInterval(60)
                messages.append(ChatMessage(guid: UUID().uuidString, date: t, isFromMe: sender.isEmpty, sender: sender, text: text,
                                            reaction: nil, hasAttachment: false))
            }
        }
        let s = WrappedStats.compute(messages: messages, title: "Crew", otherName: "Crew", isGroup: true, nameFor: { names[$0] ?? "?" })
        let apologizer = s.awards.first { $0.title == "The Apologizer" }
        XCTAssertEqual(apologizer?.winner, WrappedStats.names(["You", "Ana", "Ben"]))
        XCTAssertEqual(apologizer?.detail, "said sorry 2 times")
    }
}

final class YearInTextTests: XCTestCase {
    func testDemoYearAcrossThreads() {
        let y = DemoThread.year(2025)
        XCTAssertEqual(y.year, 2025)
        XCTAssertEqual(y.threadCount, 3)
        XCTAssertEqual(Set(y.top.map(\.title)), ["Alex", "Sam", "Jordan"])
        XCTAssertEqual(Set(y.newPeople.map(\.title)), ["Sam", "Jordan"], "Sam and Jordan were first texted this year; Alex wasn't")
        XCTAssertEqual(y.sent + y.received, y.months.reduce(0, +))
        XCTAssertEqual(y.months.reduce(0, +), y.hours.reduce(0, +))
        XCTAssertNotNil(y.firstText)
        XCTAssertNotNil(y.busiestDayWith)
        XCTAssertNotNil(y.longestStreak)
        XCTAssertFalse(y.mostLoved.isEmpty)
        XCTAssertLessThanOrEqual(y.mostLoved.count, 3)
        XCTAssertEqual(Set(y.mostLoved.map(\.sender)).count, y.mostLoved.count, "at most one loved text per thread")
        XCTAssertTrue(y.mostLoved.allSatisfy(\.message.isFromMe))
        XCTAssertEqual(y.pages.first, .intro)
        XCTAssertEqual(y.pages.last, .summary)
    }
}

final class YearFileTests: XCTestCase {
    func testYearRoundTripsThroughAWrapFile() throws {
        let year = DemoThread.year(2025)
        let url = FileManager.default.temporaryDirectory.appending(path: WrapArchive.fileName(for: year))
        defer { try? FileManager.default.removeItem(at: url) }
        try WrapArchive.data(for: year).write(to: url)
        guard case .year(let back) = try WrapArchive.content(url) else { return XCTFail("expected a year") }
        XCTAssertEqual(back.year, 2025)
        XCTAssertEqual(back.total, year.total)
        XCTAssertEqual(back.top.map(\.title), year.top.map(\.title))
        XCTAssertNotNil(back.top.first?.avatars)
        XCTAssertThrowsError(try WrapArchive.read(url), "a year file isn't a thread wrap")
    }
}

final class PersonMergeTests: XCTestCase {
    /// Caylie texts from a phone number and an email; both belong to her contact.
    private let canonical: (String) -> String = { ["caylie@example.com": "5550001111"][$0] ?? $0 }

    func testThreadsWithTheSamePersonMerge() {
        let phone = Conversation(id: "p:5550001111", chatIDs: [1], handles: ["5550001111"], groupName: "", title: "", messageCount: 900,
                                 firstDate: Date(timeIntervalSince1970: 100), lastDate: Date(timeIntervalSince1970: 900), addresses: ["+15550001111"])
        let email = Conversation(id: "p:caylie@example.com", chatIDs: [2], handles: ["caylie@example.com"], groupName: "", title: "", messageCount: 100,
                                 firstDate: Date(timeIntervalSince1970: 50), lastDate: Date(timeIntervalSince1970: 500), addresses: ["caylie@example.com"])
        let groupA = Conversation(id: "g1", chatIDs: [3], handles: ["5550001111", "5552223333"], groupName: "Crew", title: "", messageCount: 10)
        let groupB = Conversation(id: "g2", chatIDs: [4], handles: ["caylie@example.com", "5552223333"], groupName: "Crew", title: "", messageCount: 5)
        let merged = Conversation.mergedByPerson([phone, email, groupA, groupB], canonical: canonical)
        XCTAssertEqual(merged.count, 2)
        let caylie = merged.first { !$0.isGroup }!
        XCTAssertEqual(Set(caylie.chatIDs), [1, 2])
        XCTAssertEqual(caylie.messageCount, 1000)
        XCTAssertEqual(caylie.firstDate, Date(timeIntervalSince1970: 50))
        XCTAssertEqual(caylie.addresses, ["+15550001111"], "Open in Messages goes to her busier thread, not a group of both addresses")
        XCTAssertEqual(Set(merged.first { $0.isGroup }!.chatIDs), [3, 4])
    }

    func testOnePersonInTheLeaderboard() {
        var t = Date(timeIntervalSinceReferenceDate: 700_000_000)
        var messages: [ChatMessage] = []
        for (i, sender) in ["5550001111", "caylie@example.com", "5552223333", ""].enumerated() {
            for _ in 0..<(i + 1) {
                t.addTimeInterval(60)
                messages.append(ChatMessage(guid: UUID().uuidString, date: t, isFromMe: sender.isEmpty, sender: canonical(sender), text: "hey",
                                            reaction: nil, hasAttachment: false))
            }
        }
        let names = ["5550001111": "Caylie", "5552223333": "Katherine"]
        let s = WrappedStats.compute(messages: messages, title: "Crew", otherName: "Crew", isGroup: true, nameFor: { names[$0] ?? "?" })
        XCTAssertEqual(s.leaderboard.map(\.label), ["You", "Caylie", "Katherine"], "Caylie and Katherine tie at 3; ties sort by name")
        XCTAssertEqual(s.leaderboard.first { $0.label == "Caylie" }?.count, 3, "phone (1) + email (2)")
        XCTAssertEqual(s.people?.filter { $0.name == "Caylie" }.count, 1)
    }
}

final class VocabularyTests: XCTestCase {
    func testFindsMadeUpWordsNotNamesOrStretchedWords() {
        var messages: [ChatMessage] = []
        var t = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let lines: [(String, String)] = [
            ("", "that was such a blorbo move"), ("5551112222", "so blorbo of you"), ("", "Caylie is coming over"),
            ("5551112222", "soooo tired"), ("", "classic snackrifice"), ("5551112222", "goblin hours GOBLINSLOT"),
            ("", "lol ok"), ("5551112222", "yesss"),
            // Inside words are shared: both people use them.
            ("5551112222", "total snackrifice"), ("", "it's goblin hours GOBLINSLOT"),
        ]
        for day in 0..<8 {
            t.addTimeInterval(86_400)
            for (i, line) in lines.enumerated() {
                // "goblin hours" turns up in different sentences, so it's the pair that's the phrase.
                let text = line.1.replacingOccurrences(of: "GOBLINSLOT", with: ["tonight?", "again", "forever", "already"][day % 4])
                messages.append(ChatMessage(guid: "\(day)-\(i)", date: t.addingTimeInterval(Double(i) * 60), isFromMe: line.0.isEmpty,
                                            sender: line.0, text: text, reaction: nil, hasAttachment: false))
            }
        }
        let s = WrappedStats.compute(messages: messages, title: "Caylie", otherName: "Caylie", isGroup: false, nameFor: { _ in "Caylie" })
        let terms = Set(s.vocabulary?.map(\.term) ?? [])
        XCTAssertTrue(terms.contains("blorbo"))
        XCTAssertTrue(terms.contains("snackrifice"))
        XCTAssertFalse(terms.contains("caylie"), "names aren't vocabulary")
        XCTAssertFalse(terms.contains("soooo"), "stretched real words aren't made up")
        XCTAssertFalse(terms.contains("yesss"))
        XCTAssertTrue(terms.contains("goblin hours"), "a pair that always appears together is a phrase")
        let blorbo = s.vocabulary!.first { $0.term == "blorbo" }!
        XCTAssertEqual(blorbo.coinedBy, "You")
        XCTAssertEqual(blorbo.count, 16)
        // Used by only one person (a typo, a habit) isn't group vocabulary.
        XCTAssertFalse(terms.contains("yesss"))
        XCTAssertEqual(Set(blorbo.users.map(\.label)), ["You", "Caylie"])
    }
}

final class TopPhrasesTests: XCTestCase {
    func testPhrasesSkipFillerAndOverlaps() {
        XCTAssertTrue(TextAnalysis.phrases(in: ["do", "you", "know"]).isEmpty, "filler-only phrases don't count")
        XCTAssertTrue(TextAnalysis.phrases(in: ["taco", "tuesday"]).contains("taco tuesday"))
        let top = TextAnalysis.topPhrases(["taco tuesday": 40, "taco tuesday again": 38, "dinner plans": 12, "big dinner plans": 4, "rare one": 2])
        XCTAssertEqual(top.map(\.label), ["taco tuesday", "dinner plans", "big dinner plans"],
                       "'taco tuesday again' is nearly every 'taco tuesday', so it's dropped; 'rare one' is under the minimum")
    }
}
