import SwiftUI

/// A message drawn the way Messages drew it in the current era: glossy in iPhone OS, flat in iOS 7,
/// and today's bubbles after that. Blue on the right for you, gray on the left for them.
struct MessageBubble: View {
    @Environment(\.era) private var era
    @Environment(\.senders) private var senders
    let message: ChatMessage
    var caption: String?
    var reactions: String = ""
    var size: CGFloat = 18

    private var avatarSide: CGFloat { max(26, size * 1.6) }

    var body: some View {
        VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 5) {
            HStack(alignment: .bottom, spacing: 7) {
                // Like a group chat: their photo sits beside their bubble.
                if !message.isFromMe {
                    SenderAvatar(name: senders.name(for: message), photo: senders.photo(for: message), side: avatarSide)
                }
                Text(message.text)
                    .font(font)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .foregroundStyle(textColor)
                    .shadow(color: era == .classic && message.isFromMe ? .black.opacity(0.35) : .clear, radius: 0, y: -1)
                    .background { bubble }
                    .overlay(alignment: message.isFromMe ? .topLeading : .topTrailing) {
                        if !reactions.isEmpty {
                            Text(reactions)
                                .font(.system(size: 14))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(era == .boldDark ? Color(hex: 0x3A3A3C) : .white, in: .capsule)
                                .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                                .offset(x: message.isFromMe ? -10 : 10, y: -14)
                        }
                    }
            }
            if let caption {
                Text(caption).font(era.text(12, bold: true)).foregroundStyle(era.secondaryInk).eraEmboss(era)
                    .padding(.leading, message.isFromMe ? 0 : avatarSide + 7)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isFromMe ? .trailing : .leading)
        .padding(message.isFromMe ? .leading : .trailing, 34)
    }

    private var font: Font {
        switch era {
        case .classic: .custom("HelveticaNeue", size: size - 1)
        case .flat: .custom("HelveticaNeue", size: size)
        default: .system(size: size)
        }
    }

    private var textColor: Color {
        if message.isFromMe { return .white }
        return era == .boldDark ? .white : .black
    }

    @ViewBuilder private var bubble: some View {
        let shape = RoundedRectangle(cornerRadius: era == .classic ? 16 : 19, style: .continuous)
        switch era {
        case .classic:
            let colors = message.isFromMe
                ? [Color(hex: 0x8CC4FF), Color(hex: 0x3D8FF0), Color(hex: 0x1F6FD8)]
                : [Color(hex: 0xF4F4F6), Color(hex: 0xDDDDE2), Color(hex: 0xCFCFD6)]
            shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                .overlay {
                    // The gloss: a bright band across the top half.
                    shape.fill(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.1)], startPoint: .top, endPoint: .center))
                        .padding(2)
                        .mask(VStack(spacing: 0) { Rectangle(); Color.clear })
                }
                .overlay(shape.stroke(message.isFromMe ? Color(hex: 0x1A5CB8) : Color(hex: 0xA9A9B0), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
        case .flat:
            shape.fill(message.isFromMe ? Color(hex: 0x1E8CF7) : Color(hex: 0xE5E5EA))
        case .boldDark:
            shape.fill(message.isFromMe ? Color(hex: 0x0A84FF) : Color(hex: 0x26252A))
        default:
            shape.fill(message.isFromMe ? Color(hex: 0x0A84FF) : Color(hex: 0xE9E9EB))
        }
    }
}

/// A nearby message shown faded so the highlighted one makes sense.
struct ContextBubble: View {
    @Environment(\.senders) private var senders
    let message: ChatMessage

    var body: some View {
        let shown = ChatMessage(guid: message.guid, date: message.date, isFromMe: message.isFromMe, sender: message.sender,
                                text: message.text.isEmpty ? "📷 Photo" : message.text, reaction: nil, hasAttachment: message.hasAttachment)
        MessageBubble(message: shown, caption: "\(senders.name(for: message)) · \(message.date.formatted(date: .omitted, time: .shortened))", size: 15)
            .opacity(0.42)
            .scaleEffect(0.96, anchor: message.isFromMe ? .trailing : .leading)
    }
}

/// A highlighted message with a little of the conversation around it.
struct ConversationSnippet: View {
    let moment: Moment
    var caption: String?
    var contextCount = 2
    var beforeCount: Int?
    var size: CGFloat = 18

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array((moment.before ?? []).suffix(beforeCount ?? contextCount).enumerated()), id: \.offset) { _, m in ContextBubble(message: m) }
            MessageBubble(message: moment.message, caption: caption, reactions: moment.reactionSymbols, size: size)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .padding(.top, moment.reactionSymbols.isEmpty ? 0 : 8)
            ForEach(Array((moment.after ?? moment.replies).prefix(contextCount).enumerated()), id: \.offset) { _, m in ContextBubble(message: m) }
        }
    }
}

/// Loads a photo moment off the main thread, from embedded data or a local file.
/// When rendering a card to an image it loads synchronously so the photo is in the picture.
struct PhotoView: View {
    @Environment(\.staticRender) private var staticRender
    let photo: PhotoMoment
    var maxPixel = 1400
    @State private var image: CGImage?

    var body: some View {
        let shown = image ?? (staticRender ? PhotoLoader.thumbnail(photo, maxPixel: maxPixel) : nil)
        Rectangle()
            .fill(.white.opacity(0.12))
            .overlay {
                if let shown {
                    Image(decorative: shown, scale: 1).resizable().scaledToFill().transition(.opacity)
                }
            }
            .clipped()
            .task(id: photo.id) {
                guard !staticRender else { return }
                let photo = photo, maxPixel = maxPixel
                let loaded = await Task.detached(priority: .userInitiated) { PhotoLoader.thumbnail(photo, maxPixel: maxPixel) }.value
                withAnimation(.easeOut(duration: 0.4)) { image = loaded }
            }
    }
}

struct MilestonesCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "The big dates") {
            Text("Your story so far.").font(.display(40)).minimumScaleFactor(0.6).reveal(0.1)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(stats.milestones.prefix(7).enumerated()), id: \.element.id) { i, mark in
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 0) {
                            Image(systemName: mark.symbol)
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 34, height: 34)
                                .eraPanel(radius: 17)
                            if i < min(stats.milestones.count, 7) - 1 {
                                Rectangle().fill(palette.ink.opacity(0.25)).frame(width: 2).frame(maxHeight: .infinity)
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mark.title).font(.label(18, .heavy))
                            Text("\(Format.shortDate(mark.date)) · \(mark.detail)").font(.label(14, .semibold)).opacity(0.75)
                        }
                        .padding(.bottom, 16)
                        .padding(.top, 5)
                        if mark.symbol == "photo.fill", stats.firstPhotoIsEarliestSaved != true, let photo = stats.firstPhoto {
                            Spacer()
                            PhotoView(photo: photo, maxPixel: 300)
                                .frame(width: 46, height: 46)
                                .clipShape(.rect(cornerRadius: 10))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .reveal(0.3 + Double(i) * 0.12)
                }
            }
        }
    }
}

struct LovedMessagesCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Messages that landed") {
            Text(stats.mostLoved.count == 1 ? "The text that landed." : "The texts that landed.")
                .font(.display(38)).minimumScaleFactor(0.6).reveal(0.1)
            VStack(spacing: 18) {
                ForEach(Array(stats.mostLoved.enumerated()), id: \.element.id) { i, moment in
                    ConversationSnippet(moment: moment, caption: "\(moment.sender) · \(Format.shortDate(moment.message.date))",
                                 contextCount: stats.mostLoved.count > 2 ? 1 : 2, beforeCount: stats.mostLoved.count > 2 ? 0 : 1, size: 16)
                    .reveal(0.35 + Double(i) * 0.25)
                }
            }
            .padding(.top, 6)
        }
    }
}

struct FunniestCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "Funniest moment") {
            if let top = stats.funniest.max(by: { $0.score < $1.score }) {
                Text(top.message.isFromMe ? "You had them crying." : "\(top.sender) had you crying.")
                    .font(.display(38)).minimumScaleFactor(0.6).reveal(0.1)
                ConversationSnippet(moment: top, caption: Format.longDate(top.message.date), contextCount: 2, size: 19)
                    .reveal(0.4)
                .padding(.top, 8)
                if let runnerUp = stats.funniest.filter({ $0.id != top.id }).max(by: { $0.score < $1.score }) {
                    Text("Runner-up: “\(runnerUp.message.text)”")
                        .font(.label(15, .semibold)).fixedSize(horizontal: false, vertical: true).opacity(0.75).reveal(1.4)
                }
            }
        }
    }
}

struct PhotosCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        let photos = Array(stats.photos.prefix(6))
        CardScaffold(palette: palette, eyebrow: "In pictures") {
            Text("Moments worth keeping.").font(.display(36)).minimumScaleFactor(0.6).reveal(0.1)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { i, photo in
                    PhotoView(photo: photo, maxPixel: 700)
                        .aspectRatio(1, contentMode: .fill)
                        .overlay(alignment: .bottomLeading) {
                            HStack(spacing: 6) {
                                Text(photo.date.formatted(.dateTime.month(.abbreviated).year()))
                                if !photo.reactionSymbols.isEmpty { Text(photo.reactionSymbols) }
                            }
                            .font(.label(12, .heavy))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.black.opacity(0.45), in: .capsule)
                            .foregroundStyle(.white)
                            .padding(8)
                        }
                        .clipShape(.rect(cornerRadius: 18))
                        .reveal(0.3 + Double(i) * 0.1)
                }
            }
        }
    }
}

/// You and your friend (or up to five faces in a group), overlapping, framed the way that era framed people.
struct AvatarGroup: View {
    @Environment(\.era) private var era
    let avatars: [Avatar]
    var size: CGFloat = 112

    var body: some View {
        let shown = Array(avatars.prefix(5))
        let side = shown.count > 2 ? size * 0.78 : size
        HStack(spacing: -side * 0.22) {
            ForEach(Array(shown.enumerated()), id: \.offset) { i, avatar in
                AvatarView(avatar: avatar, side: side)
                    .zIndex(Double(shown.count - i))
                    .rotationEffect(.degrees(era == .classic ? (i.isMultiple(of: 2) ? -4 : 4) : 0))
            }
        }
    }
}

struct AvatarView: View {
    @Environment(\.era) private var era
    let avatar: Avatar
    let side: CGFloat

    var body: some View {
        let image = avatar.imageData.flatMap { data -> CGImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return PhotoLoader.thumbnail(source: source, maxPixel: 480)
        }
        let face = ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                LinearGradient(colors: avatar.isMe ? [Color(hex: 0x5AC8FA), Color(hex: 0x007AFF)] : [Color(hex: 0xFF9F0A), Color(hex: 0xFF2D55)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(avatar.isMe ? "You" : avatar.initials)
                    .font(.system(size: side * (avatar.isMe ? 0.26 : 0.36), weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: side, height: side)

        switch era {
        case .classic:
            // A contact photo of the time: rounded square, white border, soft drop shadow.
            face.clipShape(.rect(cornerRadius: side * 0.1))
                .padding(side * 0.04)
                .background(.white, in: .rect(cornerRadius: side * 0.13))
                .overlay(RoundedRectangle(cornerRadius: side * 0.13).stroke(Color(hex: 0x9AA3AE), lineWidth: 1))
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
        case .flat:
            face.clipShape(.circle)
                .overlay(Circle().stroke(.white, lineWidth: side * 0.035))
        case .glass:
            face.clipShape(.circle)
                .overlay(Circle().stroke(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.25)], startPoint: .top, endPoint: .bottom),
                                         lineWidth: side * 0.045))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        default:
            face.clipShape(.circle)
                .overlay(Circle().stroke(era == .boldDark ? Color.black : .white, lineWidth: side * 0.05))
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
    }
}

struct LeftOnReadCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        let a = stats.me.habits ?? Habits(), b = stats.them.habits ?? Habits()
        CardScaffold(palette: palette, eyebrow: "Left on read") {
            Text(a.leftOnRead == b.leftOnRead ? "You both do it." : a.leftOnRead > b.leftOnRead ? "You leave \(stats.otherName) on read." : "\(stats.otherName) leaves you on read.")
                .font(.display(38)).fixedSize(horizontal: false, vertical: true).reveal(0.1)
            HStack(spacing: 12) {
                ReadTile(label: "You", count: a.leftOnRead, median: a.medianReadToReply).reveal(0.35)
                ReadTile(label: stats.otherName, count: b.leftOnRead, median: b.medianReadToReply).reveal(0.5)
            }
            if let longest = [a.longestOnRead, b.longestOnRead].compactMap({ $0 }).max() {
                let who = (a.longestOnRead ?? 0) >= (b.longestOnRead ?? 0) ? "You" : stats.otherName
                Text("Longest time on read: \(Format.duration(longest)), by \(who).")
                    .font(.label(17, .bold)).fixedSize(horizontal: false, vertical: true).opacity(0.85).reveal(0.9)
            }
            Text("Read, then no reply for 6+ hours. Only counts messages with read receipts on.")
                .font(.label(14, .medium)).fixedSize(horizontal: false, vertical: true).opacity(0.65).reveal(1.1)
        }
    }
}

private struct ReadTile: View {
    let label: String
    let count: Int
    let median: TimeInterval?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.label(15, .heavy)).fixedSize(horizontal: false, vertical: true).opacity(0.8)
            CountUp(value: count, delay: 0.4).font(.display(44)).lineLimit(1).minimumScaleFactor(0.1)
            Text("times").font(.label(13, .bold)).opacity(0.7)
            if let median {
                Text("Usually replies \(Format.duration(median)) after reading").font(.label(13, .semibold))
                    .fixedSize(horizontal: false, vertical: true).opacity(0.8)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .eraPanel()
    }
}

struct HabitsCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        let a = stats.me.habits ?? Habits(), b = stats.them.habits ?? Habits()
        let rows: [(String, String, Int, Int)] = [
            ("text.bubble.fill", "Double texts", a.doubleTexts, b.doubleTexts),
            ("flag.checkered", "Gets the last word", a.lastWords, b.lastWords),
            ("sunrise.fill", "Starts the day", a.dayStarts, b.dayStarts),
            ("moon.fill", "Ends the day", a.dayEnds, b.dayEnds),
            ("hands.sparkles.fill", "Says sorry", a.apologies, b.apologies),
            ("questionmark.bubble.fill", "Asks questions", stats.me.questions, stats.them.questions),
            ("megaphone.fill", "ALL CAPS", a.allCaps, b.allCaps),
            ("link", "Links sent", a.links, b.links),
            ("pencil", "Edited a text", a.edited, b.edited),
            ("arrow.uturn.backward", "Unsent a text", a.unsent, b.unsent),
        ].filter { $0.2 + $0.3 > 0 }
        CardScaffold(palette: palette, eyebrow: "Habits") {
            Text("Who does what.").font(.display(38)).reveal(0.1)
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Text("You").frame(width: 64, alignment: .trailing)
                    Text(stats.isGroup ? "Others" : stats.otherName).minimumScaleFactor(0.6).multilineTextAlignment(.trailing).frame(width: 84, alignment: .trailing)
                }
                .font(.label(13, .heavy)).opacity(0.75).padding(.bottom, 8)
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 10) {
                        Image(systemName: row.0).font(.system(size: 14, weight: .bold)).frame(width: 22)
                        Text(row.1).font(.label(16, .bold)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 6)
                        Text(row.2.formatted()).font(.label(17, row.2 > row.3 ? .black : .medium)).monospacedDigit()
                            .opacity(row.2 >= row.3 ? 1 : 0.6).frame(width: 64, alignment: .trailing)
                        Text(row.3.formatted()).font(.label(17, row.3 > row.2 ? .black : .medium)).monospacedDigit()
                            .opacity(row.3 >= row.2 ? 1 : 0.6).frame(width: 84, alignment: .trailing)
                    }
                    .padding(.vertical, 9)
                    .reveal(0.25 + Double(i) * 0.06)
                    if i < rows.count - 1 { Divider().overlay(.white.opacity(0.25)) }
                }
            }
            .padding(18)
            .eraPanel()
        }
    }
}

struct AwardsCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        CardScaffold(palette: palette, eyebrow: "The awards") {
            Text("And the award goes to…").font(.display(36)).fixedSize(horizontal: false, vertical: true).reveal(0.1)
            VStack(spacing: 10) {
                ForEach(Array(stats.awards.enumerated()), id: \.element.id) { i, award in
                    HStack(spacing: 14) {
                        AwardWinners(stats: stats, award: award)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(award.title).font(.label(13, .heavy)).textCase(.uppercase).tracking(0.8).opacity(0.75)
                            Text(award.winner).font(.label(20, .black)).fixedSize(horizontal: false, vertical: true)
                            Text(award.detail).font(.label(14, .semibold)).fixedSize(horizontal: false, vertical: true).opacity(0.8)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .eraPanel()
                    .reveal(0.3 + Double(i) * 0.1)
                }
            }
        }
    }
}

/// The small round photo beside someone's messages, or their initials on gray, as in Messages.
struct SenderAvatar: View {
    @Environment(\.era) private var era
    let name: String
    let photo: Data?
    let side: CGFloat

    var body: some View {
        let image = photo.flatMap { data -> CGImage? in
            CGImageSourceCreateWithData(data as CFData, nil).flatMap { PhotoLoader.thumbnail(source: $0, maxPixel: 160) }
        }
        let initials = String(name.split(separator: " ").prefix(2).compactMap { $0.first(where: \.isLetter) }).uppercased()
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [Color(hex: 0xA5ABB8), Color(hex: 0x858B98)], startPoint: .top, endPoint: .bottom)
                Text(initials.isEmpty ? "?" : initials)
                    .font(.system(size: side * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: side, height: side)
        .clipShape(era == .classic ? AnyShape(.rect(cornerRadius: side * 0.18)) : AnyShape(.circle))
        .accessibilityLabel(name)
    }
}

/// The winner's photo (overlapping photos for a tie) with the award's icon as a badge.
struct AwardWinners: View {
    let stats: WrappedStats
    let award: Award

    var body: some View {
        let ids = award.winnerIDs.isEmpty ? [] : Array(award.winnerIDs.prefix(3))
        ZStack(alignment: .bottomTrailing) {
            if ids.isEmpty {
                Image(systemName: award.symbol).font(.system(size: 20, weight: .bold)).frame(width: 52, height: 52).eraPanel(radius: 26)
            } else {
                HStack(spacing: -18) {
                    ForEach(Array(ids.enumerated()), id: \.offset) { i, id in
                        SenderAvatar(name: stats.name(forPerson: id), photo: stats.photo(forPerson: id), side: ids.count > 1 ? 40 : 52)
                            .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 2))
                            .zIndex(Double(ids.count - i))
                    }
                }
                Image(systemName: award.symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(.black.opacity(0.55)))
                    .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 1.5))
                    .offset(x: 4, y: 4)
            }
        }
        .frame(minWidth: 52, minHeight: 52)
    }
}

/// The thread's own dictionary: made-up words and running phrases, written up like entries.
struct VocabularyCard: View {
    @Environment(\.era) private var era
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        let entries = stats.vocabulary ?? []
        CardScaffold(palette: palette, eyebrow: stats.isGroup ? "The group dictionary" : "Your dictionary") {
            Text(stats.isGroup ? "Words only this chat speaks." : "Words only you two use.")
                .font(.display(36)).fixedSize(horizontal: false, vertical: true).reveal(0.1)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(entries.enumerated()), id: \.offset) { i, e in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(e.term).font(.system(size: 26, weight: .bold, design: .serif)).fixedSize(horizontal: false, vertical: true)
                            Text(e.isPhrase ? "phrase" : "word").font(.system(size: 14, weight: .regular, design: .serif)).italic().opacity(0.7)
                        }
                        Text("Coined by \(e.coinedBy), \(e.firstDate.formatted(.dateTime.month(.abbreviated).year())) · used \(e.count.formatted()) times on \(e.days.formatted()) days")
                            .font(.label(13, .semibold)).opacity(0.8).fixedSize(horizontal: false, vertical: true)
                        if e.users.count > 1 {
                            Text(e.users.prefix(4).map { "\($0.label) \($0.count.formatted())" }.joined(separator: " · "))
                                .font(.label(12, .bold)).opacity(0.65).fixedSize(horizontal: false, vertical: true)
                        }
                        ContextBubble(message: e.example)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .eraPanel()
                    .reveal(0.25 + Double(i) * 0.1)
                }
            }
        }
    }
}
