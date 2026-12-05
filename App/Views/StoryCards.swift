import Charts
import SwiftUI

struct StoryCard: View {
    let page: StoryPage
    let stats: WrappedStats

    var body: some View {
        card.environment(\.era, page.era(in: stats))
            .environment(\.senders, SenderDirectory(
                names: stats.senderNames ?? [:], fallback: stats.isGroup ? "Them" : stats.otherName,
                photos: stats.senderPhotos ?? [:], fallbackPhoto: stats.avatars?.first { !$0.isMe }?.imageData))
    }

    @ViewBuilder private var card: some View {
        let p = page.palette
        switch page {
        case .intro: IntroCard(stats: stats, palette: p)
        case .firstMessage: FirstMessageCard(stats: stats, palette: p)
        case .firstPhoto: FirstPhotoCard(stats: stats, palette: p)
        case .milestones: MilestonesCard(stats: stats, palette: p)
        case .lovedMessages: LovedMessagesCard(stats: stats, palette: p)
        case .funniest: FunniestCard(stats: stats, palette: p)
        case .photos: PhotosCard(stats: stats, palette: p)
        case .total: TotalCard(stats: stats, palette: p)
        case .split: SplitCard(stats: stats, palette: p)
        case .starter: StarterCard(stats: stats, palette: p)
        case .reply: ReplyCard(stats: stats, palette: p)
        case .leftOnRead: LeftOnReadCard(stats: stats, palette: p)
        case .habits: HabitsCard(stats: stats, palette: p)
        case .awards: AwardsCard(stats: stats, palette: p)
        case .clock: ClockCard(stats: stats, palette: p)
        case .streak: StreakCard(stats: stats, palette: p)
        case .words: WordsCard(stats: stats, palette: p)
        case .signature: SignatureCard(stats: stats, palette: p)
        case .vocabulary: VocabularyCard(stats: stats, palette: p)
        case .emoji: EmojiCard(stats: stats, palette: p)
        case .reactions: ReactionsCard(stats: stats, palette: p)
        case .love: LoveCard(stats: stats, palette: p)
        case .year(let y): YearCard(stats: stats, palette: p, year: y)
        case .summary: SummaryCard(stats: stats, palette: p)
        }
    }
}

private extension WrappedStats {
}

// MARK: - Cards

private struct IntroCard: View {
    @Environment(\.era) private var era
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Your thread, wrapped", barTitle: "Text Wrapped") {
            if let avatars = stats.avatars, !avatars.isEmpty {
                AvatarGroup(avatars: avatars)
                    .padding(.bottom, 4)
                    .reveal(0.05)
            }
            Text(stats.isGroup ? stats.title : "You &\n\(stats.otherName)")
                .font(era.display(stats.isGroup ? 52 : 68))
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: true)
                .eraEmboss(era)
                .reveal(0.15)
            Text(intro).font(era.text(22, bold: true)).opacity(0.9).eraEmboss(era).reveal(0.45)
            Text("It started in \(String(stats.firstYear)).")
                .font(era.text(17)).foregroundStyle(era == .widget || era == .glass ? palette.ink.opacity(0.75) : era.secondaryInk)
                .eraEmboss(era).reveal(0.8)
        }
    }

    private var intro: String {
        if stats.years >= 1 {
            let years = stats.years.rounded(.down) == stats.years.rounded() ? "\(Int(stats.years))" : String(format: "%.1f", stats.years)
            return "\(years) years of texts. Let's look back."
        }
        return "\(stats.spanDays) days of texts. Let's look back."
    }
}

private struct FirstMessageCard: View {
    @Environment(\.era) private var era
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Where it started", barTitle: stats.isGroup ? stats.title : stats.otherName) {
            if let first = stats.firstMessage {
                Text(Format.longDate(first.date)).font(era.display(44)).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true).eraEmboss(era).reveal(0.15)
                VStack(spacing: 8) {
                    MessageBubble(message: first, caption: stats.firstMessageSender + " · " + first.date.formatted(date: .omitted, time: .shortened), size: 19)
                    ForEach(Array((stats.firstMessageAfter ?? []).prefix(3).enumerated()), id: \.offset) { _, m in
                        ContextBubble(message: m)
                    }
                }
                .reveal(0.5)
                Text("The first text of \(stats.total.formatted()).").font(era.text(20, bold: true)).eraEmboss(era).reveal(0.9)
            }
        }
    }
}

private struct FirstPhotoCard: View {
    @Environment(\.era) private var era
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        if let photo = stats.firstPhoto {
            CardScaffold(palette: palette, eyebrow: stats.firstPhotoIsEarliestSaved == true ? "Earliest saved photo" : "First photo", barTitle: "Photos") {
                Text(Format.longDate(photo.date)).font(era.display(40)).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true).eraEmboss(era).reveal(0.1)
                EraPhoto(photo: photo, side: 270)
                    .frame(maxWidth: .infinity, alignment: photo.sender == "You" ? .trailing : .leading)
                    .reveal(0.35)
                HStack(spacing: 8) {
                    Text("from \(photo.sender)").font(era.text(17, bold: true))
                    if !photo.reactionSymbols.isEmpty { Text(photo.reactionSymbols) }
                }
                .eraEmboss(era)
                .reveal(0.6)
                if let caption = photo.caption {
                    Text("“\(caption)”").font(era.text(16)).fixedSize(horizontal: false, vertical: true).opacity(0.8).eraEmboss(era).reveal(0.8)
                }
            }
        }
    }
}

/// One year of the thread, dressed as the iOS of that year.
private struct YearCard: View {
    @Environment(\.era) private var era
    let stats: WrappedStats
    let palette: Palette
    let year: Int

    var body: some View {
        if let chapter = stats.chapters.first(where: { $0.year == year }) {
            let photo = chapter.photoPath.flatMap { path in stats.photos.first { $0.path == path } }
            CardScaffold(palette: palette, eyebrow: chapterLabel(chapter), barTitle: String(year)) {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(year)).font(era.display(era == .flat ? 84 : 72)).eraEmboss(era)
                    Spacer()
                    Text("\(chapter.messages.formatted()) texts").font(era.text(17, bold: true)).eraEmboss(era)
                }
                .reveal(0.1)

                HStack(spacing: 0) {
                    YearStat(label: "You sent", value: "\(Format.percent(chapter.mine, of: chapter.messages))%")
                    YearStat(label: "Biggest day", value: chapter.busiestDay.map { $0.date.formatted(.dateTime.month(.abbreviated).day()) } ?? "—")
                    YearStat(label: chapter.topEmoji != nil ? "Emoji" : "Word", value: chapter.topEmoji ?? chapter.topWord ?? "—")
                }
                .padding(.vertical, 14)
                .eraPanel()
                .reveal(0.3)

                if let moment = chapter.moment {
                    ConversationSnippet(moment: moment, caption: "\(moment.sender) · \(moment.message.date.formatted(.dateTime.month(.wide).day()))",
                                 contextCount: photo == nil ? 2 : 1, size: 17)
                        .padding(.top, 8)
                        .reveal(0.6)
                }

                if let photo {
                    EraPhoto(photo: photo)
                        .frame(maxWidth: .infinity, alignment: moment(isFromMe: chapter.moment?.message.isFromMe) ? .leading : .trailing)
                        .reveal(0.9)
                }
            }
        }
    }

    private func moment(isFromMe: Bool?) -> Bool { isFromMe ?? false }

    private func chapterLabel(_ chapter: YearChapter) -> String {
        guard let index = stats.chapters.firstIndex(where: { $0.year == chapter.year }) else { return "This year" }
        if index == 0 { return "Where it began" }
        if index == stats.chapters.count - 1 { return "This year" }
        return "Year \(index + 1)"
    }
}

private struct YearStat: View {
    @Environment(\.era) private var era

    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(era.display(22)).lineLimit(1).minimumScaleFactor(0.1)
            Text(era == .classic ? label : label.uppercased())
                .font(era.text(11, bold: true)).tracking(era == .classic ? 0 : 0.8)
                .foregroundStyle(era == .widget || era == .glass ? AnyShapeStyle(.secondary) : AnyShapeStyle(era.secondaryInk))
        }
        .frame(maxWidth: .infinity)
    }
}

/// A photo framed the way that year's iOS showed photos.
private struct EraPhoto: View {
    @Environment(\.era) private var era
    let photo: PhotoMoment
    var side: CGFloat = 190

    var body: some View {
        switch era {
        case .classic:
            PhotoView(photo: photo, maxPixel: 700)
                .frame(width: side, height: side)
                .padding(5)
                .background(.white)
                .overlay(Rectangle().stroke(Color(hex: 0x9AA3AE), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
        case .flat:
            PhotoView(photo: photo, maxPixel: 700).frame(width: side, height: side)
        default:
            PhotoView(photo: photo, maxPixel: 700)
                .frame(width: side, height: side)
                .clipShape(.rect(cornerRadius: era == .glass ? 28 : 20, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
        }
    }
}

private struct TotalCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Messages sent") {
            CountUp(value: stats.total).font(.display(84)).lineLimit(1).minimumScaleFactor(0.1).reveal(0.1)
            Text("messages, back and forth").font(.label(24, .bold)).reveal(0.3)
            VStack(alignment: .leading, spacing: 8) {
                Text("About \(Int(stats.perDay.rounded()).formatted()) a day, every day.")
                Text("You talked on \(stats.activeDays.formatted()) different days.")
            }
            .font(.label(19, .semibold))
            .opacity(0.85)
            .reveal(1.2)
        }
    }
}

private struct SplitCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Who talks more") {
            Text(headline).font(.display(42)).minimumScaleFactor(0.6).reveal(0.1)
            if stats.isGroup {
                VStack(spacing: 12) {
                    ForEach(Array(stats.leaderboard.prefix(6).enumerated()), id: \.offset) { i, row in
                        BarRow(label: row.label, count: row.count, max: stats.leaderboard.first?.count ?? 1, ink: palette.ink)
                            .reveal(0.35 + Double(i) * 0.1)
                    }
                }
            } else {
                VStack(spacing: 16) {
                    BarRow(label: "You", count: stats.me.messages, max: max(stats.me.messages, stats.them.messages), ink: palette.ink).reveal(0.4)
                    BarRow(label: stats.otherName, count: stats.them.messages, max: max(stats.me.messages, stats.them.messages), ink: palette.ink).reveal(0.55)
                }
                Text("You send \(Format.percent(stats.me.messages, of: stats.total))% of the messages.")
                    .font(.label(19, .semibold)).opacity(0.85).reveal(1.0)
            }
        }
    }

    private var headline: String {
        if stats.isGroup {
            guard let top = stats.leaderboard.first else { return "" }
            return top.label == "You" ? "You run this chat." : "\(top.label) runs this chat."
        }
        let share = Format.percent(stats.me.messages, of: stats.total)
        if (46...54).contains(share) { return "Perfectly balanced." }
        return share > 50 ? "You carry this thread." : "\(stats.otherName) carries this thread."
    }
}

private struct BarRow: View {
    let label: String
    let count: Int
    let max: Int
    let ink: Color
    @Environment(\.staticRender) private var staticRender
    @State private var grown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.label(17, .heavy)).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Text(count.formatted()).font(.label(17, .bold)).monospacedDigit()
            }
            GeometryReader { geo in
                Capsule().fill(ink.opacity(0.18))
                    .overlay(alignment: .leading) {
                        Capsule().fill(ink)
                            .frame(width: grown || staticRender ? Swift.max(10, geo.size.width * CGFloat(count) / CGFloat(Swift.max(max, 1))) : 10)
                    }
            }
            .frame(height: 16)
        }
        .onAppear { withAnimation(.spring(response: 1.1, dampingFraction: 0.8).delay(0.5)) { grown = true } }
    }
}

private struct StarterCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        let total = stats.me.starters + stats.them.starters
        let mine = Format.percent(stats.me.starters, of: total)
        CardScaffold(palette: palette, eyebrow: "Who texts first") {
            Text(mine >= 50 ? "You reach out first" : "\(stats.otherName) reaches out first").font(.display(42)).minimumScaleFactor(0.6).reveal(0.1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                CountUp(value: max(mine, 100 - mine), delay: 0.4)
                Text("%")
            }
            .font(.display(110))
            .reveal(0.3)
            Text("of the time, after a quiet stretch of 6+ hours. That's \(total.formatted()) conversations started.")
                .font(.label(19, .semibold)).opacity(0.85).reveal(1.0)
        }
    }
}

private struct ReplyCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Reply speed") {
            Text(headline).font(.display(42)).minimumScaleFactor(0.6).reveal(0.1)
            HStack(spacing: 14) {
                SpeedTile(label: "You", value: stats.me.medianReply, ink: palette.ink).reveal(0.4)
                SpeedTile(label: stats.otherName, value: stats.them.medianReply, ink: palette.ink).reveal(0.55)
            }
            Text("Typical time to reply, not counting overnight gaps.").font(.label(16, .semibold)).opacity(0.75).reveal(1.0)
        }
    }

    private var headline: String {
        guard let a = stats.me.medianReply, let b = stats.them.medianReply else { return "Always on." }
        if abs(a - b) < 15 { return "You're both lightning." }
        return a < b ? "You reply faster." : "\(stats.otherName) replies faster."
    }
}

private struct SpeedTile: View {
    let label: String
    let value: TimeInterval?
    let ink: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.label(15, .heavy)).fixedSize(horizontal: false, vertical: true).opacity(0.8)
            Text(value.map(Format.duration) ?? "—").font(.display(36)).lineLimit(1).minimumScaleFactor(0.1)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .eraPanel()
    }
}

private struct ClockCard: View {
    let stats: WrappedStats
    let palette: Palette
    @Environment(\.staticRender) private var staticRender
    @State private var grown = false

    var body: some View {
        let peak = stats.peakHour
        let lateNight = stats.me.lateNight + stats.them.lateNight
        CardScaffold(palette: palette, eyebrow: "When you text") {
            Text(peak >= 21 || peak < 4 ? "Night owls." : peak < 11 ? "Early birds." : "Peak hour: \(Format.hour(peak)).")
                .font(.display(46)).reveal(0.1)
            Chart(Array(stats.hours.enumerated()), id: \.offset) { item in
                BarMark(x: .value("Hour", item.offset), y: .value("Messages", grown || staticRender ? item.element : 0))
                    .foregroundStyle(item.offset == peak ? palette.ink : palette.ink.opacity(0.4))
                    .cornerRadius(3)
            }
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                    AxisValueLabel {
                        if let h = value.as(Int.self) { Text(Format.shortHour(h)).font(.label(12, .bold)).foregroundStyle(palette.ink.opacity(0.8)) }
                    }
                }
            }
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...(stats.hours.max() ?? 1))
            .frame(height: 190)
            .reveal(0.3)
            VStack(alignment: .leading, spacing: 8) {
                Text("Favorite day: \(Format.weekdays[stats.peakWeekday])s.")
                if lateNight > 0 { Text("\(lateNight.formatted()) texts between midnight and 4 AM.") }
            }
            .font(.label(19, .semibold)).opacity(0.85).reveal(1.0)
        }
        .onAppear { withAnimation(.spring(response: 1.2, dampingFraction: 0.85).delay(0.5)) { grown = true } }
    }
}

private struct StreakCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Longest streak") {
            if let streak = stats.longestStreak {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    CountUp(value: streak.days, delay: 0.3).font(.display(110))
                    Text("days").font(.display(36))
                }
                .reveal(0.1)
                Text("in a row without missing one, starting \(Format.shortDate(streak.start)).")
                    .font(.label(20, .semibold)).reveal(0.6)
            }
            if stats.silenceDays >= 2, let silence = stats.longestSilence {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Longest quiet spell").font(.label(14, .heavy)).tracking(1).opacity(0.7)
                    Text("\(stats.silenceDays) days, until \(Format.shortDate(silence.to)).").font(.label(19, .bold))
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .eraPanel()
                .reveal(1.1)
            }
        }
    }
}

private struct WordsCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Your top words") {
            RankedWordList(words: Array(stats.topWords.prefix(6)), phrases: stats.topPhrases ?? [])
        }
    }
}

/// Top words big, then the most-used phrases beneath them.
struct RankedWordList: View {
    let words: [Ranked]
    let phrases: [Ranked]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                HStack(alignment: .firstTextBaseline) {
                    Text("\(i + 1)").font(.label(18, .heavy)).opacity(0.5).frame(width: 26, alignment: .leading)
                    Text(word.label).font(.display(i == 0 ? 54 : max(28, 44 - CGFloat(i) * 4))).lineLimit(1).minimumScaleFactor(0.1)
                    Spacer()
                    Text(word.count.formatted()).font(.label(16, .bold)).opacity(0.7).monospacedDigit()
                }
                .reveal(0.15 + Double(i) * 0.12)
            }
            if !phrases.isEmpty {
                Text("TOP PHRASES").font(.label(13, .heavy)).tracking(2).opacity(0.7).padding(.top, 18)
                    .reveal(0.15 + Double(words.count) * 0.12)
                ForEach(Array(phrases.enumerated()), id: \.offset) { i, p in
                    HStack(alignment: .firstTextBaseline) {
                        Text("“\(p.label)”").font(.display(24)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(p.count.formatted()).font(.label(15, .bold)).opacity(0.7).monospacedDigit()
                    }
                    .padding(.vertical, 2)
                    .reveal(0.3 + Double(words.count + i) * 0.1)
                }
            }
        }
    }
}

private struct SignatureCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Signature words") {
            Text("Words that are so you.").font(.display(40)).minimumScaleFactor(0.6).reveal(0.1)
            HStack(alignment: .top, spacing: 14) {
                WordColumn(title: "You", words: stats.me.signatureWords, ink: palette.ink).reveal(0.4)
                WordColumn(title: stats.otherName, words: stats.them.signatureWords, ink: palette.ink).reveal(0.6)
            }
            Text("Words each of you uses way more than the other.").font(.label(16, .semibold)).opacity(0.75).reveal(1.0)
        }
    }
}

private struct WordColumn: View {
    let title: String
    let words: [String]
    let ink: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.label(15, .heavy)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
            if words.isEmpty {
                Text("—").font(.display(28))
            } else {
                ForEach(words, id: \.self) { Text("“\($0)”").font(.display(26)).lineLimit(1).minimumScaleFactor(0.1) }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .eraPanel()
    }
}

private struct EmojiCard: View {
    let stats: WrappedStats
    let palette: Palette
    @Environment(\.staticRender) private var staticRender
    @State private var bounce = false

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Top emoji") {
            if let top = stats.topEmojis.first {
                Text(top.label)
                    .font(.system(size: 130))
                    .scaleEffect(bounce || staticRender ? 1 : 0.3)
                    .rotationEffect(.degrees(bounce || staticRender ? 0 : -25))
                    .frame(maxWidth: .infinity)
                Text("used \(top.count.formatted()) times").font(.display(32)).frame(maxWidth: .infinity).reveal(0.5)
                HStack(spacing: 10) {
                    ForEach(Array(stats.topEmojis.dropFirst().enumerated()), id: \.element.id) { i, e in
                        VStack(spacing: 4) {
                            Text(e.label).font(.system(size: 44))
                            Text(e.count.formatted()).font(.label(14, .bold)).opacity(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .reveal(0.8 + Double(i) * 0.1)
                    }
                }
            }
        }
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.45).delay(0.15)) { bounce = true } }
    }
}

private struct ReactionsCard: View {
    let stats: WrappedStats
    let palette: Palette

    /// Who laughs the most; a tie names everyone tied.
    private var laughLine: String {
        let people = stats.people ?? [
            PersonStats(id: "", name: "You", isMe: true, laughs: stats.me.laughs),
            PersonStats(id: "them", name: stats.otherName, isMe: false, laughs: stats.them.laughs),
        ]
        guard let best = people.map(\.laughs).max(), best > 0 else { return "" }
        let leaders = people.filter { $0.laughs == best }.sorted { $0.isMe != $1.isMe ? $0.isMe : $0.messages != $1.messages ? $0.messages > $1.messages : $0.name < $1.name }
        let names = WrappedStats.names(leaders.map(\.name))
        return leaders.count == 1 && !leaders[0].isMe ? "\(names) laughs the most." : "\(names) laugh the most."
    }

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Laughs & reactions") {
            let laughs = stats.me.laughs + stats.them.laughs
            if laughs > 0 {
                CountUp(value: laughs).font(.display(90)).reveal(0.1)
                Text("hahas, lols, and 😂s").font(.label(22, .bold)).reveal(0.3)
                Text(laughLine)
                    .font(.label(19, .semibold)).opacity(0.85).reveal(0.6)
            }
            let reactions = Reaction.allCases.filter { (stats.me.reactions[$0] ?? 0) + (stats.them.reactions[$0] ?? 0) > 0 }.prefix(4)
            if !reactions.isEmpty {
                VStack(spacing: 10) {
                    HStack {
                        Text("Tapbacks").font(.label(14, .heavy)).opacity(0.7)
                        Spacer()
                        Text("You").frame(width: 70, alignment: .trailing)
                        Text(stats.isGroup ? "Others" : stats.otherName).minimumScaleFactor(0.6).multilineTextAlignment(.trailing).frame(width: 80, alignment: .trailing)
                    }
                    .font(.label(14, .heavy))
                    ForEach(Array(reactions), id: \.self) { r in
                        HStack {
                            Text(r.symbol).font(.system(size: 28))
                            Spacer()
                            Text((stats.me.reactions[r] ?? 0).formatted()).frame(width: 70, alignment: .trailing)
                            Text((stats.them.reactions[r] ?? 0).formatted()).frame(width: 80, alignment: .trailing)
                        }
                        .font(.label(20, .heavy)).monospacedDigit()
                    }
                }
                .padding(18)
                .eraPanel()
                .reveal(0.9)
            }
        }
    }
}

private struct LoveCard: View {
    let stats: WrappedStats
    let palette: Palette
    @State private var beat = false

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Said it") {
            Image(systemName: "heart.fill")
                .font(.system(size: 80))
                .scaleEffect(beat ? 1.08 : 0.94)
                .animation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true), value: beat)
                .reveal(0.05)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                CountUp(value: stats.me.loveYous + stats.them.loveYous, delay: 0.3).font(.display(96))
            }
            .reveal(0.2)
            Text("“love you”s").font(.display(34)).reveal(0.4)
            Text(stats.isGroup
                 ? "You said it \(stats.me.loveYous.formatted()) times."
                 : "You: \(stats.me.loveYous.formatted()). \(stats.otherName): \(stats.them.loveYous.formatted()).")
                .font(.label(20, .semibold)).opacity(0.85).reveal(0.9)
            if let first = stats.firstLoveYou {
                Text("\(first.sender == "You" ? "You" : first.sender) said it first, on \(Format.longDate(first.message.date)).")
                    .font(.label(17, .bold)).opacity(0.75).reveal(1.2)
            }
        }
        .onAppear { beat = true }
    }
}

private struct SummaryCard: View {
    let stats: WrappedStats
    let palette: Palette
    @Environment(\.staticRender) private var staticRender
    @State private var poster: PlatformImage?
    @State private var allCards: [PlatformImage] = []

    var body: some View {
        ZStack {
            GradientBackground(palette: palette)
            StoryScroll {
            VStack(spacing: 24) {
                Spacer(minLength: 70)
                SummaryPoster(stats: stats, palette: palette, animatedBackground: false)
                    .clipShape(.rect(cornerRadius: 28))
                    .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
                    .padding(.horizontal, 36)
                    .reveal(0.1)
                if let poster, !staticRender {
                    VStack(spacing: 10) {
                        PhotoShareButton(images: [poster]) {
                            Label("Share recap", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(filled: true))
                        if allCards.isEmpty {
                            ProgressView().tint(.white).frame(height: 54)
                        } else {
                            PhotoShareButton(images: allCards) {
                                Label("Share all \(allCards.count) cards", systemImage: "square.stack.fill").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PillButtonStyle(filled: false))
                        }
                    }
                    .padding(.horizontal, 36)
                    .reveal(0.4)
                }
                Spacer(minLength: 30)
            }
            }
        }
        .onAppear { if !staticRender { render() } }
        .task {
            guard !staticRender else { return }
            try? await Task.sleep(for: .milliseconds(600))
            allCards = await StoryRenderer.allImages(stats: stats)
        }
    }

    @MainActor private func render() {
        let renderer = ImageRenderer(content: SummaryPoster(stats: stats, palette: palette, animatedBackground: false).frame(width: 360).fixedSize(horizontal: false, vertical: true))
        renderer.scale = 3
        #if os(iOS)
        poster = renderer.uiImage
        #else
        poster = renderer.nsImage
        #endif
    }
}

/// The shareable recap. Also rendered to an image.
struct SummaryPoster: View {
    let stats: WrappedStats
    let palette: Palette
    var animatedBackground = true

    var body: some View {
        ZStack(alignment: .top) {
            // At least 9:16, taller if the text needs it: never squeeze or cut the text.
            Color.clear.aspectRatio(9 / 16, contentMode: .fit)
            VStack(alignment: .leading, spacing: 18) {
                Text("TEXT WRAPPED").font(.label(13, .heavy)).tracking(2.5).opacity(0.8)
                Text(stats.isGroup ? stats.title : "You & \(stats.otherName)")
                    .font(.display(36)).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)], spacing: 18) {
                    Stat(label: "Messages", value: stats.total.formatted())
                    Stat(label: "Since", value: stats.firstMessage.map { $0.date.formatted(.dateTime.month(.abbreviated).year()) } ?? "—")
                    Stat(label: "Biggest day", value: stats.busiestDay.map { $0.count.formatted() } ?? "—")
                    Stat(label: "Longest streak", value: "\(stats.longestStreak?.days ?? 0) days")
                    Stat(label: "Top emoji", value: stats.topEmojis.first?.label ?? "—")
                    Stat(label: "Top word", value: stats.topWords.first?.label ?? "—")
                }
                Spacer(minLength: 0)
                if let loved = stats.mostLoved.max(by: { $0.score < $1.score }) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MOST LOVED TEXT").font(.label(11, .heavy)).tracking(1).opacity(0.7)
                        Text("“\(loved.message.text)”").font(.label(16, .bold)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                Text(splitLine).font(.label(15, .bold)).opacity(0.85)
            }
            .padding(26)
            .foregroundStyle(palette.ink)
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(LinearGradient(colors: palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private var splitLine: String {
        if stats.isGroup { return "\(stats.leaderboard.first?.label ?? "Someone") talks the most." }
        return "You \(Format.percent(stats.me.messages, of: stats.total))% · \(stats.otherName) \(Format.percent(stats.them.messages, of: stats.total))%"
    }
}

private struct Stat: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(.label(11, .heavy)).tracking(1).opacity(0.7)
            Text(value).font(.display(24)).lineLimit(1).minimumScaleFactor(0.1)
        }
    }
}
