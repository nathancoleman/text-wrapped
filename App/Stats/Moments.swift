import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A message worth remembering, with the reactions and replies that made it stand out.
struct Moment: Identifiable, Sendable, Codable {
    var message: ChatMessage
    var sender: String
    var reactions: [Reaction: Int]
    /// Replies from the other side that reacted to it (laughs, "omg", "love you too"…).
    var replies: [ChatMessage]
    var score: Double
    /// Nearby messages, shown faded so the moment makes sense. Optional so older wrap files still open.
    var before: [ChatMessage]? = nil
    var after: [ChatMessage]? = nil

    var id: String { message.guid.isEmpty ? "\(message.date.timeIntervalSince1970)" : message.guid }
    var reactionSymbols: String { Reaction.allCases.filter { (reactions[$0] ?? 0) > 0 }.map(\.symbol).joined(separator: " ") }
}

struct PhotoMoment: Identifiable, Sendable, Codable {
    var path: String
    var date: Date
    var sender: String
    var reactions: [Reaction: Int]
    var score: Double
    var caption: String?
    /// Where the image lives on this device (not stored in wrap files).
    var url: URL?
    /// The downscaled image itself, embedded when a wrap is sent from the Mac.
    var imageData: Data?

    var id: String { path }
    var reactionSymbols: String { Reaction.allCases.filter { (reactions[$0] ?? 0) > 0 }.map(\.symbol).joined(separator: " ") }

    private enum CodingKeys: String, CodingKey { case path, date, sender, reactions, score, caption, imageData }
}

/// One year of the thread, styled after the iOS of that year.
struct YearChapter: Identifiable, Sendable, Codable {
    var year: Int
    var messages: Int
    var mine: Int
    var busiestDay: DayCount?
    var topWord: String?
    var topEmoji: String?
    /// The year's best message: most loved or funniest, else its longest.
    var moment: Moment?
    /// Photo paths to try, best first; `photoPath` is the first one found on this device.
    var photoCandidates: [String] = []
    var photoPath: String?

    var id: Int { year }
}

/// A face for the first page: you and the people in the thread.
struct Avatar: Identifiable, Sendable, Codable {
    var name: String
    var isMe: Bool
    var imageData: Data?
    var id: String { (isMe ? "me:" : "them:") + name }

    var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap { $0.first(where: \.isLetter) }
        return letters.isEmpty ? "#" : String(letters).uppercased()
    }
}

struct Milestone: Identifiable, Sendable, Codable {
    var date: Date
    var title: String
    var detail: String
    var symbol: String
    var id: String { title }
}

extension WrappedStats {
    mutating func findMoments(sorted: [ChatMessage], content: [ChatMessage], nameFor: (String) -> String) {
        func name(_ m: ChatMessage) -> String { m.isFromMe ? "You" : nameFor(m.sender) }

        // Tapbacks by the message they point at. Older fallback reactions ("Loved “…”") only carry
        // the quoted text, so match those to the latest message with that text.
        var reactionsByGUID: [String: [Reaction: Int]] = [:]
        var latestGUIDForText: [String: String] = [:]
        for m in sorted {
            if let r = m.reaction {
                guard let target = m.reactsTo ?? latestGUIDForText[m.text] else { continue }
                reactionsByGUID[target, default: [:]][r, default: 0] += 1
            } else if !m.guid.isEmpty, !m.text.isEmpty {
                latestGUIDForText[m.text] = m.guid
            }
        }

        var loved: [Moment] = []
        var funny: [Moment] = []
        var photoCandidates: [PhotoMoment] = []

        /// Up to `count` messages on each side, as long as each is within 10 minutes of its neighbor.
        func context(_ i: Int, count: Int = 3) -> (before: [ChatMessage], after: [ChatMessage]) {
            var before: [ChatMessage] = []
            var j = i - 1
            while j >= 0, before.count < count, content[j + 1].date.timeIntervalSince(content[j].date) <= 600 {
                before.insert(content[j], at: 0); j -= 1
            }
            var after: [ChatMessage] = []
            j = i + 1
            while j < content.count, after.count < count, content[j].date.timeIntervalSince(content[j - 1].date) <= 600 {
                after.append(content[j]); j += 1
            }
            return (before, after)
        }

        for (i, m) in content.enumerated() {
            let r = m.guid.isEmpty ? [:] : reactionsByGUID[m.guid] ?? [:]
            let love = Double(r[.love] ?? 0), laugh = Double(r[.laugh] ?? 0)
            let emphasis = Double(r[.emphasize] ?? 0), like = Double(r[.like] ?? 0)

            var laughReplies: [ChatMessage] = []
            var warmReplies: [ChatMessage] = []
            var wowReplies: [ChatMessage] = []
            var j = i + 1
            while j < content.count, j <= i + 4 {
                let next = content[j]
                if next.date.timeIntervalSince(m.date) > 300 { break }
                if next.isFromMe != m.isFromMe || next.sender != m.sender, !next.text.isEmpty {
                    let words = TextAnalysis.words(in: next.text)
                    if TextAnalysis.laughCount(text: next.text, words: words) > 0 { laughReplies.append(next) }
                    if TextAnalysis.isWarm(text: next.text, words: words) { warmReplies.append(next) }
                    if TextAnalysis.isWow(text: next.text, words: words) { wowReplies.append(next) }
                }
                j += 1
            }

            if !m.photos.isEmpty {
                let score = love * 3 + laugh * 2 + emphasis * 2 + like + Double(wowReplies.count) * 2
                    + Double(warmReplies.count) * 1.5 + Double(laughReplies.count)
                for path in m.photos {
                    photoCandidates.append(PhotoMoment(path: path, date: m.date, sender: name(m), reactions: r, score: score,
                                                       caption: m.text.isEmpty ? nil : m.text))
                }
            }

            guard m.text.count >= 12 else { continue }
            let words = TextAnalysis.words(in: m.text)
            let heartfelt = TextAnalysis.isWarm(text: m.text, words: words)
            // Short texts ("night!") get warm replies all the time; favor substance.
            let lovedScore = love * 3 + emphasis * 2.5 + like + (warmReplies.isEmpty ? 0 : 2)
                + (heartfelt ? 1 : 0) + min(Double(m.text.count) / 60, 3)
            if m.text.count >= 20 || love + emphasis >= 2,
               love + emphasis + like > 0 || !warmReplies.isEmpty || (heartfelt && m.text.count >= 160) {
                let ctx = context(i)
                loved.append(Moment(message: m, sender: name(m), reactions: r, replies: Array(warmReplies.prefix(2)), score: lovedScore,
                                    before: ctx.before, after: ctx.after))
            }
            let laughs = laugh * 2.5 + Double(laughReplies.count) * 1.5 + emphasis * 0.5
            let funnyScore = laughs + min(Double(m.text.count) / 80, 1.5)
            if laughs >= 2.5, !heartfelt, TextAnalysis.laughCount(text: m.text, words: words) == 0 {
                let ctx = context(i)
                funny.append(Moment(message: m, sender: name(m), reactions: r, replies: Array(laughReplies.prefix(2)), score: funnyScore,
                                    before: ctx.before, after: ctx.after))
            }
        }

        // Each year's best moment and photo.
        let cal = Calendar.current
        for i in chapters.indices {
            let y = chapters[i].year
            let inYear: (Date) -> Bool = { cal.component(.year, from: $0) == y }
            if let best = (loved + funny).filter({ inYear($0.message.date) }).max(by: { $0.score < $1.score }) {
                chapters[i].moment = best
            } else if let idx = content.indices.filter({ inYear(content[$0].date) && content[$0].text.count >= 20 })
                        .max(by: { content[$0].text.count < content[$1].text.count }) {
                let ctx = context(idx)
                chapters[i].moment = Moment(message: content[idx], sender: name(content[idx]), reactions: [:], replies: [], score: 0,
                                            before: ctx.before, after: ctx.after)
            }
            // Every photo of the year, best first: many may be offloaded to iCloud, so resolution
            // walks down this list until it finds one that's actually on this device.
            chapters[i].photoCandidates = photoCandidates.filter { inYear($0.date) }
                .sorted { $0.score == $1.score ? $0.date < $1.date : $0.score > $1.score }
                .map(\.path)
        }

        mostLoved = Self.spread(loved, count: 3, minDays: 30)
        let lovedIDs = Set(mostLoved.map(\.id))
        funniest = Self.spread(funny.filter { !lovedIDs.contains($0.id) }, count: 3, minDays: 14)

        // Every photo, ranked: best-reacted first; the rest interleaved across years so a thread with few
        // reactions still gets photos from its whole history. Resolution keeps the best ones on disk.
        let reacted = photoCandidates.filter { $0.score > 0 }.sorted { $0.score > $1.score }
        var byYear: [Int: [PhotoMoment]] = [:]
        for p in photoCandidates where p.score == 0 { byYear[Calendar.current.component(.year, from: p.date), default: []].append(p) }
        var interleaved: [PhotoMoment] = []
        let years = byYear.keys.sorted()
        var round = 0
        while interleaved.count < photoCandidates.count - reacted.count {
            for y in years where round < byYear[y]!.count { interleaved.append(byYear[y]![round]) }
            round += 1
        }
        photos = reacted + interleaved

        // The big dates.
        var marks: [Milestone] = []
        if let first = content.first {
            marks.append(Milestone(date: first.date, title: "First text", detail: "\(name(first)) reached out", symbol: "bubble.left.fill"))
        }
        if let first = content.first(where: { !$0.text.isEmpty }), let idx = content.firstIndex(of: first) {
            firstMessageAfter = context(idx).after
        }
        if let m = content.first(where: { !$0.photos.isEmpty }), let path = m.photos.first {
            let r = m.guid.isEmpty ? [:] : reactionsByGUID[m.guid] ?? [:]
            firstPhoto = PhotoMoment(path: path, date: m.date, sender: name(m), reactions: r, score: 0, caption: m.text.isEmpty ? nil : m.text)
        }
        if let firstPhoto = content.first(where: { !$0.photos.isEmpty }) {
            marks.append(Milestone(date: firstPhoto.date, title: "First photo", detail: "from \(name(firstPhoto))", symbol: "photo.fill"))
            // (The thumbnail on this row shows the earliest photo still on the device if this one was offloaded.)
        }
        if let i = content.firstIndex(where: { TextAnalysis.saysLoveYou(text: $0.text, words: TextAnalysis.words(in: $0.text)) }) {
            let m = content[i]
            firstLoveYou = Moment(message: m, sender: name(m), reactions: [:], replies: [], score: 0)
            marks.append(Milestone(date: m.date, title: "First “love you”", detail: "\(name(m)) said it first", symbol: "heart.fill"))
        }
        for n in [250_000, 100_000, 50_000, 10_000, 1_000] where content.count >= n {
            if marks.filter({ $0.symbol == "number" }).count >= 2 { break }
            marks.append(Milestone(date: content[n - 1].date, title: "Message #\(n.formatted())", detail: "sent by \(name(content[n - 1]))", symbol: "number"))
        }
        if let day = busiestDay {
            marks.append(Milestone(date: day.date, title: "Your biggest day", detail: "\(day.count.formatted()) messages", symbol: "flame.fill"))
        }
        if silenceDays >= 14, let silence = longestSilence {
            marks.append(Milestone(date: silence.to, title: "Back in touch", detail: "after \(silenceDays) quiet days", symbol: "arrow.uturn.left"))
        }
        milestones = marks.sorted { $0.date < $1.date }
    }

    /// The top-scoring moments, skipping ones too close in time to an earlier pick.
    private static func spread(_ moments: [Moment], count: Int, minDays: Double) -> [Moment] {
        var picks: [Moment] = []
        for m in moments.sorted(by: { $0.score > $1.score }) {
            guard picks.count < count else { break }
            if picks.allSatisfy({ abs($0.message.date.timeIntervalSince(m.message.date)) > minDays * 86_400 }) { picks.append(m) }
        }
        return picks.sorted { $0.message.date < $1.message.date }
    }

    /// Keeps the photos whose files exist under `root` (iCloud-only attachments are skipped).
    mutating func resolvePhotos(root: URL?, limit: Int = 7) {
        let fm = FileManager.default
        func locate(_ path: String) -> URL? {
            guard let root else { return nil }
            return [root.appending(path: path), root.appending(path: path + ".jpg")].first { fm.fileExists(atPath: $0.path) }
        }
        func usable(_ path: String) -> Bool {
            !["svg", "heics", "gif"].contains((path as NSString).pathExtension.lowercased())
        }
        let byPath = Dictionary(photos.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })

        // The best photos that are actually on this device.
        var kept: [PhotoMoment] = []
        var keptPaths = Set<String>()
        for photo in photos where kept.count < limit && usable(photo.path) {
            if photo.imageData != nil { kept.append(photo); keptPaths.insert(photo.path); continue }
            if let url = locate(photo.path) {
                var p = photo; p.url = url
                kept.append(p); keptPaths.insert(p.path)
            }
        }
        // Each year's best photo on this device.
        for i in chapters.indices {
            chapters[i].photoPath = chapters[i].photoCandidates.first { path in
                guard usable(path) else { return false }
                if keptPaths.contains(path) { return true }
                guard let url = locate(path), var p = byPath[path] else { return false }
                p.url = url
                kept.append(p); keptPaths.insert(path)
                return true
            }
            chapters[i].photoCandidates = chapters[i].photoPath.map { [$0] } ?? []
        }
        // The first photo, or the earliest one still on this device (flagged so the card says so).
        if let first = firstPhoto, first.imageData == nil {
            if let url = locate(first.path), usable(first.path) {
                firstPhoto?.url = url
                firstPhotoIsEarliestSaved = nil
            } else if let earliest = photos.filter({ usable($0.path) }).sorted(by: { $0.date < $1.date }).lazy
                        .compactMap({ p -> PhotoMoment? in locate(p.path).map { var q = p; q.url = $0; return q } }).first {
                firstPhoto = earliest
                firstPhotoIsEarliestSaved = true
            } else {
                firstPhoto = nil
            }
        }
        photos = kept
    }

    /// Embeds downscaled JPEGs so the wrap can travel to another device.
    mutating func embedPhotos(maxPixel: Int = 1600) {
        photos = photos.compactMap { photo in
            var p = photo
            if p.imageData == nil, let url = p.url { p.imageData = PhotoLoader.jpegData(url, maxPixel: maxPixel) }
            return p.imageData == nil ? nil : p
        }
        if var first = firstPhoto, first.imageData == nil, let url = first.url {
            first.imageData = PhotoLoader.jpegData(url, maxPixel: maxPixel)
            firstPhoto = first.imageData == nil ? nil : first
        }
    }
}

enum PhotoLoader {
    static func thumbnail(source: CGImageSource, maxPixel: Int) -> CGImage? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    static func thumbnail(_ photo: PhotoMoment, maxPixel: Int) -> CGImage? {
        let source: CGImageSource?
        if let data = photo.imageData { source = CGImageSourceCreateWithData(data as CFData, nil) }
        else if let url = photo.url { source = CGImageSourceCreateWithURL(url as CFURL, nil) }
        else { source = nil }
        return source.flatMap { thumbnail(source: $0, maxPixel: maxPixel) }
    }

    static func jpegData(_ url: URL, maxPixel: Int) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return jpegData(source: source, maxPixel: maxPixel)
    }

    static func jpegData(_ data: Data, maxPixel: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return jpegData(source: source, maxPixel: maxPixel)
    }

    private static func jpegData(source: CGImageSource, maxPixel: Int) -> Data? {
        guard let image = thumbnail(source: source, maxPixel: maxPixel) else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

extension TextAnalysis {
    static func isWarm(text: String, words: [String]) -> Bool {
        let set = Set(words)
        return saysLoveYou(text: text, words: words)
            || !set.isDisjoint(with: ["proud", "miss", "thank", "thanks", "grateful", "aww", "awww", "sweet", "remember", "means", "lucky"])
            || text.contains("❤️") || text.contains("🥹") || text.contains("🥰") || text.contains("😭")
    }

    static func isWow(text: String, words: [String]) -> Bool {
        let set = Set(words)
        return !set.isDisjoint(with: ["omg", "wow", "cute", "gorgeous", "beautiful", "stunning", "amazing", "obsessed", "adorable"])
            || text.contains("😍") || text.contains("🤩")
    }
}
