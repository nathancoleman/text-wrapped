import SwiftUI
import UniformTypeIdentifiers

#if os(iOS)

struct HomeView: View {
    @Environment(AppModel.self) private var model
    let onDemo: () -> Void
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

                    VStack(spacing: 12) {
                        Button { importing = true } label: {
                            Label("Import Messages database", systemImage: "tray.and.arrow.down.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(filled: true))

                        Button(action: onDemo) {
                            Label("Try a demo thread", systemImage: "sparkles").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PillButtonStyle(filled: false))
                    }
                    .reveal(0.2)

                    VStack(alignment: .leading, spacing: 18) {
                        Text("Getting your messages").font(.label(22, .heavy))
                        Text("iOS doesn't let apps read Messages, so Text Wrapped reads a copy of the database Messages keeps on your Mac.")
                            .font(.label(16, .medium)).opacity(0.85)

                        Step(n: 1, text: "On a Mac signed in to Messages in iCloud, give Terminal Full Disk Access (System Settings → Privacy & Security).")
                        Step(n: 2, text: "Run this in Terminal to save a copy to iCloud Drive:")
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
                        Step(n: 3, text: "Tap Import above and pick chat.db from iCloud Drive.")
                        Text("No Mac? An unencrypted Finder backup of your iPhone contains the same database as sms.db, which Text Wrapped also reads.")
                            .font(.label(14, .medium)).opacity(0.7)
                    }
                    .padding(20)
                    .background(.white.opacity(0.12), in: .rect(cornerRadius: 24))
                    .reveal(0.3)

                    Label("Everything stays on this phone. No accounts, no servers, no analytics.", systemImage: "lock.fill")
                        .font(.label(14, .semibold)).opacity(0.8)
                        .padding(.bottom, 30)
                }
                .padding(.horizontal, 24)
                .foregroundStyle(.white)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.database, .data, .item]) { result in
            if case .success(let url) = result { Task { await model.importFile(url) } }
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
