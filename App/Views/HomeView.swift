import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

#if os(iOS)

struct HomeView: View {
    @Environment(AppModel.self) private var model
    let onDemo: () -> Void
    let onOpenWrap: (URL, Bool) -> Void
    @State private var importing = false
    @State private var copied = false

    static let exportCommand = #"sqlite3 ~/Library/Messages/chat.db ".backup '$HOME/Library/Mobile Documents/com~apple~CloudDocs/chat.db'""#

    var body: some View {
        ZStack {
            GradientBackground(palette: .electric)
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Text\nWrapped").font(.display(64)).lineSpacing(-8).reveal()
                        Text("Your whole thread with someone, recapped.").font(.label(20, .semibold)).opacity(0.85).reveal(0.1)
                    }
                    .padding(.top, 40)

                    if case .failed(let message) = model.phase {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.label(15, .semibold))
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.red.opacity(0.35), in: .rect(cornerRadius: 16))
                    }

                    RemoteMacSection(onOpenWrap: { onOpenWrap($0, false) }).reveal(0.12)

                    MyPhotoRow().reveal(0.14)

                    if !model.savedWraps.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Sent from your Mac").font(.label(22, .heavy))
                            ForEach(model.savedWraps, id: \.self) { url in
                                Button { onOpenWrap(url, false) } label: { WrapRow(url: url) }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button("Delete", systemImage: "trash", role: .destructive) { model.deleteWrap(url) }
                                    }
                            }
                        }
                        .padding(20)
                        .background(.white.opacity(0.12), in: .rect(cornerRadius: 24))
                        .reveal(0.15)
                    }

                    VStack(spacing: 12) {
                        Button { importing = true } label: {
                            Label("Open a wrap or database", systemImage: "tray.and.arrow.down.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(filled: true))

                        Button(action: onDemo) {
                            Label("Try a demo thread", systemImage: "sparkles").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(filled: false))
                    }
                    .reveal(0.3)

                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("You can also wrap threads on this phone from a copy of the Messages database. Photos aren't included this way.")
                                .font(.label(15, .medium)).opacity(0.85)
                            Step(n: 1, text: "On your Mac, give Terminal Full Disk Access and run:")
                            Button {
                                UIPasteboard.general.string = Self.exportCommand
                                copied = true
                            } label: {
                                HStack(alignment: .top) {
                                    Text(Self.exportCommand).font(.system(size: 13, design: .monospaced)).multilineTextAlignment(.leading)
                                    Spacer(minLength: 8)
                                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                }
                                .padding(14)
                                .background(.black.opacity(0.35), in: .rect(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            Step(n: 2, text: "Tap Open above and pick chat.db from iCloud Drive.")
                            Text("No Mac? An unencrypted Finder backup of your iPhone contains the same database as sms.db.")
                                .font(.label(14, .medium)).opacity(0.7)
                        }
                        .padding(.top, 12)
                    } label: {
                        Text("No Mac app? Import the database").font(.label(17, .heavy))
                    }
                    .tint(.white)
                    .padding(20)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 24))
                    .reveal(0.4)

                    Label("Everything stays on your own devices. No accounts, no servers, no analytics.", systemImage: "lock.fill")
                        .font(.label(14, .semibold)).opacity(0.8)
                        .padding(.bottom, 30)
                }
                .padding(.horizontal, 24)
                .foregroundStyle(.white)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.textWrap, .database, .folder, .data, .item]) { result in
            guard case .success(let url) = result else { return }
            if url.pathExtension == "textwrap" { onOpenWrap(url, true) } else { Task { await model.importFile(url) } }
        }
    }
}

#endif

#if os(iOS)
/// Lets you pick the photo shown for you on the first page (iOS can't read your own contact card).
struct MyPhotoRow: View {
    @Environment(AppModel.self) private var model
    @State private var item: PhotosPickerItem?
    @State private var version = 0

    var body: some View {
        let _ = version
        HStack(spacing: 14) {
            AvatarView(avatar: Avatar(name: "You", isMe: true, imageData: try? Data(contentsOf: ContactResolver.myPhotoURL)), side: 52)
                .environment(\.era, .widget)
            VStack(alignment: .leading, spacing: 2) {
                Text("Your photo").font(.label(17, .heavy))
                Text(model.hasMyPhoto ? "Shown next to your friend on the first page." : "Pick one to sit next to your friend on the first page.")
                    .font(.label(13, .medium)).opacity(0.75)
            }
            Spacer()
            PhotosPicker(selection: $item, matching: .images) {
                Text(model.hasMyPhoto ? "Change" : "Choose").font(.label(15, .heavy))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.white.opacity(0.2), in: .capsule)
            }
        }
        .padding(16)
        .background(.white.opacity(0.12), in: .rect(cornerRadius: 24))
        .foregroundStyle(.white)
        .onChange(of: item) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                    model.setMyPhoto(data)
                    version += 1
                }
            }
        }
    }
}
#endif

struct Step: View {
    let n: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.label(14, .heavy))
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.9), in: .circle)
                .foregroundStyle(Color(hex: 0x2B12FF))
            Text(text).font(.label(16, .medium))
        }
    }
}

struct PillButtonStyle: ButtonStyle {
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.label(18, .heavy))
            .padding(.vertical, 18)
            .padding(.horizontal, 24)
            .foregroundStyle(filled ? Color(hex: 0x1B0B2E) : .white)
            .background {
                Capsule().fill(filled ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.16)))
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
