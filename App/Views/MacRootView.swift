#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MacRootView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Conversation.ID?
    @State private var stats: WrappedStats?
    @State private var yearStory: YearInText?
    @State private var building: String?
    @State private var buildError: String?
    @State private var search = ""
    @State private var importing = false
    @State private var wrapURL: URL?
    @State private var pairing = false
    @AppStorage("threadSort") private var sort: ThreadSort = .messages

    private var threads: [Conversation] {
        let base = sort.sorted(model.conversations.filter { $0.messageCount >= 10 })
        guard !search.isEmpty else { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(search) || $0.handles.contains { $0.contains(search) } }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                if model.phase == .ready, !model.availableYears.isEmpty {
                    Section("Your year in text") {
                        ForEach(model.availableYears.prefix(3), id: \.self) { y in
                            Label("\(String(y)) in text", systemImage: "calendar").tag("year:\(y)")
                        }
                        if model.availableYears.count > 3 {
                            DisclosureGroup("Earlier years") {
                                ForEach(model.availableYears.dropFirst(3), id: \.self) { y in
                                    Label("\(String(y)) in text", systemImage: "calendar").tag("year:\(y)")
                                }
                            }
                        }
                    }
                }
                if model.phase == .ready {
                    Section("Threads") {
                        ForEach(threads) { ThreadRow(conversation: $0, sort: sort).tag($0.id) }
                    }
                }
                Section("Try it") {
                    ThreadRow(conversation: DemoThread.conversation).tag(DemoThread.conversation.id)
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: "Search people")
            .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 420)
            .toolbar {
                ToolbarItem {
                    Button { Task { await model.refreshLocal() } } label: { Label("Reload Messages", systemImage: "arrow.clockwise") }
                        .help("Reload Messages (⌘R)")
                }
                ToolbarItem { ThreadSortMenu(sort: $sort) }
                ToolbarItem {
                    Button { pairing = true } label: {
                        Label("Pair iPhone", systemImage: model.remote.connectedDevices > 0 ? "iphone.radiowaves.left.and.right" : "iphone")
                    }
                    .help(model.remote.connectedDevices > 0 ? "iPhone connected" : "Pair your iPhone")
                }
            }
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(hex: 0x0B0820))
                .toolbar {
                    if stats != nil {
                        ToolbarItem(placement: .primaryAction) { sendButton }
                    }
                }
        }
        .navigationTitle("Text Wrapped")
        .sheet(isPresented: $pairing) { PairingSheet() }
        .task {
            // Launch with `-demoPage N` to open the demo (used for screenshots).
            if UserDefaults.standard.object(forKey: "demoPage") != nil { selection = DemoThread.conversation.id }
        }
        .onChange(of: selection) { _, id in build(id) }
        .onChange(of: model.phase) { _, phase in if phase != .ready, selection != DemoThread.conversation.id { selection = nil; stats = nil } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.database, .data, .item]) { result in
            if case .success(let url) = result { Task { await model.importFile(url) } }
        }
    }

    @ViewBuilder private var detail: some View {
        if let building {
            LoadingView(message: "Wrapping \(building)…")
        } else if let yearStory {
            YearStoryView(year: yearStory, embedded: true)
                .id(yearStory.id)
                .aspectRatio(9 / 19.5, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 34))
                .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
                .padding(32)
        } else if let stats {
            StoryView(stats: stats, startIndex: UserDefaults.standard.integer(forKey: "demoPage"), embedded: true)
                .id(stats.id)
                .aspectRatio(9 / 19.5, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 34))
                .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
                .padding(32)
        } else {
            switch model.phase {
            case .loading(let message): LoadingView(message: message)
            case .needsAccess: AccessView(importing: $importing)
            case .failed(let message): MessageView(icon: "exclamationmark.triangle.fill", title: "Couldn't read Messages", message: message, importing: $importing)
            case .ready, .empty:
                MessageView(
                    icon: "bubble.left.and.text.bubble.right.fill",
                    title: buildError == nil ? "Pick a thread" : "Couldn't build the recap",
                    message: buildError ?? "Choose someone in the sidebar to see your whole thread, wrapped. Use ← → or click to move through it.",
                    importing: nil)
            }
        }
    }

    @ViewBuilder private var sendButton: some View {
        if let wrapURL {
            Menu {
                Button("AirDrop…", systemImage: "airplayaudio") { airDrop(wrapURL) }
                Button("Save to iCloud Drive…", systemImage: "icloud.and.arrow.up") { save(wrapURL) }
                ShareLink("Other Ways…", item: wrapURL)
            } label: {
                Label("Send to iPhone", systemImage: "iphone.and.arrow.forward")
            } primaryAction: {
                airDrop(wrapURL)
            }
            .help("Send this recap to your iPhone. Your phone just plays it.")
        } else {
            ProgressView().controlSize(.small).help("Packing the recap…")
        }
    }

    private func airDrop(_ url: URL) {
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: [url])
    }

    private func save(_ url: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = url.lastPathComponent
        panel.allowedContentTypes = [.textWrap]
        let iCloud = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Mobile Documents/com~apple~CloudDocs")
        if FileManager.default.fileExists(atPath: iCloud.path) { panel.directoryURL = iCloud }
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: url, to: dest)
    }

    private func build(_ id: Conversation.ID?) {
        stats = nil
        yearStory = nil
        wrapURL = nil
        if let id, id.hasPrefix("year:"), let year = Int(id.dropFirst(5)) {
            building = "\(year)"
            buildError = nil
            Task {
                defer { if selection == id { building = nil } }
                do {
                    let result = try await model.yearInText(year)
                    if selection == id { yearStory = result }
                } catch {
                    if selection == id { buildError = error.localizedDescription }
                }
            }
            return
        }
        buildError = nil
        guard let id else { return }
        let conversation = id == DemoThread.conversation.id ? DemoThread.conversation : model.conversations.first { $0.id == id }
        guard let conversation else { return }
        building = id == DemoThread.conversation.id ? DemoThread.name : conversation.title
        Task {
            defer { if selection == id { building = nil } }
            do {
                let result = try await model.wrapped(for: conversation)
                guard selection == id else { return }
                if result.total == 0 {
                    buildError = "That thread has no messages to recap."
                } else {
                    stats = result
                    building = nil
                    let url = try await model.makeWrapFile(result)
                    if selection == id { wrapURL = url }
                }
            } catch {
                if selection == id { buildError = error.localizedDescription }
            }
        }
    }
}

private struct AccessView: View {
    @Environment(AppModel.self) private var model
    @Binding var importing: Bool

    private static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!

    var body: some View {
        ZStack {
            GradientBackground(palette: .electric)
            VStack(alignment: .leading, spacing: 22) {
                Text("Let Text Wrapped\nread Messages").font(.display(46)).reveal()
                Text("macOS keeps your Messages history behind Full Disk Access. Text Wrapped reads a private copy and never sends anything off this Mac.")
                    .font(.label(17, .medium)).opacity(0.85).reveal(0.1)
                VStack(alignment: .leading, spacing: 14) {
                    Step(n: 1, text: "Open Privacy & Security → Full Disk Access.")
                    Step(n: 2, text: "Turn on Text Wrapped. If it isn't listed, click + and choose it from Applications.")
                    Step(n: 3, text: "Come back and click Try again.")
                }
                .reveal(0.2)
                HStack(spacing: 12) {
                    Button("Open Full Disk Access") { NSWorkspace.shared.open(Self.settingsURL) }
                        .buttonStyle(PillButtonStyle(filled: true))
                    Button("Try again") { Task { await model.refreshLocal() } }
                        .buttonStyle(PillButtonStyle(filled: false))
                }
                .reveal(0.3)
                Button("Or import a chat.db file…") { importing = true }
                    .buttonStyle(.plain).font(.label(14, .semibold)).opacity(0.8)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 520, alignment: .leading)
            .padding(40)
        }
    }
}

private struct MessageView: View {
    @Environment(AppModel.self) private var model
    let icon: String
    let title: String
    let message: String
    let importing: Binding<Bool>?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 54)).foregroundStyle(Color(hex: 0xFF2EC4))
            Text(title).font(.display(30))
            Text(message).font(.label(16, .medium)).multilineTextAlignment(.center).opacity(0.75).frame(maxWidth: 420)
            if let importing {
                HStack(spacing: 12) {
                    Button("Try again") { Task { await model.refreshLocal() } }.buttonStyle(PillButtonStyle(filled: true))
                    Button("Import chat.db…") { importing.wrappedValue = true }.buttonStyle(PillButtonStyle(filled: false))
                }
            }
        }
        .foregroundStyle(.white)
        .padding(40)
    }
}
#endif
