import Foundation

/// Texting habits for one side of the thread.
struct Habits: Sendable, Codable {
    /// Times this person read the other's message and didn't reply for 6+ hours.
    var leftOnRead = 0
    /// Of their messages, how many we know were read (read receipts on).
    var readKnown = 0
    var medianReadToReply: TimeInterval?
    var longestOnRead: TimeInterval?
    /// A follow-up 20+ minutes after their own message, with no reply in between.
    var doubleTexts = 0
    /// Sent the last message before a 6+ hour quiet.
    var lastWords = 0
    var dayStarts = 0
    var dayEnds = 0
    var apologies = 0
    var allCaps = 0
    var links = 0
    var unsent = 0
    var edited = 0
}

/// Tallies for one person in the thread (you, or one sender).
struct PersonStats: Identifiable, Sendable, Codable {
    var id: String
    var name: String
    var isMe: Bool
    var messages = 0
    var words = 0
    var lateNight = 0
    var attachments = 0
    var reactions = 0
    var laughs = 0
    var doubleTexts = 0
    var dayStarts = 0
    var apologies = 0
    var leftOnRead = 0
    var medianReply: TimeInterval?
    var replyCount = 0
}

struct Award: Identifiable, Sendable, Codable {
    var title: String
    var symbol: String
    var winner: String
    var detail: String
    /// Who won ("" is you), for their photos. More than one when tied.
    var winnerIDs: [String] = []
    var id: String { title }
}

extension WrappedStats {
    var hasReadData: Bool {
        guard let me = me.habits, let them = them.habits else { return false }
        return me.readKnown + them.readKnown >= 20
    }

    mutating func findHabits(sorted: [ChatMessage], content: [ChatMessage], calendar: Calendar) {
        var mine = Habits(), theirs = Habits()
        func update(_ fromMe: Bool, _ change: (inout Habits) -> Void) { if fromMe { change(&mine) } else { change(&theirs) } }

        for m in sorted where m.unsent == true { update(m.isFromMe) { $0.unsent += 1 } }

        var myReadTimes: [TimeInterval] = [], theirReadTimes: [TimeInterval] = []
        var dayFirst: [Date: Bool] = [:], dayLast: [Date: Bool] = [:]

        for (i, m) in content.enumerated() {
            if m.edited == true { update(m.isFromMe) { $0.edited += 1 } }
            if !m.text.isEmpty {
                let lower = m.text.lowercased()
                let words = TextAnalysis.words(in: m.text)
                if words.contains(where: { ["sorry", "sry", "apologies", "apologize"].contains($0) }) { update(m.isFromMe) { $0.apologies += 1 } }
                let letters = m.text.filter(\.isLetter)
                if letters.count >= 4, letters == letters.uppercased(), letters != letters.lowercased() { update(m.isFromMe) { $0.allCaps += 1 } }
                if lower.contains("http") { update(m.isFromMe) { $0.links += 1 } }
            }

            // The day starts at 4 AM: the first sender after that opens it, the last before it closes it.
            let day = calendar.startOfDay(for: m.date.addingTimeInterval(-4 * 3600))
            if dayFirst[day] == nil { dayFirst[day] = m.isFromMe }
            dayLast[day] = m.isFromMe

            let next = i + 1 < content.count ? content[i + 1] : nil
            if let prev = i > 0 ? content[i - 1] : nil, prev.isFromMe == m.isFromMe, m.date.timeIntervalSince(prev.date) >= 20 * 60 {
                update(m.isFromMe) { $0.doubleTexts += 1 }
            }
            if let next, next.date.timeIntervalSince(m.date) >= 6 * 3600 { update(m.isFromMe) { $0.lastWords += 1 } }

            // Left on read: look at the last message of each run; if the other side read it,
            // time how long until they replied.
            guard next?.isFromMe != m.isFromMe || next == nil else { continue }
            guard let read = m.dateRead else { continue }
            update(m.isFromMe) { $0.readKnown += 1 }
            let reply = content[(i + 1)...].first { $0.isFromMe != m.isFromMe }
            let wait = (reply?.date ?? content.last!.date).timeIntervalSince(read)
            guard wait >= 0 else { continue }
            if reply != nil { if m.isFromMe { theirReadTimes.append(wait) } else { myReadTimes.append(wait) } }
            if wait >= 6 * 3600 || reply == nil {
                // The reader is the other side.
                update(!m.isFromMe) { h in
                    h.leftOnRead += 1
                    h.longestOnRead = max(h.longestOnRead ?? 0, wait)
                }
            }
        }

        for (_, fromMe) in dayFirst { update(fromMe) { $0.dayStarts += 1 } }
        for (_, fromMe) in dayLast { update(fromMe) { $0.dayEnds += 1 } }
        func median(_ x: [TimeInterval]) -> TimeInterval? { x.isEmpty ? nil : x.sorted()[x.count / 2] }
        mine.medianReadToReply = median(myReadTimes)
        theirs.medianReadToReply = median(theirReadTimes)
        me.habits = mine
        them.habits = theirs
    }

    /// Superlatives, each going to the person who leads (you, or someone specific in a group). A tie names
    /// everyone tied. Empty categories are skipped.
    var awards: [Award] {
        let people = self.people ?? legacyPeople
        guard people.count >= 2 else { return [] }
        var list: [Award] = []
        func add(_ title: String, _ symbol: String, _ value: (PersonStats) -> Double?, lowerWins: Bool = false, detail: (Double) -> String) {
            let scored = people.compactMap { p in value(p).map { (p, $0) } }.filter { $0.1 > 0 }
            guard let best = (lowerWins ? scored.map(\.1).min() : scored.map(\.1).max()) else { return }
            // You first, then by how much they text.
            let winners: [PersonStats] = scored.filter { $0.1 == best }.map { $0.0 }.sorted { (a: PersonStats, b: PersonStats) -> Bool in
                if a.isMe != b.isMe { return a.isMe }
                if a.messages != b.messages { return a.messages > b.messages }
                return a.name < b.name
            }
            list.append(Award(title: title, symbol: symbol, winner: Self.names(winners.map(\.name)), detail: detail(best),
                              winnerIDs: winners.map(\.id)))
        }
        add("The Novelist", "text.book.closed.fill", { $0.messages >= 20 ? Double($0.words) / Double($0.messages) : nil }) { String(format: "%.1f words a text", $0) }
        add("The Speed Demon", "bolt.fill", { $0.replyCount >= 10 ? $0.medianReply : nil }, lowerWins: true) { "replies in \(Format.duration($0))" }
        add("The Night Owl", "moon.stars.fill", { Double($0.lateNight) }) { "\(Int($0).formatted()) texts after midnight" }
        add("The Paparazzi", "camera.fill", { Double($0.attachments) }) { "\(Int($0).formatted()) photos & files" }
        add("The Hype Person", "heart.fill", { Double($0.reactions) }) { "\(Int($0).formatted()) tapbacks given" }
        add("The Double Texter", "text.bubble.fill", { Double($0.doubleTexts) }) { "\(Int($0).formatted()) double texts" }
        add("The Early Bird", "sunrise.fill", { Double($0.dayStarts) }) { "started \(Int($0).formatted()) days" }
        if !isGroup, hasReadData {
            add("The Ghost", "eye.slash.fill", { Double($0.leftOnRead) }) { "left on read \(Int($0).formatted()) times" }
        }
        add("The Apologizer", "hands.sparkles.fill", { Double($0.apologies) }) { "said sorry \(Int($0).formatted()) times" }
        add("The Laugher", "face.smiling.inverse", { Double($0.laughs) }) { "\(Int($0).formatted()) hahas and 😂s" }
        return list
    }

    /// The photo for a person in `people`: yours, theirs, or a group member's.
    func photo(forPerson id: String) -> Data? {
        if id.isEmpty { return avatars?.first(where: \.isMe)?.imageData }
        if let photo = senderPhotos?[id] { return photo }
        return isGroup ? nil : avatars?.first(where: { !$0.isMe })?.imageData
    }

    func name(forPerson id: String) -> String {
        people?.first { $0.id == id }?.name ?? (id.isEmpty ? "You" : otherName)
    }

    /// "Ana", "Ana and Ben", "You, Ana, and Ben".
    static func names(_ list: [String]) -> String {
        ListFormatter.localizedString(byJoining: list)
    }

    /// Wraps made before per-person stats existed: you and them, as two people.
    private var legacyPeople: [PersonStats] {
        guard !isGroup, let a = me.habits, let b = them.habits else { return [] }
        func person(_ s: Side, _ h: Habits, _ name: String, _ isMe: Bool) -> PersonStats {
            PersonStats(id: isMe ? "" : "them", name: name, isMe: isMe, messages: s.messages, words: s.words, lateNight: s.lateNight,
                        attachments: s.attachments, reactions: s.reactionTotal, laughs: s.laughs, doubleTexts: h.doubleTexts,
                        dayStarts: h.dayStarts, apologies: h.apologies, leftOnRead: h.leftOnRead,
                        medianReply: s.medianReply, replyCount: s.medianReply == nil ? 0 : 10)
        }
        return [person(me, a, "You", true), person(them, b, otherName, false)]
    }

    /// Per-person tallies, so group awards name an actual person.
    mutating func findPeople(sorted: [ChatMessage], content: [ChatMessage], calendar: Calendar, nameFor: (String) -> String) {
        var people: [String: PersonStats] = [:]
        func key(_ m: ChatMessage) -> String { m.isFromMe ? "" : m.sender }
        func touch(_ m: ChatMessage) {
            let k = key(m)
            if people[k] == nil { people[k] = PersonStats(id: k, name: m.isFromMe ? "You" : nameFor(m.sender), isMe: m.isFromMe) }
        }
        for m in sorted where m.reaction != nil {
            touch(m); people[key(m)]!.reactions += 1
        }
        var replies: [String: [TimeInterval]] = [:]
        var seenDays = Set<Date>()
        for (i, m) in content.enumerated() {
            touch(m)
            let k = key(m)
            people[k]!.messages += 1
            if !m.text.isEmpty {
                let words = TextAnalysis.words(in: m.text)
                people[k]!.words += words.count
                people[k]!.laughs += TextAnalysis.laughCount(text: m.text, words: words)
                if words.contains(where: { ["sorry", "sry", "apologies", "apologize"].contains($0) }) { people[k]!.apologies += 1 }
            }
            if m.hasAttachment { people[k]!.attachments += 1 }
            if calendar.component(.hour, from: m.date) < 4 { people[k]!.lateNight += 1 }
            if seenDays.insert(calendar.startOfDay(for: m.date.addingTimeInterval(-4 * 3600))).inserted { people[k]!.dayStarts += 1 }
            if i > 0 {
                let prev = content[i - 1]
                let gap = m.date.timeIntervalSince(prev.date)
                if key(prev) == k, gap >= 20 * 60 { people[k]!.doubleTexts += 1 }
                if key(prev) != k, gap < 12 * 3600 { replies[k, default: []].append(gap) }
            }
        }
        for (k, times) in replies where !times.isEmpty {
            people[k]?.medianReply = times.sorted()[times.count / 2]
            people[k]?.replyCount = times.count
        }
        if !isGroup {
            people[""]?.leftOnRead = me.habits?.leftOnRead ?? 0
            for k in people.keys where k != "" { people[k]?.leftOnRead = them.habits?.leftOnRead ?? 0 }
        }
        self.people = people.values.sorted { $0.messages > $1.messages }
    }
}
