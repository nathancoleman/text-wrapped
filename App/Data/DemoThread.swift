import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A synthetic thread so the app can be tried without importing anything.
enum DemoThread {
    static let handle = "5551234567"
    static let name = "Alex"

    static let conversation = Conversation(
        id: "demo", chatIDs: [], handles: [handle], groupName: "", title: "Alex (demo)",
        messageCount: 0, firstDate: nil, lastDate: nil)

    private static let photoSubjects: [(String, UInt32, UInt32)] = [
        ("🏔️", 0x1E3A8A, 0x60A5FA), ("🐶", 0xB45309, 0xFCD34D), ("🌅", 0xBE185D, 0xFDBA74), ("🍕", 0x991B1B, 0xFCA5A5),
        ("🎢", 0x5B21B6, 0xC4B5FD), ("🏖️", 0x0E7490, 0xA5F3FC), ("🎄", 0x14532D, 0x86EFAC), ("🎂", 0x9D174D, 0xF9A8D4),
        ("🧗", 0x3F3F46, 0xD4D4D8), ("🌮", 0x854D0E, 0xFDE68A), ("🎆", 0x111827, 0x818CF8), ("🌸", 0x831843, 0xFBCFE8),
    ]

    static var photoDirectory: URL { URL.cachesDirectory.appending(path: "demo-photos") }

    /// Draws the demo "photos" (a gradient and a big emoji) once and returns their folder.
    static func preparePhotos() -> URL {
        let dir = photoDirectory
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for (i, subject) in photoSubjects.enumerated() {
            let url = dir.appending(path: "\(i).jpg")
            guard !fm.fileExists(atPath: url.path) else { continue }
            let size = 900
            guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { continue }
            func color(_ hex: UInt32) -> CGColor {
                CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
            }
            let gradient = CGGradient(colorsSpace: nil, colors: [color(subject.1), color(subject.2)] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size, y: size), options: [])
            let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 420, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: subject.0, attributes: [kCTFontAttributeName as NSAttributedString.Key: font]))
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            ctx.textPosition = CGPoint(x: (CGFloat(size) - bounds.width) / 2 - bounds.minX, y: (CGFloat(size) - bounds.height) / 2 - bounds.minY)
            CTLineDraw(line, ctx)
            guard let image = ctx.makeImage(),
                  let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(dest, image, nil)
            CGImageDestinationFinalize(dest)
        }
        return dir
    }

    /// A stand-in face for the demo: a gradient circle with an emoji.
    static func avatar(_ emoji: String, _ c0: UInt32, _ c1: UInt32) -> Data? {
        let size = 480
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        func color(_ hex: UInt32) -> CGColor {
            CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let gradient = CGGradient(colorsSpace: nil, colors: [color(c0), color(c1)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size, y: size), options: [])
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 260, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [kCTFontAttributeName as NSAttributedString.Key: font]))
        let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.textPosition = CGPoint(x: (CGFloat(size) - b.width) / 2 - b.minX, y: (CGFloat(size) - b.height) / 2 - b.minY)
        CTLineDraw(line, ctx)
        guard let image = ctx.makeImage() else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    static func messages() -> [ChatMessage] { messages(seed: 42, handle: handle, start: DateComponents(year: 2011, month: 6, day: 14, hour: 19, minute: 42)) }

    /// A demo year across three threads: Alex (since 2011), plus Sam and Jordan, who are new this year.
    static func year(_ year: Int) -> YearInText {
        let people: [(String, String, UInt64, DateComponents)] = [
            (handle, name, 42, DateComponents(year: 2011, month: 6, day: 14, hour: 19, minute: 42)),
            ("5559876543", "Sam", 7, DateComponents(year: year, month: 3, day: 2, hour: 12)),
            ("5552223333", "Jordan", 99, DateComponents(year: year, month: 7, day: 19, hour: 9)),
        ]
        var conversations: [Conversation] = []
        var entries: [(chatID: Int64, message: ChatMessage)] = []
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: year))!, end = cal.date(from: DateComponents(year: year + 1))!
        var lastBefore: [Int64: Date] = [:]
        for (i, p) in people.enumerated() {
            let all = i == 0 ? messages() : messages(seed: p.2, handle: p.0, start: p.3, planted: false)
            let chatID = Int64(i + 1)
            conversations.append(Conversation(id: "demo-\(i)", chatIDs: [chatID], handles: [p.0], groupName: "", title: p.1,
                                              messageCount: all.count, firstDate: all.first?.date, lastDate: all.last?.date))
            entries += all.filter { $0.date >= start && $0.date < end }.map { (chatID, $0) }
            lastBefore[chatID] = all.last { $0.date < start }?.date
        }
        entries.sort { $0.message.date < $1.message.date }
        var y = YearInText.compute(year: year, entries: entries, conversations: conversations, lastBefore: lastBefore)
        let faces: [String: Data?] = ["demo-0": avatar("😎", 0xFF4F8B, 0xFFB86B), "demo-1": avatar("🤠", 0x34C759, 0xB4F5C3), "demo-2": avatar("🦊", 0xFF9500, 0xFFD60A)]
        for kp in [\YearInText.top, \YearInText.newPeople, \YearInText.reconnected] {
            for i in y[keyPath: kp].indices { y[keyPath: kp][i].avatars = faces[y[keyPath: kp][i].id].flatMap { $0 }.map { [$0] } }
        }
        y.myPhoto = avatar("🙂", 0x2B6BFF, 0x7FD1FF)
        return y
    }

    static func messages(seed: UInt64, handle: String, start startComponents: DateComponents, planted plantMoments: Bool = true) -> [ChatMessage] {
        var rng = SplitMix64(seed: seed)
        let cal = Calendar.current
        let start = cal.date(from: startComponents)!
        let firstLove = cal.date(from: DateComponents(year: 2012, month: 8, day: 20))!
        let end = Date()
        var out: [ChatMessage] = []
        var counter = 0

        func add(_ date: Date, _ fromMe: Bool, _ text: String, photo: Int? = nil) -> String {
            counter += 1
            let guid = "demo-\(seed)-\(counter)"
            out.append(ChatMessage(guid: guid, date: date, isFromMe: fromMe, sender: fromMe ? "" : handle, text: text,
                                   reaction: nil, hasAttachment: photo != nil, photos: photo.map { ["\($0 % photoSubjects.count).jpg"] } ?? []))
            return guid
        }
        func react(_ date: Date, _ fromMe: Bool, _ reaction: Reaction, to guid: String) {
            out.append(ChatMessage(date: date, isFromMe: fromMe, sender: fromMe ? "" : handle, text: "", reaction: reaction,
                                   hasAttachment: false, reactsTo: guid))
        }

        if plantMoments {
            _ = add(start, false, "hey it's Alex from the climbing gym 👋")
            _ = add(start.addingTimeInterval(240), true, "oh hey!! glad you texted")
        } else {
            _ = add(start, false, "hey! great meeting you today")
            _ = add(start.addingTimeInterval(300), true, "you too!! let's hang soon")
        }

        let mine = [
            "omw", "running 5 min late sorry", "dinner tonight?", "did you see that", "lmao", "haha stop 😂", "love you",
            "can you grab oat milk", "the dog ate my sock again 🐶", "miss you", "pizza or tacos", "tacos obviously 🌮",
            "call me when you're free", "ok that's hilarious", "new episode is out!!", "I'm so tired", "coffee?",
            "where are you", "home now", "good morning ☀️", "night 😴", "climbing tomorrow?", "send me that photo",
            "ugh work", "you're the best", "wanna do brunch sunday", "booked it!", "lol", "🥹", "on the train",
            "that was a total snackrifice", "pure blorbo behavior", "feeling very blorbo today", "certified goblin hours",
        ]
        let theirs = [
            "hahaha", "yes!!", "dinner sounds amazing", "omg 😂😂", "love you too", "be there in 10", "I'm outside",
            "climbing was brutal today 🧗", "pizza", "did you feed the dog", "wait what", "SO good", "can't wait",
            "this song is stuck in my head", "brunch yes", "running late 🙃", "good morning!!", "sleep well ❤️",
            "look at this sunset", "😍", "tacos tonight?", "you up?", "I got the tickets!!", "lmaooo", "ok ok",
            "coffee always ☕️", "miss you more", "heading home", "that's wild", "proud of you",
            "worth the snackrifice honestly", "blorbo", "it's goblin hours again", "we are so back in goblin hours",
        ]

        // Planted moments, so the memorable pages have something worth remembering.
        let planted: [(DateComponents, Bool, String, Reaction?, String?)] = [
            (DateComponents(year: 2012, month: 8, day: 19, hour: 23, minute: 12), false,
             "ok I have to say it before I lose my nerve. I love you. like a lot. that's it that's the text", .love, "I love you too 🥹 I've been waiting for you to say it"),
            (DateComponents(year: 2015, month: 2, day: 3, hour: 18, minute: 30), true,
             "the dog just stole an entire rotisserie chicken off the counter and is staring at me like I'm the problem", .laugh, "HAHAHAHA I'm crying 😂😂"),
            (DateComponents(year: 2018, month: 9, day: 15, hour: 21, minute: 5), false,
             "I know today was hard but I'm so proud of you. you showed up for everyone and nobody saw how much it took. I did. I'm lucky I get to be the one who sees it", .love, "this means so much ❤️ thank you"),
            (DateComponents(year: 2021, month: 4, day: 12, hour: 14, minute: 2), false,
             "update: I tried to parallel park and a crowd formed. a CROWD. someone clapped when I gave up", .laugh, "LMAOOO not the applause 😂"),
            (DateComponents(year: 2013, month: 12, day: 24, hour: 22, minute: 10), false,
             "ok I'm outside your parents' house with a pie I made myself and I am TERRIFIED. if your dad asks I bought it", .laugh, "HAHAHA he's going to know 😂 get in here"),
            (DateComponents(year: 2016, month: 6, day: 2, hour: 9, minute: 15), true,
             "I got the job!!!! the one I didn't think I had a shot at. you were the first person I wanted to tell", .love, "I KNEW IT. so proud of you ❤️"),
            (DateComponents(year: 2017, month: 3, day: 11, hour: 23, minute: 30), false,
             "I can't sleep so I'm just going to say all of it. This year was the hardest one I've had, and every single bad day you texted me something stupid at exactly the right moment. The dog photos. The voice memo of you trying to sing in the car. The time you drove two hours with soup because I said I had a cold. I don't think I ever told you how much that held me together. So: thank you. I mean it more than I know how to say. Okay going to sleep now, don't make this weird tomorrow", .love, "I'm not crying you're crying ❤️ always"),
            (DateComponents(year: 2019, month: 10, day: 5, hour: 20, minute: 40), false,
             "remember when we got lost driving to that cabin and ended up eating gas station nachos on the hood of the car? still one of my favorite nights", .love, "best nachos of my life 🥹"),
            (DateComponents(year: 2023, month: 7, day: 8, hour: 16, minute: 0), true,
             "just watched the dog try to make friends with a statue for ten full minutes. he brought it a stick", .laugh, "LMAOOO he's so polite 😂"),
            (DateComponents(year: 2025, month: 11, day: 27, hour: 10, minute: 45), true,
             "happy thanksgiving to my favorite person. thank you for this year, for every dumb text and every long call. I'd pick you every time", .love, "you're going to make me cry at the table 😭 love you"),
        ]
        var plantedByDay: [Date: [(DateComponents, Bool, String, Reaction?, String?)]] = [:]
        for p in planted where plantMoments { plantedByDay[cal.startOfDay(for: cal.date(from: p.0)!), default: []].append(p) }

        var day = cal.startOfDay(for: start.addingTimeInterval(86_400))
        var photoIndex = 0
        var recent: [(guid: String, fromMe: Bool)] = []
        var reacted = Set<String>()
        while day < end {
            if rng.nextDouble() > 0.12 || plantedByDay[day] != nil {
                let weekend = [1, 7].contains(cal.component(.weekday, from: day))
                let burst = Int(rng.nextDouble() * (weekend ? 50 : 30)) + 3
                var t = day.addingTimeInterval(7 * 3600 + rng.nextDouble() * 4 * 3600)
                var fromMe = rng.nextDouble() < 0.47
                for _ in 0..<burst {
                    t.addTimeInterval(20 + pow(rng.nextDouble(), 3) * 5400)
                    if cal.startOfDay(for: t) != day || t > end { break }
                    if rng.nextDouble() < 0.55 { fromMe.toggle() }
                    if rng.nextDouble() < 0.06, let target = recent.last(where: { $0.fromMe != fromMe && !reacted.contains($0.guid) }) {
                        // Like Messages: one tapback per person per message.
                        let r: Reaction = [.love, .love, .laugh, .laugh, .like, .emphasize][Int(rng.nextDouble() * 6)]
                        react(t, fromMe, r, to: target.guid)
                        reacted.insert(target.guid)
                        continue
                    }
                    let bank = (fromMe ? mine : theirs).filter { t >= firstLove || !$0.contains("love") }
                    let guid = add(t, fromMe, bank[Int(rng.nextDouble() * Double(bank.count))])
                    recent.append((guid, fromMe))
                    if recent.count > 10 { recent.removeFirst() }
                }

                // A photo every couple of weeks; some get a big reaction.
                if rng.nextDouble() < 0.05 {
                    let pt = day.addingTimeInterval(13 * 3600 + rng.nextDouble() * 5 * 3600)
                    if pt < end {
                        let sender = rng.nextDouble() < 0.5
                        let guid = add(pt, sender, rng.nextDouble() < 0.4 ? "look!!" : "", photo: photoIndex)
                        photoIndex += 1
                        let roll = rng.nextDouble()
                        if roll < 0.35 {
                            react(pt.addingTimeInterval(30), !sender, .love, to: guid)
                            _ = add(pt.addingTimeInterval(60), !sender, ["omg 😍", "STOP this is so cute", "wow gorgeous"][Int(rng.nextDouble() * 3)])
                        } else if roll < 0.55 {
                            react(pt.addingTimeInterval(40), !sender, .laugh, to: guid)
                        }
                    }
                }

                for p in plantedByDay[day] ?? [] {
                    let at = cal.date(from: p.0)!
                    let guid = add(at, p.1, p.2)
                    if let r = p.3 { react(at.addingTimeInterval(20), !p.1, r, to: guid) }
                    if let reply = p.4 { _ = add(at.addingTimeInterval(45), !p.1, reply) }
                }

                if rng.nextDouble() < 0.15 {
                    let night = day.addingTimeInterval(86_400 + 3600 * (0.2 + rng.nextDouble() * 2))
                    if night < end {
                        _ = add(night, false, "you up?")
                        _ = add(night.addingTimeInterval(90), true, "always 😴")
                    }
                }
            }
            // A three-week quiet spell in early 2025.
            let next = cal.date(byAdding: .day, value: 1, to: day)!
            day = (cal.component(.year, from: next) == 2020 && cal.component(.month, from: next) == 1 && cal.component(.day, from: next) == 6)
                ? cal.date(byAdding: .day, value: 21, to: next)! : next
        }
        // Read receipts: each message is read a little before the reply (sometimes the reply waits hours).
        out.sort { $0.date < $1.date }
        var rng2 = SplitMix64(seed: 7)
        for i in out.indices where out[i].reaction == nil {
            guard let j = out[(i + 1)...].firstIndex(where: { $0.reaction == nil && $0.isFromMe != out[i].isFromMe }) else { continue }
            let gap = out[j].date.timeIntervalSince(out[i].date)
            let readAfter = min(gap * 0.6, 5 + rng2.nextDouble() * 900)
            out[i].dateRead = out[i].date.addingTimeInterval(readAfter)
            if rng2.nextDouble() < 0.008 { out[i].edited = true }
        }
        for _ in 0..<14 {
            let base = out[Int(rng2.nextDouble() * Double(out.count))]
            out.append(ChatMessage(date: base.date.addingTimeInterval(40), isFromMe: rng2.nextDouble() < 0.6, sender: handle, text: "",
                                   reaction: nil, hasAttachment: false, unsent: true))
        }
        return out.sorted { $0.date < $1.date }
    }
}

struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func nextDouble() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
