import SwiftUI

#if os(iOS)
/// Home-screen card for driving the Mac from the iPhone.
struct RemoteMacSection: View {
    @Environment(AppModel.self) private var model
    let onOpenWrap: (URL) -> Void

    var body: some View {
        let remote = model.remote
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "laptopcomputer.and.iphone").font(.system(size: 20, weight: .bold))
                Text(remote.isPaired ? (remote.macName ?? "Your Mac") : "Use your Mac").font(.label(22, .heavy)).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if remote.isPaired { StatusDot(state: remote.state) }
            }
            switch remote.state {
            case .unpaired:
                Text("Your Mac has your whole Messages history, photos included. Pair once and pick threads from here; the Mac does the work.")
                    .font(.label(15, .medium)).opacity(0.85)
                Step(n: 1, text: "Open Text Wrapped on your Mac and click Pair iPhone.")
                Step(n: 2, text: "Scan the code with this iPhone's Camera.")
            case .searching:
                Label("Looking for \(remote.macName ?? "your Mac") on Wi-Fi…", systemImage: "wifi").font(.label(15, .semibold)).opacity(0.85)
            case .failed(let message):
                Text(message).font(.label(15, .semibold)).opacity(0.85)
            case .connected:
                NavigationLink {
                    RemoteThreadsView(onOpenWrap: onOpenWrap)
                } label: {
                    Label("Pick a thread", systemImage: "bubble.left.and.text.bubble.right.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(filled: true))
                YearInTextButton(years: remote.years) { year, progress in try await remote.yearInText(year, progress: progress) }
            }
            if remote.isPaired {
                Menu("Pairing") {
                    Button("Forget \(remote.macName ?? "this Mac")", role: .destructive) { remote.forget() }
                }
                .font(.label(13, .semibold)).opacity(0.7)
            }
        }
        .padding(20)
        .background(.white.opacity(0.12), in: .rect(cornerRadius: 24))
        .foregroundStyle(.white)
    }
}

private struct StatusDot: View {
    let state: RemoteClient.State

    var body: some View {
        let (color, label): (Color, String) = switch state {
        case .connected: (.green, "Connected")
        case .searching: (.yellow, "Searching")
        default: (.orange, "Offline")
        }
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.label(12, .bold)).opacity(0.85)
        }
    }
}

/// The Mac's threads, listed on the iPhone. Tapping one asks the Mac to build the wrap.
struct RemoteThreadsView: View {
    @Environment(AppModel.self) private var model
    let onOpenWrap: (URL) -> Void
    @State private var search = ""
    @State private var working: RemoteThread?
    @State private var progress = ""
    @State private var error: String?
    @AppStorage("threadSort") private var sort: ThreadSort = .messages

    private var filtered: [RemoteThread] {
        let threads = sort.sorted(model.remote.threads)
        return search.isEmpty ? threads : threads.filter { $0.title.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List {
            if let threadsError = model.remote.threadsError {
                Text(threadsError).font(.label(15, .semibold)).listRowBackground(Color.red.opacity(0.25))
            }
            Section {
                ForEach(filtered) { thread in
                    Button { build(thread) } label: {
                        ThreadRow(conversation: Conversation(id: thread.id, chatIDs: [], handles: thread.isGroup ? ["", " "] : [""],
                                                             groupName: "", title: thread.title, messageCount: thread.messageCount,
                                                             firstDate: thread.firstDate, lastDate: thread.lastDate), sort: sort,
                                  preloaded: thread.avatars ?? [])
                    }
                    .listRowBackground(Color.white.opacity(0.06))
                    .disabled(working != nil)
                }
            } header: {
                Text("On \(model.remote.macName ?? "your Mac")").font(.label(15, .bold)).textCase(nil)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(hex: 0x0B0820))
        .navigationTitle("Pick a thread")
        .searchable(text: $search, prompt: "Search people")
        .refreshable { await model.remote.refreshThreads() }
        .toolbar { ThreadSortMenu(sort: $sort) }
        .task { if model.remote.threads.isEmpty { await model.remote.refreshThreads() } }
        .overlay {
            if let working {
                LoadingView(message: progress.isEmpty ? "Wrapping \(working.title) on your Mac…" : progress)
            }
        }
        .alert("Couldn't wrap that thread", isPresented: .constant(error != nil), presenting: error) { _ in
            Button("OK") { error = nil }
        } message: { Text($0) }
    }

    private func build(_ thread: RemoteThread) {
        working = thread
        progress = ""
        Task {
            defer { working = nil }
            do {
                let data = try await model.remote.wrap(thread.id) { progress = $0 }
                let url = try model.saveWrap(data, named: thread.isGroup ? thread.title : "You & \(thread.title)")
                onOpenWrap(url)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
#endif

#if os(macOS)
import CoreImage.CIFilterBuiltins

/// Shows the QR code an iPhone scans with its Camera to pair.
struct PairingSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingReset = false

    var body: some View {
        let remote = model.remote
        VStack(spacing: 18) {
            Text("Pair your iPhone").font(.display(28))
            Text("Scan this with your iPhone's Camera. Then pick threads on your phone and this Mac builds the wraps.")
                .font(.label(14, .medium)).multilineTextAlignment(.center).opacity(0.8).frame(maxWidth: 360)
            if let qr = Self.qrCode(remote.pairingURL.absoluteString) {
                Image(decorative: qr, scale: 1)
                    .interpolation(.none).resizable().frame(width: 240, height: 240)
                    .padding(14).background(.white, in: .rect(cornerRadius: 16))
            }
            if remote.lockedOut {
                Label("Too many failed connection attempts. Reset pairing to start again.", systemImage: "exclamationmark.triangle.fill")
                    .font(.label(13, .semibold)).foregroundStyle(.orange)
            } else {
                Label(remote.connectedDevices > 0 ? "iPhone connected" : "Waiting on Wi-Fi as “\(remote.macName)”",
                      systemImage: remote.connectedDevices > 0 ? "checkmark.circle.fill" : "wifi")
                    .font(.label(13, .semibold)).opacity(0.8)
            }
            Text("The code is a secret key: anyone who scans it can ask this Mac for recaps while on your network. Reset it if you shared it by mistake.")
                .font(.label(12, .medium)).multilineTextAlignment(.center).opacity(0.6).frame(maxWidth: 360)
            HStack {
                Button("Reset Pairing…") { confirmingReset = true }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 440)
        .confirmationDialog("Reset pairing? Paired iPhones will need to scan the new code.", isPresented: $confirmingReset) {
            Button("Reset", role: .destructive) { remote.resetPairing() }
        }
    }

    static func qrCode(_ string: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)) else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
#endif
