import SwiftUI

/// The story walks forward in time: where it started, one chapter per year (each styled after
/// that year's iOS), then the all-time recap in today's style.
enum StoryPage: Hashable {
    case intro, firstMessage, firstPhoto
    case year(Int)
    case milestones, total, split, starter, reply, leftOnRead, habits, awards, lovedMessages, clock, streak, funniest, words, signature, vocabulary, photos, emoji, reactions, love, summary

    static let recap: [StoryPage] = [
        .milestones, .total, .split, .starter, .reply, .leftOnRead, .habits, .awards, .lovedMessages, .clock, .streak,
        .funniest, .words, .signature, .vocabulary, .photos, .emoji, .reactions, .love, .summary,
    ]

    var palette: Palette {
        switch self {
        case .intro: .electric
        case .firstMessage: .candy
        case .firstPhoto: .ocean
        case .year(let y): [Palette.sunset, .ocean, .lime, .candy, .ember, .electric, .mint][abs(y) % 7]
        case .milestones: .midnight
        case .total: .sunset
        case .split: .ocean
        case .starter: .lime
        case .reply: .ember
        case .leftOnRead: .midnight
        case .habits: .ocean
        case .awards: .sunset
        case .lovedMessages: .candy
        case .clock: .midnight
        case .streak: .sunset
        case .funniest: .sunset
        case .words: .mint
        case .signature: .candy
        case .vocabulary: .mint
        case .photos: .ocean
        case .emoji: .lime
        case .reactions: .ocean
        case .love: .sunset
        case .summary: .midnight
        }
    }

    func era(in stats: WrappedStats) -> Era {
        switch self {
        case .intro, .firstMessage: Era.of(year: stats.firstYear)
        case .firstPhoto: Era.of(year: stats.firstPhoto.map { Calendar.current.component(.year, from: $0.date) } ?? stats.firstYear)
        case .year(let y): Era.of(year: y)
        default: .glass
        }
    }
}

extension WrappedStats {
    var firstYear: Int { firstMessage.map { Calendar.current.component(.year, from: $0.date) } ?? Calendar.current.component(.year, from: Date()) }

    var pages: [StoryPage] {
        var pages: [StoryPage] = [.intro]
        if firstMessage.map({ !$0.text.isEmpty }) ?? false { pages.append(.firstMessage) }
        if firstPhoto != nil { pages.append(.firstPhoto) }
        pages += chapters.filter { $0.messages >= 10 }.map { .year($0.year) }
        pages += StoryPage.recap.filter { page in
            switch page {
            case .milestones: milestones.count >= 3
            case .leftOnRead: !isGroup && hasReadData
            case .habits: me.habits != nil
            case .awards: awards.count >= 3
            case .lovedMessages: !mostLoved.isEmpty
            case .funniest: !funniest.isEmpty
            case .photos: photos.count >= 3
            case .starter, .reply: !isGroup && me.messages > 0 && them.messages > 0
            case .signature: !isGroup && (!me.signatureWords.isEmpty || !them.signatureWords.isEmpty)
            case .words: topWords.count >= 3
            case .vocabulary: (vocabulary?.count ?? 0) >= 1
            case .emoji: !topEmojis.isEmpty
            case .reactions: me.reactionTotal + them.reactionTotal + me.laughs + them.laughs > 0
            case .love: me.loveYous + them.loveYous > 0
            case .streak: (longestStreak?.days ?? 0) >= 2
            default: true
            }
        }
        return pages
    }
}

/// A thread's wrap.
struct StoryView: View {
    let stats: WrappedStats
    var startIndex = 0
    var embedded = false

    var body: some View {
        StoryPlayer(
            pages: stats.pages, startIndex: startIndex, embedded: embedded,
            era: { $0.era(in: stats) },
            label: { if case .year(let y) = $0 { String(y) } else { "TEXT WRAPPED" } },
            messagesLink: stats.addresses.flatMap(MessagesLink.url(for:)),
            render: { StoryRenderer.image(of: $0, stats: stats) }
        ) { StoryCard(page: $0, stats: stats) }
    }
}

/// Plays any story: tap to advance, progress bar, share and close buttons, keyboard on the Mac.
struct StoryPlayer<Page: Hashable, Card: View>: View {
    let pages: [Page]
    let embedded: Bool
    let era: (Page) -> Era
    let label: (Page) -> String
    let messagesLink: URL?
    let render: @MainActor (Page) -> PlatformImage?
    let card: (Page) -> Card

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var index: Int

    init(pages: [Page], startIndex: Int = 0, embedded: Bool = false, era: @escaping (Page) -> Era, label: @escaping (Page) -> String,
         messagesLink: URL? = nil, render: @escaping @MainActor (Page) -> PlatformImage?, @ViewBuilder card: @escaping (Page) -> Card) {
        self.pages = pages
        self.embedded = embedded
        self.era = era
        self.label = label
        self.messagesLink = messagesLink
        self.render = render
        self.card = card
        _index = State(initialValue: min(max(startIndex, 0), max(pages.count - 1, 0)))
    }

    var body: some View {
        let page = pages[index]
        let chromeInk: Color = era(page).isLight ? Color(hex: 0x1C1C1E) : .white
        GeometryReader { geo in
            ZStack(alignment: .top) {
                card(page)
                    .id(page)
                    .zIndex(0)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.04)), removal: .opacity))
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        if location.x < geo.size.width * 0.3 { step(-1) } else { step(1) }
                    }
                    .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                        if value.translation.height > 120, !embedded { dismiss() }
                    })

                VStack(spacing: 14) {
                    HStack(spacing: 4) {
                        ForEach(pages.indices, id: \.self) { i in
                            Capsule()
                                .fill(chromeInk.opacity(i <= index ? 0.95 : 0.3))
                                .frame(height: 3)
                        }
                    }
                    HStack(spacing: 0) {
                        Text(label(page)).font(.label(12, .heavy)).tracking(2)
                        Spacer()
                        if let messagesLink {
                            Button { openURL(messagesLink) } label: {
                                Image(systemName: "message.fill").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Open this thread in Messages")
                            .accessibilityLabel("Open in Messages")
                        }
                        // Drawn only when tapped, so moving between cards never waits on rendering.
                        PhotoShareButton(render: { render(page).map { [$0] } ?? [] }) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Share this card")
                        if !embedded {
                            Button { dismiss() } label: {
                                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .foregroundStyle(chromeInk)
                .shadow(color: .black.opacity(chromeInk == .white ? 0.25 : 0), radius: 6)
                .padding(.leading, 14)
                .padding(.trailing, 4)
                .padding(.top, 6)
                .animation(.easeInOut, value: chromeInk == .white)
                // Always above the card, even while a new card transitions in.
                .zIndex(10)
            }
        }
        #if os(macOS)
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.rightArrow) { step(1); return .handled }
        .onKeyPress(.space) { step(1); return .handled }
        .onKeyPress(.leftArrow) { step(-1); return .handled }
        #else
        .statusBarHidden()
        #endif
        .sensoryFeedback(.selection, trigger: index)
    }

    private func step(_ delta: Int) {
        let next = index + delta
        guard next >= 0 else { return }
        guard next < pages.count else {
            if embedded { withAnimation(.easeInOut(duration: 0.35)) { index = 0 } } else { dismiss() }
            return
        }
        withAnimation(.easeInOut(duration: 0.35)) { index = next }
    }
}

/// Renders story cards to images for the share sheet.
@MainActor
enum StoryRenderer {
    static let size = CGSize(width: 360, height: 640)

    static func image(of page: StoryPage, stats: WrappedStats) -> PlatformImage? {
        image(StoryCard(page: page, stats: stats))
    }

    /// Renders any card. Width is fixed; height grows past 9:16 when a card has more to say, so no text is cut.
    static func image(_ card: some View) -> PlatformImage? {
        let content = card
            .environment(\.staticRender, true)
            .frame(width: size.width)
            .fixedSize(horizontal: false, vertical: true)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        #if os(iOS)
        return renderer.uiImage
        #else
        return renderer.nsImage
        #endif
    }

    /// The summary poster on its own, as shared from the last card.
    static func poster(stats: WrappedStats) -> PlatformImage? {
        let renderer = ImageRenderer(content: SummaryPoster(stats: stats, palette: StoryPage.summary.palette, animatedBackground: false)
            .frame(width: size.width).fixedSize(horizontal: false, vertical: true))
        renderer.scale = 3
        #if os(iOS)
        return renderer.uiImage
        #else
        return renderer.nsImage
        #endif
    }

    static func allImages(stats: WrappedStats) async -> [PlatformImage] {
        var images: [PlatformImage] = []
        for page in stats.pages {
            if let image = image(of: page, stats: stats) { images.append(image) }
            await Task.yield()
        }
        return images
    }
}

/// Layout shared by every page: era background, eyebrow, content centered vertically.
struct CardScaffold<Content: View>: View {
    @Environment(\.era) private var era
    @Environment(\.staticRender) private var staticRender
    let palette: Palette
    let eyebrow: String
    var barTitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        let ink = (era == .widget || era == .glass) ? palette.ink : era.ink
        ZStack {
            EraBackground(era: era, palette: palette, title: barTitle)
            StoryScroll { column(ink: ink) }
        }
    }

    private func column(ink: Color) -> some View {
            VStack(alignment: .leading, spacing: 22) {
                Spacer(minLength: era == .classic && barTitle != nil ? 140 : 90)
                Text(era == .classic ? eyebrow : eyebrow.uppercased())
                    .font(era == .classic ? era.text(15, bold: true) : .label(14, .heavy))
                    .tracking(era == .classic ? 0 : 2.5)
                    .opacity(0.75)
                    .eraEmboss(era)
                    .reveal()
                content
                Spacer(minLength: 60)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(ink)
    }
}

/// Fills the card and centers short content; scrolls when content is taller than the screen,
/// so nothing is ever cut off. When rendering a share image, the card grows to fit instead.
struct StoryScroll<Content: View>: View {
    @Environment(\.staticRender) private var staticRender
    @ViewBuilder var content: Content

    var body: some View {
        if staticRender {
            content.frame(minHeight: StoryRenderer.size.height)
        } else {
            GeometryReader { geo in
                ScrollView(.vertical) {
                    content.frame(minHeight: geo.size.height)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                // Text scrolling up fades out before it reaches the progress bar and header.
                .mask {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 66)
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 40)
                        Color.black
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
            }
        }
    }
}
