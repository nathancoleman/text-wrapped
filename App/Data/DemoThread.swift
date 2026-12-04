import Foundation

/// A synthetic thread so the app can be tried without importing anything.
enum DemoThread {
    static let handle = "5551234567"
    static let name = "Alex"

    static let conversation = Conversation(
        id: "demo", chatIDs: [], handles: [handle], groupName: "", title: "Alex (demo)",
        messageCount: 0, firstDate: nil, lastDate: nil)

    static func messages() -> [ChatMessage] {
        var rng = SplitMix64(seed: 42)
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: 2023, month: 5, day: 14, hour: 19, minute: 42))!
        let end = Date()
        var out: [ChatMessage] = [
            ChatMessage(date: start, isFromMe: false, sender: handle, text: "hey it's Alex from the climbing gym 👋", reaction: nil, hasAttachment: false),
            ChatMessage(date: start.addingTimeInterval(240), isFromMe: true, sender: "", text: "oh hey!! glad you texted", reaction: nil, hasAttachment: false),
        ]

        let mine = [
            "omw", "running 5 min late sorry", "dinner tonight?", "did you see that", "lmao", "haha stop 😂", "love you",
            "can you grab oat milk", "the dog ate my sock again 🐶", "miss you", "pizza or tacos", "tacos obviously 🌮",
            "call me when you're free", "ok that's hilarious", "new episode is out!!", "I'm so tired", "coffee?",
            "where are you", "home now", "good morning ☀️", "night 😴", "climbing tomorrow?", "send me that photo",
            "ugh work", "you're the best", "wanna do brunch sunday", "booked it!", "lol", "🥹", "on the train",
        ]
        let theirs = [
            "hahaha", "yes!!", "dinner sounds amazing", "omg 😂😂", "love you too", "be there in 10", "I'm outside",
            "climbing was brutal today 🧗", "pizza", "did you feed the dog", "wait what", "SO good", "can't wait",
            "this song is stuck in my head", "brunch yes", "running late 🙃", "good morning!!", "sleep well ❤️",
            "look at this sunset", "😍", "tacos tonight?", "you up?", "I got the tickets!!", "lmaooo", "ok ok",
            "coffee always ☕️", "miss you more", "heading home", "that's wild", "proud of you",
        ]

        var day = cal.startOfDay(for: start.addingTimeInterval(86_400))
        while day < end {
            let roll = rng.nextDouble()
            if roll > 0.12 {
                let weekend = [1, 7].contains(cal.component(.weekday, from: day))
                let burst = Int(rng.nextDouble() * (weekend ? 70 : 45)) + 3
                var t = day.addingTimeInterval(7 * 3600 + rng.nextDouble() * 4 * 3600)
                var fromMe = rng.nextDouble() < 0.47
                for _ in 0..<burst {
                    t.addTimeInterval(20 + pow(rng.nextDouble(), 3) * 5400)
                    if cal.startOfDay(for: t) != day || t > end { break }
                    if rng.nextDouble() < 0.55 { fromMe.toggle() }
                    if rng.nextDouble() < 0.06 {
                        let r: Reaction = [.love, .love, .laugh, .laugh, .like, .emphasize][Int(rng.nextDouble() * 6)]
                        out.append(ChatMessage(date: t, isFromMe: fromMe, sender: fromMe ? "" : handle, text: "", reaction: r, hasAttachment: false))
                        continue
                    }
                    let bank = fromMe ? mine : theirs
                    let text = bank[Int(rng.nextDouble() * Double(bank.count))]
                    out.append(ChatMessage(date: t, isFromMe: fromMe, sender: fromMe ? "" : handle, text: text, reaction: nil, hasAttachment: rng.nextDouble() < 0.04))
                }
                // Late-night spillover on some days.
                if rng.nextDouble() < 0.15 {
                    let night = day.addingTimeInterval(86_400 + 3600 * (0.2 + rng.nextDouble() * 2))
                    if night < end {
                        out.append(ChatMessage(date: night, isFromMe: false, sender: handle, text: "you up?", reaction: nil, hasAttachment: false))
                        out.append(ChatMessage(date: night.addingTimeInterval(90), isFromMe: true, sender: "", text: "always 😴", reaction: nil, hasAttachment: false))
                    }
                }
            }
            day = cal.date(byAdding: .day, value: rng.nextDouble() < 0.01 ? 9 : 1, to: day)!
        }
        return out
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
