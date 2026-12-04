import ImageIO
import SwiftUI

#if os(iOS)
struct ThreadListView: View {
    @Environment(AppModel.self) private var model
    let onPick: (Conversation) -> Void
    let onOpenWrap: (URL) -> Void
    @State private var search = ""
    @State private var confirmingReset = false
    @AppStorage("threadSort") private var sort: ThreadSort = .messages

    private var filtered: [Conversation] {
        let base = sort.sorted(model.conversations.filter { $0.messageCount >= 10 })
        guard !search.isEmpty else { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(search) || $0.handles.contains { $0.contains(search) } }
    }

    var body: some View {
        List {
            if model.remote.state == .connected, search.isEmpty {
                Section {
                    NavigationLink {
                        RemoteThreadsView(onOpenWrap: onOpenWrap)
                    } label: {
                        Label("Pick a thread on \(model.remote.macName ?? "your Mac")", systemImage: "laptopcomputer.and.iphone")
                            .font(.label(16, .bold)).foregroundStyle(.white)
                    }
                    .listRowBackground(Color.white.opacity(0.06))
                }
            }
            if !model.savedWraps.isEmpty, search.isEmpty {
                Section {
                    ForEach(model.savedWraps, id: \.self) { url in
                        Button { onOpenWrap(url) } label: { WrapRow(url: url) }
                            .listRowBackground(Color.white.opacity(0.06))
                    }
                    .onDelete { offsets in offsets.map { model.savedWraps[$0] }.forEach(model.deleteWrap) }
                } header: {
                    Text("Sent from your Mac").font(.label(15, .bold)).textCase(nil)
                }
            }
            if search.isEmpty, !model.availableYears.isEmpty {
                Section {
                    YearInTextButton(years: model.availableYears) { year, _ in try await model.yearInText(year) }
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
            }
            if search.isEmpty {
                Section { MyPhotoRow().listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
            }
            Section {
                ForEach(filtered) { conversation in
                    Button { onPick(conversation) } label: { ThreadRow(conversation: conversation, sort: sort) }
                        .listRowBackground(Color.white.opacity(0.06))
                }
            } header: {
                Text("Pick a thread to wrap").font(.label(15, .bold)).textCase(nil)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(hex: 0x0B0820))
        .navigationTitle("Text Wrapped")
        .searchable(text: $search, prompt: "Search people")
        .toolbar {
            ThreadSortMenu(sort: $sort)
            Menu {
                Button("Try the demo thread", systemImage: "sparkles") { onPick(DemoThread.conversation) }
                Button("Delete imported messages", systemImage: "trash", role: .destructive) { confirmingReset = true }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .confirmationDialog("Delete the imported copy of your messages from this phone?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { model.reset() }
        }
    }
}

#endif

struct ThreadRow: View {
    @Environment(AppModel.self) private var model
    let conversation: Conversation
    var sort: ThreadSort = .messages
    /// Photos sent along by the Mac (remote list); otherwise loaded from this device.
    var preloaded: [Data]?
    @State private var photos: [CGImage] = []

    private static let palettes: [Palette] = [.sunset, .electric, .lime, .ocean, .candy, .ember, .mint]

    var body: some View {
        HStack(spacing: 14) {
            let palette = Self.palettes[conversation.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Self.palettes.count]
            Group {
                if photos.count >= 2 {
                    // Two members, overlapping, like Messages shows a group without its own photo.
                    ZStack {
                        circle(photos[1]).frame(width: 32, height: 32).offset(x: 8, y: -8)
                        circle(photos[0]).frame(width: 32, height: 32).offset(x: -7, y: 7)
                            .overlay(Circle().stroke(Color(hex: 0x0B0820), lineWidth: 2).offset(x: -7, y: 7))
                    }
                } else if let photo = photos.first {
                    circle(photo)
                } else {
                    ZStack {
                        Circle().fill(LinearGradient(colors: palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        if conversation.isGroup {
                            Image(systemName: "person.3.fill").font(.system(size: 16, weight: .bold))
                        } else {
                            Text(initials).font(.label(18, .heavy))
                        }
                    }
                    .foregroundStyle(palette.ink)
                }
            }
            .frame(width: 48, height: 48)
            .task(id: conversation.id) {
                let data: [Data]
                if let preloaded { data = preloaded } else { data = await model.threadAvatars(for: conversation) }
                photos = data.compactMap { d in
                    CGImageSourceCreateWithData(d as CFData, nil).flatMap { PhotoLoader.thumbnail(source: $0, maxPixel: 160) }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(conversation.title).font(.label(17, .bold)).fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.label(13, .medium)).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .foregroundStyle(.white)
    }

    private func circle(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 1).resizable().scaledToFill().clipShape(.circle)
    }

    private var initials: String {
        let letters = conversation.title.split(separator: " ").prefix(2).compactMap { $0.first(where: \.isLetter) }
        return letters.isEmpty ? "#" : String(letters).uppercased()
    }

    private var subtitle: String { sort.subtitle(conversation) }
}

#if os(iOS)
/// A wrap received from the Mac, named after its thread.
struct WrapRow: View {
    let url: URL

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(LinearGradient(colors: (isYear ? Palette.sunset : Palette.electric).colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: isYear ? "calendar" : "gift.fill").font(.system(size: 18, weight: .bold))
            }
            .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(url.deletingPathExtension().lastPathComponent).font(.label(17, .bold)).fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.label(13, .medium)).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "play.fill").font(.footnote.bold()).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .foregroundStyle(.white)
    }

    private var isYear: Bool { url.lastPathComponent.hasPrefix("My ") && url.lastPathComponent.hasSuffix(" in text.textwrap") }

    private var subtitle: String {
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        return "Wrapped on your Mac · \(date.formatted(.dateTime.month(.abbreviated).day()))"
    }
}
#endif
