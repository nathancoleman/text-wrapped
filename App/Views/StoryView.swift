import SwiftUI

enum StoryPage: Hashable, CaseIterable {
    case intro, firstMessage, milestones, total, split, starter, reply, lovedMessages, biggestDay, topPhoto, clock, streak, funniest, words, signature, photos, emoji, reactions, love, years, summary

    var palette: Palette {
        switch self {
        case .intro: .electric
        case .firstMessage: .candy
        case .milestones: .midnight
        case .lovedMessages: .candy
        case .topPhoto: .midnight
        case .funniest: .sunset
        case .photos: .ocean
        case .total: .sunset
        case .split: .ocean
        case .starter: .lime
        case .reply: .ember
        case .biggestDay: .electric
        case .clock: .midnight
        case .streak: .sunset
        case .words: .mint
        case .signature: .candy
        case .emoji: .lime
        case .reactions: .ocean
        case .love: .sunset
        case .years: .ember
        case .summary: .midnight
        }
    }
}

extension WrappedStats {
    var pages: [StoryPage] {
        StoryPage.allCases.filter { page in
            switch page {
            case .firstMessage: firstMessage.map { !$0.text.isEmpty } ?? false
            case .milestones: milestones.count >= 3
            case .lovedMessages: !mostLoved.isEmpty
            case .funniest: !funniest.isEmpty
            case .topPhoto: !photos.isEmpty
            case .photos: photos.count >= 3
            case .starter, .reply: !isGroup && me.messages > 0 && them.messages > 0
            case .signature: !isGroup && (!me.signatureWords.isEmpty || !them.signatureWords.isEmpty)
            case .words: topWords.count >= 3
            case .emoji: !topEmojis.isEmpty
            case .reactions: me.reactionTotal + them.reactionTotal + me.laughs + them.laughs > 0
            case .love: me.loveYous + them.loveYous > 0
            case .years: perYear.count >= 2
            case .streak: (longestStreak?.days ?? 0) >= 2
            default: true
            }
        }
    }
}

struct StoryView: View {
    let stats: WrappedStats
    @Environment(\.dismiss) private var dismiss
    @State private var index: Int

    /// Embedded stories (the Mac detail pane) have no close button and loop back to the start.
    let embedded: Bool

    init(stats: WrappedStats, startIndex: Int = 0, embedded: Bool = false) {
        self.stats = stats
        self.embedded = embedded
        _index = State(initialValue: min(max(startIndex, 0), stats.pages.count - 1))
    }

    var body: some View {
        let pages = stats.pages
        GeometryReader { geo in
            ZStack(alignment: .top) {
                StoryCard(page: pages[index], stats: stats)
                    .id(pages[index])
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.04)), removal: .opacity))
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        if location.x < geo.size.width * 0.3 { step(-1, count: pages.count) } else { step(1, count: pages.count) }
                    }
                    .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                        if value.translation.height > 120, !embedded { dismiss() }
                    })

                VStack(spacing: 14) {
                    HStack(spacing: 4) {
                        ForEach(pages.indices, id: \.self) { i in
                            Capsule()
                                .fill(.white.opacity(i <= index ? 0.95 : 0.3))
                                .frame(height: 3)
                        }
                    }
                    HStack {
                        Text("TEXT WRAPPED").font(.label(12, .heavy)).tracking(2)
                        Spacer()
                        if !embedded {
                            Button { dismiss() } label: {
                                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).padding(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 6)
                .padding(.horizontal, 14)
                .padding(.top, 6)
            }
        }
        #if os(macOS)
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.rightArrow) { step(1, count: pages.count); return .handled }
        .onKeyPress(.space) { step(1, count: pages.count); return .handled }
        .onKeyPress(.leftArrow) { step(-1, count: pages.count); return .handled }
        #else
        .statusBarHidden()
        #endif
        .sensoryFeedback(.selection, trigger: index)
    }

    private func step(_ delta: Int, count: Int) {
        let next = index + delta
        guard next >= 0 else { return }
        guard next < count else {
            if embedded { withAnimation(.easeInOut(duration: 0.35)) { index = 0 } } else { dismiss() }
            return
        }
        withAnimation(.easeInOut(duration: 0.35)) { index = next }
    }
}

/// Layout shared by every page: background, eyebrow, content centered vertically.
struct CardScaffold<Content: View>: View {
    let palette: Palette
    let eyebrow: String
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            GradientBackground(palette: palette)
            VStack(alignment: .leading, spacing: 22) {
                Spacer(minLength: 90)
                Text(eyebrow.uppercased())
                    .font(.label(14, .heavy))
                    .tracking(2.5)
                    .opacity(0.75)
                    .reveal()
                content
                Spacer(minLength: 60)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(palette.ink)
        }
    }
}
