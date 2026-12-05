import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A word or phrase this thread made its own.
struct VocabEntry: Identifiable, Sendable, Codable {
    var term: String
    var isPhrase: Bool
    var count: Int
    var days: Int
    var firstDate: Date
    /// Who used it first.
    var coinedBy: String
    /// Everyone who's used it, most first.
    var users: [Ranked]
    /// The first message it appeared in.
    var example: ChatMessage
    var id: String { term }
}

extension WrappedStats {
    /// Finds the thread's own vocabulary: made-up words (repeated, spread over several days, not in the
    /// dictionary) and set phrases (word groups that almost always appear together).
    mutating func findVocabulary(content: [ChatMessage], nameFor: (String) -> String, calendar: Calendar) {
        struct Tally { var count = 0; var days = Set<Date>(); var users: [String: Int] = [:]; var first: ChatMessage?; var capitalized = 0 }
        var words: [String: Tally] = [:]
        var phrases: [String: Tally] = [:]
        var wordTotals: [String: Int] = [:]

        func who(_ m: ChatMessage) -> String { m.isFromMe ? "You" : nameFor(m.sender) }

        for m in content where !m.text.isEmpty && !m.text.contains("http") {
            let day = calendar.startOfDay(for: m.date)
            // Keep original casing to spot proper nouns (capitalized mid-sentence).
            let raw = m.text.split(whereSeparator: { !($0.isLetter || $0 == "'" || $0 == "’") }).map(String.init)
            let tokens = raw.map { $0.lowercased().replacingOccurrences(of: "’", with: "'") }
            for (i, w) in tokens.enumerated() {
                wordTotals[w, default: 0] += 1
                guard w.count >= 3, !TextAnalysis.stopWords.contains(w), !TextAnalysis.isLaugh(w) else { continue }
                var t = words[w] ?? Tally()
                t.count += 1
                t.days.insert(day)
                t.users[who(m), default: 0] += 1
                if t.first == nil { t.first = m }
                if i > 0, raw[i].first?.isUppercase == true { t.capitalized += 1 }
                words[w] = t
            }
            for n in [2, 3] where tokens.count >= n {
                for i in 0...(tokens.count - n) {
                    let gram = Array(tokens[i..<(i + n)])
                    guard gram.allSatisfy({ $0.count >= 2 }), gram.filter({ !TextAnalysis.stopWords.contains($0) && $0.count >= 3 }).count >= 2 else { continue }
                    let key = gram.joined(separator: " ")
                    var t = phrases[key] ?? Tally()
                    t.count += 1
                    t.days.insert(day)
                    t.users[who(m), default: 0] += 1
                    if t.first == nil { t.first = m }
                    phrases[key] = t
                }
            }
        }

        // Names of people in the thread aren't vocabulary.
        var names = Set<String>()
        for s in Set(content.map(\.sender)) where !s.isEmpty {
            for part in nameFor(s).lowercased().split(separator: " ") { names.insert(String(part)) }
        }
        for part in title.lowercased().split(separator: " ") { names.insert(String(part)) }

        let minUses = max(8, total / 15_000)
        // An inside word is shared: at least two people use it a few times each. (One person's habit is
        // more often a typo, a name, or a brand than something the group made up.)
        func shared(_ t: Tally) -> Bool { t.users.values.filter { $0 >= 3 }.count >= 2 }
        let wordCandidates = words.filter { w, t in
            t.count >= minUses && t.days.count >= 5 && shared(t) && !names.contains(w) && !Lexicon.commonSlang.contains(w)
                && Double(t.capitalized) / Double(t.count) < 0.5 && !w.contains(where: \.isNumber)
        }
        // One trip to the system dictionary for every candidate and its likely real spellings
        // (it wants the main thread).
        let candidateWords = Array(wordCandidates.keys)
        let known = Lexicon.knownWords(candidateWords.flatMap { [$0] + Lexicon.realSpellings($0) })
        func isMadeUp(_ w: String) -> Bool {
            !known.contains(w) && !Lexicon.realSpellings(w).contains(where: known.contains)
        }

        func entry(_ term: String, _ t: Tally, phrase: Bool) -> VocabEntry {
            let users = t.users.map { Ranked(label: $0.key, count: $0.value) }.sorted { $0.count > $1.count }
            return VocabEntry(term: term, isPhrase: phrase, count: t.count, days: t.days.count, firstDate: t.first!.date,
                              coinedBy: who(t.first!), users: users, example: t.first!)
        }
        func score(_ t: Tally) -> Double {
            Double(t.count) * log(Double(t.days.count) + 1) * (t.users.count >= 2 ? 1.6 : 1)
        }

        let madeUp = wordCandidates.filter { isMadeUp($0.key) }
            .sorted { score($0.value) > score($1.value) }
            .prefix(8).map { entry($0.key, $0.value, phrase: false) }

        // Set phrases: they show up together most of the times their rarest word appears at all.
        let setPhrases = phrases.filter { key, t in
            guard t.count >= max(10, minUses), t.days.count >= 6, shared(t), !Lexicon.commonPhrases.contains(key) else { return false }
            let rarest = key.split(separator: " ").compactMap { wordTotals[String($0)] }.min() ?? Int.max
            return Double(t.count) / Double(rarest) >= 0.6 && !key.split(separator: " ").contains { names.contains(String($0)) }
        }
        .sorted { score($0.value) > score($1.value) }
        // Drop a pair already inside a chosen triple, and any phrase built on a made-up word already listed.
        var chosen: [VocabEntry] = []
        let madeUpTerms = Set(madeUp.map(\.term))
        for (key, t) in setPhrases where chosen.count < 4 {
            if chosen.contains(where: { $0.term.contains(key) || key.contains($0.term) }) { continue }
            if key.split(separator: " ").contains(where: { madeUpTerms.contains(String($0)) }) { continue }
            chosen.append(entry(key, t, phrase: true))
        }

        vocabulary = (madeUp + chosen).sorted { $0.count > $1.count }
    }
}

enum Lexicon {
    /// Common texting slang: not invented by this thread, even if the dictionary doesn't know it.
    static let commonSlang: Set<String> = [
        "lol", "lmao", "lmfao", "omg", "omfg", "tbh", "ngl", "idk", "idc", "imo", "imho", "smh", "brb", "btw", "rn", "wyd", "hbu",
        "ily", "jk", "ttyl", "irl", "lowkey", "highkey", "bae", "yeet", "ofc", "pls", "plz", "thx", "ty", "np", "nvm", "omw",
        "fyi", "asap", "gonna", "wanna", "gotta", "kinda", "sorta", "yall", "y'all", "ain't", "dunno", "lemme", "gimme", "tho",
        "thru", "cuz", "bc", "abt", "prob", "probs", "def", "obvi", "totes", "srsly", "ok", "okk", "kk", "yay", "ugh", "hmm",
        "hmmm", "yup", "nope", "yeah", "yea", "nah", "aww", "awww", "ooh", "oooh", "whoa", "woah", "haha", "hehe", "fr", "ong",
        "sus", "bruh", "deadass", "periodt", "slay", "vibe", "vibes", "tbf", "iirc", "afaik", "wtf", "wth", "stfu", "ffs",
        "selfie", "emoji", "facetime", "insta", "snapchat", "tiktok", "venmo", "uber", "lyft", "netflix", "spotify", "airbnb",
    ]

    /// Everyday phrases that are nobody's inside joke.
    static let commonPhrases: Set<String> = [
        "good morning", "good night", "love you", "on my way", "see you", "see you soon", "thank you", "let me know",
        "sounds good", "happy birthday", "merry christmas", "happy new year", "talk soon", "miss you", "how are you",
        "no worries", "of course", "right now", "last night", "this weekend", "next week", "very much", "so much",
        "call me", "text me", "good luck", "feel better", "what time", "on the way", "be there", "get home", "got home",
    ]

    /// Real words a candidate might be: stretched ("soooo" → "so"), missing an apostrophe ("theyre" → "they're"),
    /// or a proper noun typed in lowercase ("chipotle" → "Chipotle").
    static func realSpellings(_ w: String) -> [String] {
        var out = unstretched(w)
        let chars = Array(w)
        for k in 1...3 where chars.count > k + 1 {
            out.append(String(chars[..<(chars.count - k)]) + "'" + String(chars[(chars.count - k)...]))
        }
        out.append(w.prefix(1).uppercased() + w.dropFirst())
        return out
    }

    /// "soooo" → ["so", "soo"]: stretched spellings of real words aren't made up.
    static func unstretched(_ w: String) -> [String] {
        guard w.count >= 3 else { return [] }
        var once = "", twice = ""
        var prev: Character?, run = 0
        for c in w {
            run = c == prev ? run + 1 : 1
            prev = c
            if run <= 1 { once.append(c) }
            if run <= 2 { twice.append(c) }
        }
        return Array(Set([once, twice].filter { $0 != w }))
    }

    /// Which of these words the system dictionary knows.
    static func knownWords(_ words: [String]) -> Set<String> {
        guard !words.isEmpty else { return [] }
        if Thread.isMainThread { return check(words) }
        return DispatchQueue.main.sync { check(words) }
    }

    private static func check(_ words: [String]) -> Set<String> {
        var known = Set<String>()
        #if canImport(UIKit)
        let checker = UITextChecker()
        for w in words {
            let range = NSRange(location: 0, length: (w as NSString).length)
            if checker.rangeOfMisspelledWord(in: w, range: range, startingAt: 0, wrap: false, language: "en_US").location == NSNotFound {
                known.insert(w)
            }
        }
        #elseif canImport(AppKit)
        let checker = NSSpellChecker.shared
        for w in words where checker.checkSpelling(of: w, startingAt: 0, language: "en", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound {
            known.insert(w)
        }
        #endif
        return known
    }
}
