import Messages
import SwiftUI

/// Text Wrapped in the Messages app drawer: pick a saved wrap and drop it into the conversation.
/// iOS doesn't tell extensions who a conversation is with, so you choose the wrap yourself.
final class MessagesViewController: MSMessagesAppViewController {
    private var host: UIHostingController<WrapPicker>?

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        let picker = WrapPicker(
            expand: { [weak self] in self?.requestPresentationStyle(.expanded) },
            send: { [weak self] urls in
                guard let conversation = self?.activeConversation else { return }
                for url in urls { conversation.insertAttachment(url, withAlternateFilename: nil) }
                self?.requestPresentationStyle(.compact)
            })
        let host = UIHostingController(rootView: picker)
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        self.host = host
    }

    override func didResignActive(with conversation: MSConversation) {
        host?.willMove(toParent: nil)
        host?.view.removeFromSuperview()
        host?.removeFromParent()
        host = nil
        super.didResignActive(with: conversation)
    }
}

struct WrapPicker: View {
    let expand: () -> Void
    let send: ([URL]) -> Void
    @State private var recents: [URL] = RecentWraps.load()
    @State private var chosen: URL?
    @State private var working: String?
    @State private var picking = false

    var body: some View {
        ZStack {
            Color(hex: 0x0B0820).ignoresSafeArea()
            if let working {
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text(working).font(.label(15, .semibold))
                }
                .foregroundStyle(.white)
            } else if let chosen {
                options(for: chosen)
            } else {
                list
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.textWrap]) { result in
            guard case .success(let url) = result else { return }
            RecentWraps.add(url)
            recents = RecentWraps.load()
            chosen = url
            expand()
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Share a wrap").font(.label(17, .heavy)).foregroundStyle(.white).padding(.top, 14)
                Button { picking = true; expand() } label: {
                    Label("Choose a wrap…", systemImage: "folder.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(filled: true))
                Text("Wraps are in Files › On My iPhone › Text Wrapped › Wraps.")
                    .font(.label(13, .medium)).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                if !recents.isEmpty {
                    Text("Recent").font(.label(14, .heavy)).foregroundStyle(.white.opacity(0.8)).padding(.top, 6)
                }
                ForEach(recents, id: \.self) { url in
                    Button { chosen = url; expand() } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "gift.fill").font(.system(size: 16, weight: .bold))
                                .frame(width: 38, height: 38)
                                .background(LinearGradient(colors: Palette.electric.colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: .circle)
                            Text(url.deletingPathExtension().lastPathComponent).font(.label(16, .bold))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.bold()).opacity(0.5)
                        }
                        .foregroundStyle(.white)
                        .padding(12)
                        .background(.white.opacity(0.08), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private func options(for url: URL) -> some View {
        ScrollView {
        VStack(spacing: 12) {
            HStack {
                Button { chosen = nil } label: { Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)) }
                Text(url.deletingPathExtension().lastPathComponent).font(.label(18, .heavy)).fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .foregroundStyle(.white)
            Button { render(url, all: false) } label: {
                Label("Send the recap card", systemImage: "photo").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(filled: true))
            Button { render(url, all: true) } label: {
                Label("Send every card", systemImage: "square.stack.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(filled: false))
            Button { sendFile(url) } label: {
                Label("Send the wrap file", systemImage: "doc.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(filled: false))
            Text("Cards arrive as photos anyone can see. The wrap file plays as a story for friends who have Text Wrapped.")
                .font(.label(13, .medium)).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        }
    }

    /// Copies the wrap somewhere Messages can read it, then attaches it.
    private func sendFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let copy = FileManager.default.temporaryDirectory.appending(path: url.lastPathComponent)
        try? FileManager.default.removeItem(at: copy)
        guard (try? FileManager.default.copyItem(at: url, to: copy)) != nil else { return }
        send([copy])
    }

    private func renderYear(_ year: YearInText, all: Bool) async -> [URL] {
        let era = Era.of(year: year.year)
        let dir = FileManager.default.temporaryDirectory.appending(path: "cards-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let pages = all ? year.pages : [.summary]
        var urls: [URL] = []
        for (i, page) in pages.enumerated() {
            working = all ? "Drawing card \(i + 1) of \(pages.count)…" : "Drawing your year…"
            await Task.yield()
            let image = page == .summary && !all
                ? StoryRenderer.image(YearPoster(year: year, palette: YearPage.summary.palette))
                : StoryRenderer.image(YearInTextCard(page: page, year: year).environment(\.era, era))
            guard let data = image?.jpegData(compressionQuality: 0.88) else { continue }
            let file = dir.appending(path: String(format: "%02d.jpg", i + 1))
            if (try? data.write(to: file)) != nil { urls.append(file) }
        }
        return urls
    }

    private func render(_ url: URL, all: Bool) {
        working = all ? "Drawing cards…" : "Drawing the recap…"
        Task { @MainActor in
            defer { working = nil }
            let scoped = url.startAccessingSecurityScopedResource()
            let content = try? WrapArchive.content(url)
            if scoped { url.stopAccessingSecurityScopedResource() }
            if case .year(let year) = content {
                send(await renderYear(year, all: all))
                return
            }
            guard case .thread(let stats) = content else { return }
            let pages = all ? stats.pages : [.summary]
            let dir = FileManager.default.temporaryDirectory.appending(path: "cards-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var urls: [URL] = []
            for (i, page) in pages.enumerated() {
                working = all ? "Drawing card \(i + 1) of \(pages.count)…" : "Drawing the recap…"
                await Task.yield()
                // Each card is rendered and written right away to stay within the extension's memory limit.
                let image: PlatformImage? = page == .summary && !all
                    ? StoryRenderer.poster(stats: stats)
                    : StoryRenderer.image(of: page, stats: stats)
                guard let data = image?.jpegData(compressionQuality: 0.88) else { continue }
                let file = dir.appending(path: String(format: "%02d.jpg", i + 1))
                if (try? data.write(to: file)) != nil { urls.append(file) }
            }
            send(urls)
        }
    }
}

/// Wraps picked before, remembered as security-scoped bookmarks in the extension's own storage.
enum RecentWraps {
    private static let key = "recentWraps"

    static func load() -> [URL] {
        let items = UserDefaults.standard.array(forKey: key) as? [Data] ?? []
        return items.compactMap { data in
            var stale = false
            return try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale)
        }
    }

    static func add(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData() else { return }
        var items = UserDefaults.standard.array(forKey: key) as? [Data] ?? []
        items.removeAll { existing in
            var stale = false
            return (try? URL(resolvingBookmarkData: existing, bookmarkDataIsStale: &stale))?.lastPathComponent == url.lastPathComponent
        }
        items.insert(data, at: 0)
        UserDefaults.standard.set(Array(items.prefix(8)), forKey: key)
    }
}
