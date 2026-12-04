import SwiftUI

@main
struct TextWrappedApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            #if os(iOS)
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .task { await model.start() }
            #else
            MacRootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .frame(minWidth: 820, minHeight: 640)
                .task { await model.start() }
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 920)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Reload Messages") { Task { await model.refreshLocal() } }
                    .keyboardShortcut("r")
            }
        }
        #endif
    }
}

#if os(iOS)
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var story: WrappedStats?
    @State private var yearStory: YearInText?
    @State private var building: String?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                switch model.phase {
                case .ready:
                    ThreadListView(onPick: open, onOpenWrap: { openWrap($0, receive: false) })
                case .loading(let message):
                    LoadingView(message: message)
                case .empty, .failed, .needsAccess:
                    HomeView(onDemo: { open(DemoThread.conversation) }, onOpenWrap: openWrap)
                }
            }
        }
        .overlay {
            if let building { LoadingView(message: "Wrapping \(building)…").transition(.opacity) }
        }
        .animation(.easeInOut, value: building)
        .fullScreenCover(item: $story) { StoryView(stats: $0, startIndex: UserDefaults.standard.integer(forKey: "demoPage")) }
        .fullScreenCover(item: $yearStory) { YearStoryView(year: $0, startIndex: UserDefaults.standard.integer(forKey: "demoPage")) }
        .task {
            // Launch with `-demoPage N` to jump straight into page N of the demo (used for screenshots);
            // add `-demoYear 2026` to open the demo year in text instead.
            let year = UserDefaults.standard.integer(forKey: "demoYear")
            if year > 0 {
                yearStory = await Task.detached { DemoThread.year(year) }.value
                if let yearStory { model.keep(yearStory) }
            } else if UserDefaults.standard.object(forKey: "demoPage") != nil {
                open(DemoThread.conversation)
            }
        }
        .onOpenURL { url in
            if url.scheme == "textwrapped" {
                if !model.remote.pair(with: url) { error = "That pairing code didn't work. Scan it again from the Mac." }
            } else {
                openWrap(url, receive: true)
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { model.remote.connect() } }
        .alert("Couldn't build the recap", isPresented: .constant(error != nil), presenting: error) { _ in
            Button("OK") { error = nil }
        } message: { Text($0) }
    }

    /// Opens a `.textwrap` from the Mac. `receive` copies it into the saved list first.
    private func openWrap(_ url: URL, receive: Bool) {
        building = "your recap"
        Task {
            defer { building = nil }
            do {
                let content = receive ? try await model.receiveWrap(url) : try await model.openContent(url)
                switch content {
                case .thread(let stats): story = stats
                case .year(let year): yearStory = year
                }
            } catch {
                self.error = "That wrap couldn't be opened. Try sending it from the Mac again."
            }
        }
    }

    private func open(_ conversation: Conversation) {
        building = conversation.id == DemoThread.conversation.id ? DemoThread.name : conversation.title
        Task {
            defer { building = nil }
            do {
                let stats = try await model.wrapped(for: conversation)
                if stats.total == 0 { error = "That thread has no messages to recap." } else {
                    story = stats
                    if conversation.id != DemoThread.conversation.id { Task { await model.keep(stats) } }
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

#endif

struct LoadingView: View {
    let message: String
    @State private var pulse = false

    var body: some View {
        ZStack {
            GradientBackground(palette: .electric)
            VStack(spacing: 20) {
                Image(systemName: "bubble.left.and.text.bubble.right.fill")
                    .font(.system(size: 56))
                    .scaleEffect(pulse ? 1.1 : 0.92)
                    .animation(.easeInOut(duration: 0.8).repeatForever(), value: pulse)
                Text(message).font(.label(20))
            }
            .foregroundStyle(.white)
        }
        .onAppear { pulse = true }
    }
}
