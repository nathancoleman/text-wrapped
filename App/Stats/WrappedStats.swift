import Foundation

struct Ranked: Identifiable, Hashable, Sendable, Codable {
    let label: String
    let count: Int
    var id: String { label }
}

struct DayCount: Sendable, Codable { var date: Date; var count: Int }
struct Streak: Sendable, Codable { var start: Date; var days: Int }
struct Span: Sendable, Codable { var from: Date; var to: Date }

struct WrappedStats: Identifiable, Sendable, Codable {
    struct Side: Sendable, Codable {
        var messages = 0
        var words = 0
        var starters = 0
        var questions = 0
        var laughs = 0
        var loveYous = 0
        var attachments = 0
        var lateNight = 0
        var reactions: [Reaction: Int] = [:]
        /// Only used while computing; cleared so it isn't written into wrap files.
        var replyTimes: [TimeInterval] = []
        var medianReply: TimeInterval?
        var signatureWords: [String] = []

        var reactionTotal: Int { reactions.values.reduce(0, +) }
        /// Optional so wraps made before these existed still open.
        var habits: Habits?
    }

    var id = UUID()
    var title = ""
    var otherName = ""
    var isGroup = false
    var me = Side()
    var them = Side()
    var leaderboard: [Ranked] = []
    var total = 0
    var firstMessage: ChatMessage?
    var firstMessageSender = ""
    var lastDate: Date?
    var activeDays = 0
    var spanDays = 1
    var busiestDay: DayCount?
    var busiestMonth: DayCount?
    var perYear: [Ranked] = []
    var hours = Array(repeating: 0, count: 24)
    var weekdays = Array(repeating: 0, count: 7)
    var longestStreak: Streak?
    var longestSilence: Span?
    var topWords: [Ranked] = []
    /// The most-used two- and three-word phrases (optional so older wraps still open).
    var topPhrases: [Ranked]?
    var topEmojis: [Ranked] = []
    var longestMessage: ChatMessage?
    var mostLoved: [Moment] = []
    var funniest: [Moment] = []
    var photos: [PhotoMoment] = []
    var milestones: [Milestone] = []
    var firstLoveYou: Moment?
    var chapters: [YearChapter] = []
    var firstPhoto: PhotoMoment?
    /// True when the real first photo isn't on this device and `firstPhoto` is the earliest one that is.
    var firstPhotoIsEarliestSaved: Bool?
    /// Phone numbers / emails of the people in the thread, for "Open in Messages".
    var addresses: [String]?
    /// Sender handle → first name, so faded context messages can say who sent them.
    var senderNames: [String: String]?
    /// Sender handle → small contact photo (JPEG), shown beside their bubbles like a group chat.
    var senderPhotos: [String: Data]?
    /// Per-person tallies (optional so older wraps still open).
    var people: [PersonStats]?
    /// The thread's own words and phrases (optional so older wraps still open).
    var vocabulary: [VocabEntry]?
    /// You first, then the people in the thread. Optional so older wrap files still open.
    var avatars: [Avatar]?
    /// Messages right after the first text, shown faded for context.
    var firstMessageAfter: [ChatMessage]?

    var peakHour: Int { hours.indices.max { hours[$0] < hours[$1] } ?? 0 }
    var peakWeekday: Int { weekdays.indices.max { weekdays[$0] < weekdays[$1] } ?? 0 }
    var perDay: Double { Double(total) / Double(max(spanDays, 1)) }
    var years: Double { Double(spanDays) / 365.25 }
    var silenceDays: Int {
        guard let s = longestSilence else { return 0 }
        return Int(s.to.timeIntervalSince(s.from) / 86_400)
    }
}

extension WrappedStats {
    static func compute(
        messages raw: [ChatMessage],
        title: String,
        otherName: String,
        isGroup: Bool,
        nameFor: (String) -> String,
        calendar: Calendar = .current
    ) -> WrappedStats {
        var stats = WrappedStats()
        stats.title = title
        stats.otherName = otherName
        stats.isGroup = isGroup

        let sorted = raw.sorted { $0.date < $1.date }
        let content = sorted.filter { $0.reaction == nil && $0.unsent != true }

        for m in sorted where m.reaction != nil {
            if m.isFromMe { stats.me.reactions[m.reaction!, default: 0] += 1 } else { stats.them.reactions[m.reaction!, default: 0] += 1 }
        }

        stats.total = content.count
        guard let first = content.first, let last = content.last else { return stats }
        stats.firstMessage = content.first { !$0.text.isEmpty } ?? first
        stats.firstMessageSender = stats.firstMessage!.isFromMe ? "You" : nameFor(stats.firstMessage!.sender)
        stats.lastDate = last.date

        var dayCounts: [Date: Int] = [:]
        var monthCounts: [Date: Int] = [:]
        var yearCounts: [Int: Int] = [:]
        var yearMine: [Int: Int] = [:]
        var yearWords: [Int: [String: Int]] = [:]
        var yearEmojis: [Int: [String: Int]] = [:]
        var senderCounts: [String: Int] = [:]
        var allWords: [String: Int] = [:]
        var allPhrases: [String: Int] = [:]
        var myWords: [String: Int] = [:]
        var theirWords: [String: Int] = [:]
        var emojis: [String: Int] = [:]
        var maxGap: TimeInterval = 0
        var prev: ChatMessage?

        for m in content {
            var side = m.isFromMe ? stats.me : stats.them
            side.messages += 1
            senderCounts[m.isFromMe ? "" : m.sender, default: 0] += 1

            let parts = calendar.dateComponents([.year, .month, .hour, .weekday], from: m.date)
            let hour = parts.hour ?? 0
            stats.hours[hour] += 1
            stats.weekdays[(parts.weekday ?? 1) - 1] += 1
            dayCounts[calendar.startOfDay(for: m.date), default: 0] += 1
            if let month = calendar.date(from: DateComponents(year: parts.year, month: parts.month)) {
                monthCounts[month, default: 0] += 1
            }
            let year = parts.year ?? 0
            yearCounts[year, default: 0] += 1
            if m.isFromMe { yearMine[year, default: 0] += 1 }
            if hour < 4 { side.lateNight += 1 }
            if m.hasAttachment { side.attachments += 1 }

            if let p = prev {
                let gap = m.date.timeIntervalSince(p.date)
                if gap > 6 * 3600 { side.starters += 1 }
                if gap > maxGap {
                    maxGap = gap
                    stats.longestSilence = Span(from: p.date, to: m.date)
                }
                if p.isFromMe != m.isFromMe, gap < 12 * 3600 { side.replyTimes.append(gap) }
            } else {
                side.starters += 1
            }
            prev = m

            if !m.text.isEmpty {
                let words = TextAnalysis.words(in: m.text)
                side.words += words.count
                if m.text.contains("?") { side.questions += 1 }
                side.laughs += TextAnalysis.laughCount(text: m.text, words: words)
                if TextAnalysis.saysLoveYou(text: m.text, words: words) { side.loveYous += 1 }
                for p in TextAnalysis.phrases(in: words) { allPhrases[p, default: 0] += 1 }
                for w in words where TextAnalysis.isInteresting(w) {
                    allWords[w, default: 0] += 1
                    yearWords[year, default: [:]][w, default: 0] += 1
                    if m.isFromMe { myWords[w, default: 0] += 1 } else { theirWords[w, default: 0] += 1 }
                }
                for e in TextAnalysis.emojis(in: m.text) {
                    emojis[e, default: 0] += 1
                    yearEmojis[year, default: [:]][e, default: 0] += 1
                }
                if m.text.count > (stats.longestMessage?.text.count ?? 0), !m.text.hasPrefix("http") {
                    stats.longestMessage = m
                }
            }

            if m.isFromMe { stats.me = side } else { stats.them = side }
        }

        let days = dayCounts.keys.sorted()
        stats.activeDays = days.count
        stats.spanDays = (calendar.dateComponents([.day], from: days.first!, to: days.last!).day ?? 0) + 1
        if let best = dayCounts.max(by: { $0.value < $1.value }) { stats.busiestDay = DayCount(date: best.key, count: best.value) }
        if let best = monthCounts.max(by: { $0.value < $1.value }) { stats.busiestMonth = DayCount(date: best.key, count: best.value) }
        stats.perYear = yearCounts.sorted { $0.key < $1.key }.map { Ranked(label: String($0.key), count: $0.value) }
        var yearBusiest: [Int: DayCount] = [:]
        for (day, count) in dayCounts {
            let y = calendar.component(.year, from: day)
            if count > (yearBusiest[y]?.count ?? 0) { yearBusiest[y] = DayCount(date: day, count: count) }
        }
        stats.chapters = yearCounts.keys.sorted().map { y in
            YearChapter(year: y, messages: yearCounts[y] ?? 0, mine: yearMine[y] ?? 0, busiestDay: yearBusiest[y],
                        topWord: Self.top(yearWords[y] ?? [:], 1).first?.label, topEmoji: Self.top(yearEmojis[y] ?? [:], 1).first?.label)
        }

        var run = 0, runStart = days.first!, best: (Date, Int) = (days.first!, 0)
        var prevDay: Date?
        for d in days {
            if let p = prevDay, calendar.dateComponents([.day], from: p, to: d).day == 1 {
                run += 1
            } else {
                run = 1
                runStart = d
            }
            if run > best.1 { best = (runStart, run) }
            prevDay = d
        }
        stats.longestStreak = Streak(start: best.0, days: best.1)

        stats.topWords = Self.top(allWords, 8)
        stats.topPhrases = TextAnalysis.topPhrases(allPhrases)
        stats.topEmojis = Self.top(emojis, 5)
        stats.me.signatureWords = TextAnalysis.signatureWords(mine: myWords, theirs: theirWords)
        stats.them.signatureWords = TextAnalysis.signatureWords(mine: theirWords, theirs: myWords)
        stats.leaderboard = senderCounts
            .map { Ranked(label: $0.key.isEmpty ? "You" : nameFor($0.key), count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.label < $1.label }

        for keyPath in [\WrappedStats.me, \WrappedStats.them] {
            let times = stats[keyPath: keyPath].replyTimes.sorted()
            stats[keyPath: keyPath].medianReply = times.isEmpty ? nil : times[times.count / 2]
            stats[keyPath: keyPath].replyTimes = []
        }
        stats.findMoments(sorted: sorted, content: content, nameFor: nameFor)
        stats.senderNames = Dictionary(Set(content.map(\.sender)).filter { !$0.isEmpty }.map { ($0, nameFor($0)) },
                                       uniquingKeysWith: { a, _ in a })
        stats.findHabits(sorted: sorted, content: content, calendar: calendar)
        stats.findPeople(sorted: sorted, content: content, calendar: calendar, nameFor: nameFor)
        stats.findVocabulary(content: content, nameFor: nameFor, calendar: calendar)
        return stats
    }

    private static func top(_ counts: [String: Int], _ n: Int) -> [Ranked] {
        counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .prefix(n).map { Ranked(label: $0.key, count: $0.value) }
    }
}

enum TextAnalysis {
    /// The two- and three-word groups in a message worth counting: at least one real word in them,
    /// not just filler like "i know" or "do you".
    static func phrases(in words: [String]) -> [String] {
        var out: [String] = []
        for n in [2, 3] where words.count >= n {
            for i in 0...(words.count - n) {
                let gram = words[i..<(i + n)]
                guard gram.allSatisfy({ $0.count >= 2 && !isLaugh($0) }), gram.contains(where: isInteresting) else { continue }
                out.append(gram.joined(separator: " "))
            }
        }
        return out
    }

    /// The most-used phrases, without near-duplicates: a shorter phrase is dropped when nearly all its
    /// uses are inside a longer one already picked ("love you so" vs "love you so much"), and the other way round.
    static func topPhrases(_ counts: [String: Int], limit: Int = 5, minimum: Int = 3) -> [Ranked] {
        var picked: [Ranked] = []
        for (phrase, count) in counts.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }) where count >= minimum {
            guard picked.count < limit else { break }
            let overlaps = picked.contains { p in
                (p.label.contains(phrase) || phrase.contains(p.label)) && Double(min(p.count, count)) >= 0.75 * Double(max(p.count, count))
            }
            if !overlaps { picked.append(Ranked(label: phrase, count: count)) }
        }
        return picked
    }

    static func words(in text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .filter { !$0.contains("http") && !$0.contains("www.") }
            .flatMap { $0.split(whereSeparator: { !($0.isLetter || $0 == "'" || $0 == "’") }) }
            .map { $0.replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: "'")) }
            .filter { !$0.isEmpty }
    }

    static func isInteresting(_ word: String) -> Bool {
        word.count >= 3 && !stopWords.contains(word) && !isLaugh(word)
    }

    static func isLaugh(_ word: String) -> Bool {
        if ["lol", "lmao", "lmfao", "rofl", "lolol", "hah"].contains(word) { return true }
        let haha = word.replacingOccurrences(of: "ha", with: "")
        let hehe = word.replacingOccurrences(of: "he", with: "")
        return word.count >= 4 && (haha.isEmpty || haha == "h" || hehe.isEmpty)
    }

    static func laughCount(text: String, words: [String]) -> Int {
        let wordLaughs = words.filter(isLaugh).count
        let emojiLaughs = text.filter { $0 == "😂" || $0 == "🤣" }.count
        return wordLaughs + (emojiLaughs > 0 ? 1 : 0)
    }

    static func saysLoveYou(text: String, words: [String]) -> Bool {
        let t = text.lowercased()
        return t.contains("love you") || t.contains("love u") || t.contains("luv you") || t.contains("luv u")
            || t.contains("love ya") || words.contains("ily")
    }

    static func emojis(in text: String) -> [String] {
        text.compactMap { ch -> String? in
            guard let s = ch.unicodeScalars.first, s.value != 0xFFFC else { return nil }
            let p = s.properties
            guard p.isEmoji, p.isEmojiPresentation || ch.unicodeScalars.count > 1 || s.value > 0x238C else { return nil }
            return String(ch)
        }
    }

    /// Words one side uses far more than the other.
    static func signatureWords(mine: [String: Int], theirs: [String: Int]) -> [String] {
        mine.compactMap { word, count -> (String, Double)? in
            guard count >= 4 else { return nil }
            let other = theirs[word] ?? 0
            let share = Double(count) / Double(count + other)
            guard share >= 0.7 else { return nil }
            return (word, share * log(Double(count)))
        }
        .sorted { $0.1 > $1.1 }
        .prefix(3).map(\.0)
    }

    static let stopWords: Set<String> = [
        "the", "and", "you", "that", "for", "are", "but", "not", "with", "this", "have", "was", "just", "its", "it's",
        "i'm", "im", "can", "what", "all", "your", "get", "out", "about", "like", "know", "they", "will", "how", "when",
        "too", "yeah", "yes", "now", "then", "there", "one", "did", "dont", "don't", "got", "she", "her", "him", "his",
        "has", "had", "were", "been", "would", "could", "should", "also", "from", "our", "who", "why", "where", "some",
        "any", "more", "much", "very", "really", "here", "see", "think", "going", "gonna", "want", "need", "okay", "yep",
        "yup", "lol", "omg", "well", "back", "time", "let", "i'll", "i've", "i'd", "you're", "that's", "thats", "can't",
        "cant", "didn't", "didnt", "isn't", "doesn't", "won't", "wasn't", "there's", "what's", "he's", "she's", "we're",
        "they're", "make", "made", "say", "said", "good", "sure", "still", "even", "only", "them", "their", "than",
        "into", "over", "after", "before", "because", "cause", "cuz", "which", "way", "thing", "things", "something",
        "anything", "nothing", "maybe", "today", "day", "come", "into", "take", "lot", "right", "off", "ok", "these",
        "those", "does", "doing", "being", "other", "same", "sent", "image", "photo", "attachment", "loved", "liked",
        "laughed", "emphasized", "questioned", "disliked", "you'll", "we'll", "let's", "lets", "ill", "ive", "youre",
        "didn", "don", "doesn", "aren't", "ya", "yea", "yeah", "nah", "haha", "hahaha", "mine", "mean", "feel", "look",
        "via", "tho", "though", "probably", "actually", "pretty", "kinda", "first", "last", "next", "two", "new",
    ]
}
