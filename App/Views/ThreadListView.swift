import SwiftUI

#if os(iOS)
struct ThreadListView: View {
    @Environment(AppModel.self) private var model
    let onPick: (Conversation) -> Void
    @State private var search = ""
    @State private var confirmingReset = false

    private var filtered: [Conversation] {
        let base = model.conversations.filter { $0.messageCount >= 10 }
        guard !search.isEmpty else { return base }
        return base.filter { $0.title.localizedCaseInsensitiveContains(search) || $0.handles.contains { $0.contains(search) } }
    }

    var body: some View {
        List {
            Section {
                ForEach(filtered) { conversation in
                    Button { onPick(conversation) } label: { ThreadRow(conversation: conversation) }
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
    let conversation: Conversation

    private static let palettes: [Palette] = [.sunset, .electric, .lime, .ocean, .candy, .ember, .mint]

    var body: some View {
        HStack(spacing: 14) {
            let palette = Self.palettes[conversation.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Self.palettes.count]
            ZStack {
                Circle().fill(LinearGradient(colors: palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                if conversation.isGroup {
                    Image(systemName: "person.3.fill").font(.system(size: 16, weight: .bold))
                } else {
                    Text(initials).font(.label(18, .heavy))
                }
            }
            .foregroundStyle(palette.ink)
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(conversation.title).font(.label(17, .bold)).lineLimit(1)
                Text(subtitle).font(.label(13, .medium)).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .foregroundStyle(.white)
    }

    private var initials: String {
        let letters = conversation.title.split(separator: " ").prefix(2).compactMap { $0.first(where: \.isLetter) }
        return letters.isEmpty ? "#" : String(letters).uppercased()
    }

    private var subtitle: String {
        var parts = ["\(conversation.messageCount.formatted()) messages"]
        if let first = conversation.firstDate { parts.append("since \(first.formatted(.dateTime.year()))") }
        return parts.joined(separator: " · ")
    }
}
