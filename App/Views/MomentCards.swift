import SwiftUI

/// A message drawn the way Messages drew it in the current era: glossy in iPhone OS, flat in iOS 7,
/// and today's bubbles after that. Blue on the right for you, gray on the left for them.
struct MessageBubble: View {
    @Environment(\.era) private var era
    let message: ChatMessage
    var caption: String?
    var reactions: String = ""
    var lineLimit = 6
    var size: CGFloat = 18

    var body: some View {
        VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 5) {
            Text(message.text)
                .font(font)
                .lineLimit(lineLimit)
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
            if let caption {
                Text(caption).font(era.text(12, bold: true)).foregroundStyle(era.secondaryInk).eraEmboss(era)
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
    let message: ChatMessage

    var body: some View {
        let shown = ChatMessage(guid: message.guid, date: message.date, isFromMe: message.isFromMe, sender: message.sender,
                                text: message.text.isEmpty ? "📷 Photo" : message.text, reaction: nil, hasAttachment: message.hasAttachment)
        MessageBubble(message: shown, lineLimit: 2, size: 15)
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
    var lineLimit = 6
    var size: CGFloat = 18

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array((moment.before ?? []).suffix(beforeCount ?? contextCount).enumerated()), id: \.offset) { _, m in ContextBubble(message: m) }
            MessageBubble(message: moment.message, caption: caption, reactions: moment.reactionSymbols, lineLimit: lineLimit, size: size)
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
                        if mark.symbol == "photo.fill", let photo = stats.firstPhoto {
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
                                 contextCount: stats.mostLoved.count > 2 ? 1 : 2, beforeCount: stats.mostLoved.count > 2 ? 0 : 1,
                                 lineLimit: stats.mostLoved.count > 2 ? 3 : 5, size: 16)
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
                        .font(.label(15, .semibold)).lineLimit(2).opacity(0.75).reveal(1.4)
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
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, avatar in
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
