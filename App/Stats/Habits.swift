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

struct Award: Identifiable, Sendable, Codable {
    var title: String
    var symbol: String
    var winner: String
    var detail: String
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

    /// Superlatives, each going to whoever wins it. Ties and empty categories are skipped.
    var awards: [Award] {
        guard let a = me.habits, let b = them.habits else { return [] }
        let other = isGroup ? "Everyone else" : otherName
        var list: [Award] = []
        func add(_ title: String, _ symbol: String, _ mine: Double, _ theirs: Double, lowerWins: Bool = false, detail: (Double) -> String) {
            guard mine != theirs, max(mine, theirs) > 0 else { return }
            let meWins = lowerWins ? (mine < theirs && mine > 0) || theirs == 0 : mine > theirs
            list.append(Award(title: title, symbol: symbol, winner: meWins ? "You" : other, detail: detail(meWins ? mine : theirs)))
        }
        func avgWords(_ s: Side) -> Double { s.messages == 0 ? 0 : Double(s.words) / Double(s.messages) }
        add("The Novelist", "text.book.closed.fill", avgWords(me), avgWords(them)) { String(format: "%.1f words a text", $0) }
        if let m = me.medianReply, let t = them.medianReply {
            add("The Speed Demon", "bolt.fill", m, t, lowerWins: true) { "replies in \(Format.duration($0))" }
        }
        add("The Night Owl", "moon.stars.fill", Double(me.lateNight), Double(them.lateNight)) { "\(Int($0).formatted()) texts after midnight" }
        add("The Paparazzi", "camera.fill", Double(me.attachments), Double(them.attachments)) { "\(Int($0).formatted()) photos & files" }
        add("The Hype Person", "heart.fill", Double(me.reactionTotal), Double(them.reactionTotal)) { "\(Int($0).formatted()) tapbacks given" }
        add("The Double Texter", "text.bubble.fill", Double(a.doubleTexts), Double(b.doubleTexts)) { "\(Int($0).formatted()) double texts" }
        add("The Early Bird", "sunrise.fill", Double(a.dayStarts), Double(b.dayStarts)) { "started \(Int($0).formatted()) days" }
        if hasReadData {
            add("The Ghost", "eye.slash.fill", Double(a.leftOnRead), Double(b.leftOnRead)) { "left on read \(Int($0).formatted()) times" }
        }
        add("The Apologizer", "hands.sparkles.fill", Double(a.apologies), Double(b.apologies)) { "said sorry \(Int($0).formatted()) times" }
        return list
    }
}
