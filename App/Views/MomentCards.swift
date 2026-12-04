import SwiftUI

/// A message drawn the way Messages draws it: blue on the right for you, gray on the left for them.
struct MessageBubble: View {
    let message: ChatMessage
    var caption: String?
    var reactions: String = ""
    var lineLimit = 6
    var size: CGFloat = 18

    var body: some View {
        VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 5) {
            Text(message.text)
                .font(.system(size: size))
                .lineLimit(lineLimit)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .foregroundStyle(message.isFromMe ? .white : .black)
                .background(message.isFromMe ? Color(hex: 0x0A84FF) : Color(hex: 0xE9E9EB), in: .rect(cornerRadius: 19))
                .overlay(alignment: message.isFromMe ? .topLeading : .topTrailing) {
                    if !reactions.isEmpty {
                        Text(reactions)
                            .font(.system(size: 14))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(.white, in: .capsule)
                            .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                            .offset(x: message.isFromMe ? -10 : 10, y: -14)
                    }
                }
            if let caption {
                Text(caption).font(.label(12, .semibold)).opacity(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isFromMe ? .trailing : .leading)
        .padding(message.isFromMe ? .leading : .trailing, 34)
    }
}

/// Loads a photo moment off the main thread, from embedded data or a local file.
struct PhotoView: View {
    let photo: PhotoMoment
    var maxPixel = 1400
    @State private var image: CGImage?

    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.12))
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill().transition(.opacity)
                }
            }
            .clipped()
            .task(id: photo.id) {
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
                                .background(palette.ink.opacity(0.16), in: .circle)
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
            VStack(spacing: 22) {
                ForEach(Array(stats.mostLoved.enumerated()), id: \.element.id) { i, moment in
                    MessageBubble(
                        message: moment.message,
                        caption: "\(moment.sender) · \(Format.shortDate(moment.message.date))",
                        reactions: moment.reactionSymbols,
                        lineLimit: stats.mostLoved.count > 2 ? 4 : 6,
                        size: 17)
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
                VStack(spacing: 12) {
                    MessageBubble(message: top.message, caption: Format.longDate(top.message.date), reactions: top.reactionSymbols, size: 19)
                        .reveal(0.4)
                    ForEach(Array(top.replies.enumerated()), id: \.offset) { i, reply in
                        MessageBubble(message: reply).reveal(0.9 + Double(i) * 0.3)
                    }
                }
                .padding(.top, 8)
                if let runnerUp = stats.funniest.filter({ $0.id != top.id }).max(by: { $0.score < $1.score }) {
                    Text("Runner-up: “\(runnerUp.message.text)”")
                        .font(.label(15, .semibold)).lineLimit(2).opacity(0.75).reveal(1.4)
                }
            }
        }
    }
}

struct TopPhotoCard: View {
    let stats: WrappedStats
    let palette: Palette
    @State private var drift = false

    var body: some View {
        if let photo = stats.photos.first {
            ZStack(alignment: .bottomLeading) {
                Color.black
                PhotoView(photo: photo, maxPixel: 2000)
                    .scaleEffect(drift ? 1.12 : 1.0)
                    .ignoresSafeArea()
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom).ignoresSafeArea()
                VStack(alignment: .leading, spacing: 10) {
                    Text(photo.score > 0 ? "MOST LOVED PHOTO" : "FIRST PHOTO").font(.label(14, .heavy)).tracking(2.5).opacity(0.8)
                    Text(Format.longDate(photo.date)).font(.display(40)).minimumScaleFactor(0.6)
                    HStack(spacing: 10) {
                        Text("from \(photo.sender)").font(.label(18, .bold))
                        if !photo.reactionSymbols.isEmpty {
                            Text(photo.reactionSymbols).font(.system(size: 16)).padding(.horizontal, 10).padding(.vertical, 5)
                                .background(.white.opacity(0.25), in: .capsule)
                        }
                    }
                    if let caption = photo.caption { Text("“\(caption)”").font(.label(16, .semibold)).lineLimit(2).opacity(0.85) }
                }
                .foregroundStyle(.white)
                .padding(28)
                .padding(.bottom, 30)
                .reveal(0.3)
            }
            .onAppear { withAnimation(.easeInOut(duration: 9)) { drift = true } }
        }
    }
}

struct PhotosCard: View {
    let stats: WrappedStats
    let palette: Palette

    var body: some View {
        let photos = Array(stats.photos.dropFirst().prefix(6))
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
