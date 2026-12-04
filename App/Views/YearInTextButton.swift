import SwiftUI

/// "Your year in text" with a year menu; builds the year (on the Mac when paired) and plays it.
struct YearInTextButton: View {
    @Environment(AppModel.self) private var model
    let years: [Int]
    let build: (Int, @escaping (String) -> Void) async throws -> YearInText
    @State private var story: YearInText?
    @State private var working: String?
    @State private var error: String?

    var body: some View {
        Menu {
            ForEach(years, id: \.self) { y in Button(String(y)) { run(y) } }
        } label: {
            Label("Your year in text", systemImage: "calendar").frame(maxWidth: .infinity)
        } primaryAction: {
            if let y = years.first { run(y) }
        }
        .buttonStyle(PillButtonStyle(filled: false))
        .overlay { if let working { LoadingView(message: working).ignoresSafeArea() } }
        #if os(iOS)
        .fullScreenCover(item: $story) { YearStoryView(year: $0) }
        #else
        .sheet(item: $story) { YearStoryView(year: $0).frame(width: 420, height: 860) }
        #endif
        .alert("Couldn't build your year", isPresented: .constant(error != nil), presenting: error) { _ in
            Button("OK") { error = nil }
        } message: { Text($0) }
    }

    private func run(_ year: Int) {
        working = "Gathering \(year)…"
        Task {
            defer { working = nil }
            do {
                let result = try await build(year) { working = $0 }
                story = result
                #if os(iOS)
                model.keep(result)
                #endif
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
