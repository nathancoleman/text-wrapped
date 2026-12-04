import SwiftUI

/// Anything that can appear in a thread list (local threads, or the Mac's threads seen from the iPhone).
protocol ThreadSummary {
    var title: String { get }
    var messageCount: Int { get }
    var firstDate: Date? { get }
    var lastDate: Date? { get }
}

extension Conversation: ThreadSummary {}
extension RemoteThread: ThreadSummary {}

enum ThreadSort: String, CaseIterable, Identifiable {
    case messages, recent, longest, oldest, name

    var id: String { rawValue }

    var label: String {
        switch self {
        case .messages: "Most messages"
        case .recent: "Most recent"
        case .longest: "Longest running"
        case .oldest: "First texted"
        case .name: "Name"
        }
    }

    var symbol: String {
        switch self {
        case .messages: "number"
        case .recent: "clock"
        case .longest: "calendar"
        case .oldest: "hourglass.bottomhalf.filled"
        case .name: "textformat"
        }
    }

    func sorted<T: ThreadSummary>(_ threads: [T]) -> [T] {
        switch self {
        case .messages:
            threads.sorted { $0.messageCount > $1.messageCount }
        case .recent:
            threads.sorted { ($0.lastDate ?? .distantPast) > ($1.lastDate ?? .distantPast) }
        case .longest:
            threads.sorted { Self.span($0) > Self.span($1) }
        case .oldest:
            threads.sorted { ($0.firstDate ?? .distantFuture) < ($1.firstDate ?? .distantFuture) }
        case .name:
            threads.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }

    /// The row's second line, leading with what the list is sorted by.
    func subtitle(_ t: some ThreadSummary) -> String {
        let count = "\(t.messageCount.formatted()) messages"
        switch self {
        case .recent:
            guard let last = t.lastDate else { return count }
            return "last text \(last.formatted(.relative(presentation: .named))) · \(count)"
        case .longest:
            guard let first = t.firstDate, let last = t.lastDate else { return count }
            let years = last.timeIntervalSince(first) / (365.25 * 86_400)
            let span = years >= 1 ? String(format: years >= 10 ? "%.0f years" : "%.1f years", years) : "\(Int(last.timeIntervalSince(first) / 86_400)) days"
            return "\(span) · \(count)"
        case .oldest:
            guard let first = t.firstDate else { return count }
            return "since \(first.formatted(.dateTime.month(.abbreviated).year())) · \(count)"
        case .messages, .name:
            guard let first = t.firstDate else { return count }
            return "\(count) · since \(first.formatted(.dateTime.year()))"
        }
    }

    private static func span(_ t: some ThreadSummary) -> TimeInterval {
        guard let first = t.firstDate, let last = t.lastDate else { return 0 }
        return last.timeIntervalSince(first)
    }
}

/// A "Sort by" menu bound to the shared preference.
struct ThreadSortMenu: View {
    @Binding var sort: ThreadSort

    var body: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(ThreadSort.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
            }
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
        }
        .help("Sort threads")
    }
}
