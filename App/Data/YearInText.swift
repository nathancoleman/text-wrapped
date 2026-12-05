import Foundation

/// A thread as it appears in your year: who, how much, and their photos.
struct YearThread: Identifiable, Sendable, Codable {
    var id: String
    var title: String
    var isGroup: Bool
    var messages: Int
    var mine: Int
    var avatars: [Data]?
    var detail: String?
}

/// Your whole year across every thread.
struct YearInText: Identifiable, Sendable, Codable {
    var id = UUID()
    var year: Int
    var sent = 0
    var received = 0
    var threadCount = 0
    var top: [YearThread] = []
    var newPeople: [YearThread] = []
    var reconnected: [YearThread] = []
    var busiestDay: DayCount?
    var busiestDayWith: String?
    var months = Array(repeating: 0, count: 12)
    var hours = Array(repeating: 0, count: 24)
    var topEmojis: [Ranked] = []
    var topWords: [Ranked] = []
    var topPhrases: [Ranked]?
    var medianReply: TimeInterval?
    var lateNight = 0
    var photosSent = 0
    var tapbacksGiven = 0
    var tapbacksReceived = 0
    var longestStreak: Streak?
    var streakWith: String?
    /// Your texts that got the most reactions this year; `sender` holds the thread's name.
    var mostLoved: [Moment] = []
    /// The first text you sent this year; `sender` holds the thread's name.
    var firstText: Moment?
    var myPhoto: Data?

    var total: Int { sent + received }
    var peakHour: Int { hours.indices.max { hours[$0] < hours[$1] } ?? 0 }
    var peakMonth: Int { months.indices.max { months[$0] < months[$1] } ?? 0 }
}

extension YearInText {
    /// - Parameters:
    ///   - entries: every message of the year, tagged with its chat.
    ///   - conversations: all threads (for titles, merging chats, and who's new).
    ///   - lastBefore: each chat's last message before the year started.
    static func compute(year: Int, entries: [(chatID: Int64, message: ChatMessage)], conversations: [Conversation],
                        lastBefore: [Int64: Date], calendar: Calendar = .current) -> YearInText {
        var y = YearInText(year: year)
        var convByChat: [Int64: Int] = [:]
        for (i, c) in conversations.enumerated() { for id in c.chatIDs { convByChat[id] = i } }
        let yearStart = calendar.date(from: DateComponents(year: year))!

        var counts: [Int: (all: Int, mine: Int)] = [:]
        var daysByConv: [Int: Set<Date>] = [:]
        var dayCounts: [Date: Int] = [:]
        var dayConv: [Date: [Int: Int]] = [:]
        var lastInConv: [Int: ChatMessage] = [:]
        var replyTimes: [TimeInterval] = []
        var words: [String: Int] = [:], emojis: [String: Int] = [:], phrases: [String: Int] = [:]
        var reactionsOn: [String: [Reaction: Int]] = [:]
        var mine: [String: (message: ChatMessage, conv: Int)] = [:]

        for (chatID, m) in entries {
            guard let conv = convByChat[chatID] else { continue }
            if let r = m.reaction {
                if m.isFromMe { y.tapbacksGiven += 1 } else if let target = m.reactsTo { reactionsOn[target, default: [:]][r, default: 0] += 1 }
                continue
            }
            if m.unsent == true { continue }
            if m.isFromMe { y.sent += 1 } else { y.received += 1 }
            counts[conv, default: (0, 0)].all += 1
            if m.isFromMe { counts[conv]!.mine += 1 }

            let parts = calendar.dateComponents([.month, .hour], from: m.date)
            y.months[(parts.month ?? 1) - 1] += 1
            y.hours[parts.hour ?? 0] += 1
            let day = calendar.startOfDay(for: m.date)
            dayCounts[day, default: 0] += 1
            dayConv[day, default: [:]][conv, default: 0] += 1
            daysByConv[conv, default: []].insert(day)

            if m.isFromMe {
                if (parts.hour ?? 12) < 4 { y.lateNight += 1 }
                if m.hasAttachment { y.photosSent += 1 }
                if let prev = lastInConv[conv], !prev.isFromMe {
                    let gap = m.date.timeIntervalSince(prev.date)
                    if gap < 12 * 3600 { replyTimes.append(gap) }
                }
                if !m.text.isEmpty {
                    let tokens = TextAnalysis.words(in: m.text)
                    for w in tokens where TextAnalysis.isInteresting(w) { words[w, default: 0] += 1 }
                    for p in TextAnalysis.phrases(in: tokens) { phrases[p, default: 0] += 1 }
                    for e in TextAnalysis.emojis(in: m.text) { emojis[e, default: 0] += 1 }
                    if !m.guid.isEmpty { mine[m.guid] = (m, conv) }
                    if y.firstText == nil {
                        y.firstText = Moment(message: m, sender: conversations[conv].title, reactions: [:], replies: [], score: 0)
                    }
                }
            }
            lastInConv[conv] = m
        }

        y.threadCount = counts.count
        func thread(_ conv: Int, detail: String? = nil) -> YearThread {
            let c = conversations[conv]
            return YearThread(id: c.id, title: c.title, isGroup: c.isGroup, messages: counts[conv]?.all ?? 0,
                              mine: counts[conv]?.mine ?? 0, detail: detail)
        }
        let ranked = counts.sorted { $0.value.all > $1.value.all }.map(\.key)
        y.top = ranked.prefix(5).map { thread($0) }

        // New this year: the thread's very first message is in this year.
        y.newPeople = ranked.filter { conv in
            guard let first = conversations[conv].firstDate else { return false }
            return calendar.component(.year, from: first) == year
        }.prefix(5).map { conv in
            thread(conv, detail: conversations[conv].firstDate.map { "first texted \($0.formatted(.dateTime.month(.wide).day()))" })
        }

        // Back in touch: quiet for 6+ months before their first text this year.
        let firstThisYear = Dictionary(entries.compactMap { e -> (Int, Date)? in
            guard let conv = convByChat[e.chatID], e.message.reaction == nil else { return nil }
            return (conv, e.message.date)
        }, uniquingKeysWith: min)
        y.reconnected = ranked.compactMap { conv -> YearThread? in
            let last = conversations[conv].chatIDs.compactMap { lastBefore[$0] }.max()
            guard let last, let first = firstThisYear[conv], first.timeIntervalSince(last) >= 182 * 86_400 else { return nil }
            let months = Int(first.timeIntervalSince(last) / (30.4 * 86_400))
            return thread(conv, detail: "after \(months) months")
        }.prefix(5).map { $0 }

        if let best = dayCounts.max(by: { $0.value < $1.value }) {
            y.busiestDay = DayCount(date: best.key, count: best.value)
            if let conv = dayConv[best.key]?.max(by: { $0.value < $1.value })?.key { y.busiestDayWith = conversations[conv].title }
        }

        // Longest run of consecutive days texting the same thread.
        for (conv, days) in daysByConv {
            var run = 0, start = Date.distantPast, prev: Date?
            for d in days.sorted() {
                if let p = prev, calendar.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1; start = d }
                if run > (y.longestStreak?.days ?? 0) {
                    y.longestStreak = Streak(start: start, days: run)
                    y.streakWith = conversations[conv].title
                }
                prev = d
            }
        }

        y.medianReply = replyTimes.isEmpty ? nil : replyTimes.sorted()[replyTimes.count / 2]
        y.topPhrases = TextAnalysis.topPhrases(phrases)
        y.topWords = words.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(6).map { Ranked(label: $0.key, count: $0.value) }
        y.topEmojis = emojis.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(5).map { Ranked(label: $0.key, count: $0.value) }

        // Your most-loved texts: the most reactions, at most one per thread.
        y.tapbacksReceived = reactionsOn.values.reduce(0) { $0 + $1.values.reduce(0, +) }
        var usedThreads = Set<Int>()
        let loved = reactionsOn.compactMap { guid, r -> (Moment, Int, Double)? in
            guard let (m, conv) = mine[guid], m.text.count >= 8 else { return nil }
            let score = Double((r[.love] ?? 0) * 3 + (r[.emphasize] ?? 0) * 2 + (r[.laugh] ?? 0) * 2 + (r[.like] ?? 0)) + min(Double(m.text.count) / 80, 1.5)
            return (Moment(message: m, sender: conversations[conv].title, reactions: r, replies: [], score: score), conv, score)
        }.sorted { $0.2 > $1.2 }
        for (moment, conv, _) in loved where y.mostLoved.count < 3 && usedThreads.insert(conv).inserted {
            y.mostLoved.append(moment)
        }
        _ = yearStart
        return y
    }
}
