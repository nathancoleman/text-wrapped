import Charts
import SwiftUI

enum YearPage: Hashable, CaseIterable {
    case intro, totals, people, numberOne, newPeople, firstText, busiestDay, months, clock, streak, words, loved, habits, summary

    var palette: Palette {
        switch self {
        case .intro: .electric
        case .totals: .sunset
        case .people: .ocean
        case .numberOne: .candy
        case .newPeople: .lime
        case .firstText: .mint
        case .busiestDay: .ember
        case .months: .midnight
        case .clock: .midnight
        case .streak: .sunset
        case .words: .mint
        case .loved: .candy
        case .habits: .ocean
        case .summary: .electric
        }
    }
}

extension YearInText {
    var pages: [YearPage] {
        YearPage.allCases.filter { page in
            switch page {
            case .people: top.count >= 2
            case .numberOne: !top.isEmpty
            case .newPeople: !newPeople.isEmpty || !reconnected.isEmpty
            case .firstText: firstText != nil
            case .streak: (longestStreak?.days ?? 0) >= 2
            case .words: topWords.count >= 3 || !topEmojis.isEmpty
            case .loved: !mostLoved.isEmpty
            default: true
            }
        }
    }
}

/// Your year across every thread, styled after that year's iOS.
struct YearStoryView: View {
    let year: YearInText
    var startIndex = 0
    var embedded = false

    var body: some View {
        let era = Era.of(year: year.year)
        StoryPlayer(
            pages: year.pages, startIndex: startIndex, embedded: embedded,
            era: { _ in era },
            label: { _ in "\(year.year) IN TEXT" },
            render: { StoryRenderer.image(YearInTextCard(page: $0, year: year).environment(\.era, era)) }
        ) { YearInTextCard(page: $0, year: year).environment(\.era, era) }
    }
}

struct YearInTextCard: View {
    @Environment(\.era) private var era
    let page: YearPage
    let year: YearInText

    var body: some View {
        let p = page.palette
        let you = Avatar(name: "You", isMe: true, imageData: year.myPhoto)
        switch page {
        case .intro:
            CardScaffold(palette: p, eyebrow: "Your year in text", barTitle: String(year.year)) {
                AvatarGroup(avatars: [you] + year.top.prefix(4).map { Avatar(name: $0.title, isMe: false, imageData: $0.avatars?.first) })
                    .reveal(0.05)
                Text(String(year.year)).font(era.display(96)).lineLimit(1).minimumScaleFactor(0.1).eraEmboss(era).reveal(0.15)
                Text("Every thread, one year. Let's look back.").font(era.text(22, bold: true)).fixedSize(horizontal: false, vertical: true)
                    .eraEmboss(era).reveal(0.45)
            }
        case .totals:
            CardScaffold(palette: p, eyebrow: "Texts this year") {
                CountUp(value: year.total).font(era.display(84)).lineLimit(1).minimumScaleFactor(0.1).reveal(0.1)
                Text("texts across \(year.threadCount.formatted()) threads").font(era.text(22, bold: true)).fixedSize(horizontal: false, vertical: true).reveal(0.3)
                HStack(spacing: 12) {
                    tile("You sent", year.sent.formatted())
                    tile("You got", year.received.formatted())
                }
                .reveal(0.8)
                Text("About \(Int((Double(year.total) / 365).rounded()).formatted()) a day.").font(era.text(18, bold: true)).opacity(0.85).reveal(1.1)
            }
        case .people:
            CardScaffold(palette: p, eyebrow: "Your people") {
                Text("Who you texted most.").font(era.display(38)).fixedSize(horizontal: false, vertical: true).reveal(0.1)
                VStack(spacing: 10) {
                    ForEach(Array(year.top.enumerated()), id: \.element.id) { i, t in
                        HStack(spacing: 12) {
                            Text("\(i + 1)").font(era.display(20)).frame(width: 24)
                            AvatarView(avatar: Avatar(name: t.title, isMe: false, imageData: t.avatars?.first), side: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.title).font(era.text(17, bold: true)).fixedSize(horizontal: false, vertical: true)
                                Text("\(t.messages.formatted()) texts").font(era.text(13)).opacity(0.75)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .eraPanel()
                        .reveal(0.3 + Double(i) * 0.12)
                    }
                }
            }
        case .numberOne:
            let t = year.top[0]
            CardScaffold(palette: p, eyebrow: "Your #1") {
                AvatarGroup(avatars: [you, Avatar(name: t.title, isMe: false, imageData: t.avatars?.first)]).reveal(0.05)
                Text(t.title).font(era.display(52)).fixedSize(horizontal: false, vertical: true).eraEmboss(era).reveal(0.2)
                Text("\(t.messages.formatted()) texts this year, \(Format.percent(t.messages, of: year.total))% of all of yours.")
                    .font(era.text(20, bold: true)).fixedSize(horizontal: false, vertical: true).reveal(0.5)
                Text(t.mine * 2 > t.messages ? "You sent more of them." : t.mine * 2 == t.messages ? "Perfectly even." : "\(t.title) sent more of them.")
                    .font(era.text(17)).opacity(0.85).reveal(0.8)
            }
        case .newPeople:
            CardScaffold(palette: p, eyebrow: year.newPeople.isEmpty ? "Back in touch" : "New this year") {
                Text(year.newPeople.isEmpty ? "Good to hear from you." : "New faces.").font(era.display(40)).reveal(0.1)
                VStack(spacing: 10) {
                    ForEach(Array((year.newPeople + year.reconnected).prefix(5).enumerated()), id: \.element.id) { i, t in
                        HStack(spacing: 12) {
                            AvatarView(avatar: Avatar(name: t.title, isMe: false, imageData: t.avatars?.first), side: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.title).font(era.text(17, bold: true)).fixedSize(horizontal: false, vertical: true)
                                Text([t.detail, "\(t.messages.formatted()) texts"].compactMap { $0 }.joined(separator: " · "))
                                    .font(era.text(13)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            if year.reconnected.contains(where: { $0.id == t.id }) {
                                Image(systemName: "arrow.uturn.left").font(.system(size: 14, weight: .bold)).opacity(0.7)
                            }
                        }
                        .padding(10)
                        .eraPanel()
                        .reveal(0.3 + Double(i) * 0.12)
                    }
                }
            }
        case .firstText:
            if let first = year.firstText {
                CardScaffold(palette: p, eyebrow: "Your first text of \(year.year)") {
                    Text(Format.longDate(first.message.date)).font(era.display(40)).fixedSize(horizontal: false, vertical: true).eraEmboss(era).reveal(0.1)
                    MessageBubble(message: first.message, caption: "To \(first.sender) · \(first.message.date.formatted(date: .omitted, time: .shortened))", size: 19)
                        .reveal(0.4)
                }
            }
        case .busiestDay:
            CardScaffold(palette: p, eyebrow: "Your biggest day") {
                if let day = year.busiestDay {
                    Text(Format.longDate(day.date)).font(era.display(42)).fixedSize(horizontal: false, vertical: true).reveal(0.1)
                    CountUp(value: day.count, delay: 0.4).font(era.display(90)).lineLimit(1).minimumScaleFactor(0.1).reveal(0.3)
                    Text("texts in one day\(year.busiestDayWith.map { ", mostly with \($0)" } ?? "").")
                        .font(era.text(20, bold: true)).fixedSize(horizontal: false, vertical: true).reveal(0.8)
                }
            }
        case .months:
            YearMonthsCard(year: year, palette: p)
        case .clock:
            CardScaffold(palette: p, eyebrow: "When you text") {
                Text("Peak hour: \(Format.hour(year.peakHour)).").font(era.display(44)).fixedSize(horizontal: false, vertical: true).reveal(0.1)
                Chart(Array(year.hours.enumerated()), id: \.offset) { item in
                    BarMark(x: .value("Hour", item.offset), y: .value("Texts", item.element))
                        .foregroundStyle(item.offset == year.peakHour ? palette(p).ink : palette(p).ink.opacity(0.4))
                        .cornerRadius(3)
                }
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: [0, 6, 12, 18, 23]) { v in
                        AxisValueLabel { if let h = v.as(Int.self) { Text(Format.shortHour(h)).font(.label(12, .bold)).foregroundStyle(palette(p).ink.opacity(0.8)) } }
                    }
                }
                .frame(height: 180)
                .reveal(0.3)
                if year.lateNight > 0 {
                    Text("You sent \(year.lateNight.formatted()) texts between midnight and 4 AM.").font(era.text(18, bold: true))
                        .fixedSize(horizontal: false, vertical: true).opacity(0.85).reveal(0.9)
                }
            }
        case .streak:
            CardScaffold(palette: p, eyebrow: "Longest streak") {
                if let s = year.longestStreak {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        CountUp(value: s.days, delay: 0.3).font(era.display(100))
                        Text("days").font(era.display(34))
                    }
                    .reveal(0.1)
                    Text("in a row texting \(year.streakWith ?? "the same person"), starting \(Format.shortDate(s.start)).")
                        .font(era.text(20, bold: true)).fixedSize(horizontal: false, vertical: true).reveal(0.6)
                }
            }
        case .words:
            CardScaffold(palette: p, eyebrow: "Your words") {
                if let emoji = year.topEmojis.first {
                    HStack(alignment: .center, spacing: 14) {
                        Text(emoji.label).font(.system(size: 80))
                        VStack(alignment: .leading) {
                            Text("Your emoji of the year").font(era.text(14, bold: true)).opacity(0.75)
                            Text("used \(emoji.count.formatted()) times").font(era.display(26)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .reveal(0.1)
                }
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(year.topWords.enumerated()), id: \.element.id) { i, w in
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(i + 1)").font(.label(16, .heavy)).opacity(0.5).frame(width: 24, alignment: .leading)
                            Text(w.label).font(era.display(i == 0 ? 44 : 30)).lineLimit(1).minimumScaleFactor(0.1)
                            Spacer()
                            Text(w.count.formatted()).font(.label(15, .bold)).opacity(0.7)
                        }
                        .reveal(0.3 + Double(i) * 0.1)
                    }
                }
            }
        case .loved:
            CardScaffold(palette: p, eyebrow: "Your texts that landed") {
                Text("What people loved.").font(era.display(38)).fixedSize(horizontal: false, vertical: true).reveal(0.1)
                VStack(spacing: 18) {
                    ForEach(Array(year.mostLoved.enumerated()), id: \.element.id) { i, m in
                        MessageBubble(message: m.message, caption: "To \(m.sender) · \(Format.shortDate(m.message.date))",
                                      reactions: m.reactionSymbols, size: 16)
                            .reveal(0.3 + Double(i) * 0.2)
                    }
                }
            }
        case .habits:
            CardScaffold(palette: p, eyebrow: "How you text") {
                Text("Your habits.").font(era.display(40)).reveal(0.1)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    tile("Reply speed", year.medianReply.map(Format.duration) ?? "—")
                    tile("Photos sent", year.photosSent.formatted())
                    tile("Tapbacks given", year.tapbacksGiven.formatted())
                    tile("Tapbacks got", year.tapbacksReceived.formatted())
                }
                .reveal(0.3)
            }
        case .summary:
            YearSummaryCard(year: year, palette: p)
        }
    }

    private func palette(_ p: Palette) -> Palette { p }

    private func tile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(era.display(28)).lineLimit(1).minimumScaleFactor(0.1)
            Text(label).font(era.text(13, bold: true)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .eraPanel()
    }
}

private struct YearMonthsCard: View {
    @Environment(\.era) private var era
    @Environment(\.staticRender) private var staticRender
    let year: YearInText
    let palette: Palette
    @State private var grown = false

    var body: some View {
        let names = Calendar.current.veryShortMonthSymbols
        CardScaffold(palette: palette, eyebrow: "Month by month") {
            Text("\(Calendar.current.monthSymbols[year.peakMonth]) was your month.").font(era.display(40))
                .fixedSize(horizontal: false, vertical: true).reveal(0.1)
            Chart(Array(year.months.enumerated()), id: \.offset) { item in
                BarMark(x: .value("Month", names[item.offset] + String(repeating: " ", count: item.offset)),
                        y: .value("Texts", grown || staticRender ? item.element : 0))
                    .foregroundStyle(item.offset == year.peakMonth ? palette.ink : palette.ink.opacity(0.4))
                    .cornerRadius(4)
            }
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { AxisValueLabel().font(.label(12, .bold)).foregroundStyle(palette.ink.opacity(0.8)) } }
            .frame(height: 220)
            .reveal(0.3)
        }
        .onAppear { withAnimation(.spring(response: 1.2, dampingFraction: 0.85).delay(0.5)) { grown = true } }
    }
}

private struct YearSummaryCard: View {
    @Environment(\.staticRender) private var staticRender
    let year: YearInText
    let palette: Palette
    @State private var poster: PlatformImage?
    @State private var allCards: [PlatformImage] = []

    var body: some View {
        ZStack {
            GradientBackground(palette: palette)
            StoryScroll {
                VStack(spacing: 22) {
                    Spacer(minLength: 70)
                    YearPoster(year: year, palette: palette).clipShape(.rect(cornerRadius: 28))
                        .shadow(color: .black.opacity(0.35), radius: 20, y: 10).padding(.horizontal, 36).reveal(0.1)
                    if let poster, !staticRender {
                        VStack(spacing: 10) {
                            ShareLink(item: Image(platformImage: poster), preview: SharePreview("\(year.year) in text", image: Image(platformImage: poster))) {
                                Label("Share my year", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PillButtonStyle(filled: true))
                            if !allCards.isEmpty {
                                ShareLink(items: allCards.map { Image(platformImage: $0) }, preview: { _ in SharePreview("\(year.year) in text") }) {
                                    Label("Share all \(allCards.count) cards", systemImage: "square.stack.fill").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(PillButtonStyle(filled: false))
                            }
                        }
                        .padding(.horizontal, 36)
                    }
                    Spacer(minLength: 30)
                }
            }
        }
        .task {
            guard !staticRender else { return }
            poster = StoryRenderer.image(YearPoster(year: year, palette: palette))
            try? await Task.sleep(for: .milliseconds(500))
            var images: [PlatformImage] = []
            let era = Era.of(year: year.year)
            for page in year.pages {
                if let image = StoryRenderer.image(YearInTextCard(page: page, year: year).environment(\.era, era)) { images.append(image) }
                await Task.yield()
            }
            allCards = images
        }
    }
}

struct YearPoster: View {
    let year: YearInText
    let palette: Palette

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.aspectRatio(9 / 16, contentMode: .fit)
            VStack(alignment: .leading, spacing: 16) {
                Text("MY YEAR IN TEXT").font(.label(13, .heavy)).tracking(2.5).opacity(0.8)
                Text(String(year.year)).font(.display(48))
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading), GridItem(.flexible(), alignment: .topLeading)], spacing: 16) {
                    stat("Texts", year.total.formatted())
                    stat("Threads", year.threadCount.formatted())
                    stat("#1", year.top.first?.title ?? "—")
                    stat("Biggest day", year.busiestDay.map { $0.count.formatted() } ?? "—")
                    stat("Top emoji", year.topEmojis.first?.label ?? "—")
                    stat("Longest streak", "\(year.longestStreak?.days ?? 0) days")
                }
                if !year.newPeople.isEmpty {
                    Text("New this year: \(WrappedStats.names(year.newPeople.prefix(3).map(\.title)))")
                        .font(.label(15, .bold)).fixedSize(horizontal: false, vertical: true).opacity(0.9)
                }
            }
            .padding(26)
            .foregroundStyle(palette.ink)
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(LinearGradient(colors: palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(.label(11, .heavy)).tracking(1).opacity(0.7)
            Text(value).font(.display(22)).fixedSize(horizontal: false, vertical: true).minimumScaleFactor(0.5)
        }
    }
}

/// "Your year in text" with a year menu; builds the year (on the Mac when paired) and plays it.
struct YearInTextButton: View {
    @Environment(AppModel.self) private var model
    let years: [Int]
    let build: (Int, @escaping (String) -> Void) async throws -> YearInText
    @State private var story: YearInText?
    @State private var working: String?
    @State private var error: String?

    var body: some View {
        Menu {
            ForEach(years, id: \.self) { y in Button(String(y)) { run(y) } }
        } label: {
            Label("Your year in text", systemImage: "calendar").frame(maxWidth: .infinity)
        } primaryAction: {
            if let y = years.first { run(y) }
        }
        .buttonStyle(PillButtonStyle(filled: false))
        .overlay { if let working { LoadingView(message: working).ignoresSafeArea() } }
        #if os(iOS)
        .fullScreenCover(item: $story) { YearStoryView(year: $0) }
        #else
        .sheet(item: $story) { YearStoryView(year: $0).frame(width: 420, height: 860) }
        #endif
        .alert("Couldn't build your year", isPresented: .constant(error != nil), presenting: error) { _ in
            Button("OK") { error = nil }
        } message: { Text($0) }
    }

    private func run(_ year: Int) {
        working = "Gathering \(year)…"
        Task {
            defer { working = nil }
            do { story = try await build(year) { working = $0 } } catch { self.error = error.localizedDescription }
        }
    }
}
