import Foundation

/// A tapback reaction (associated_message_type 2000–2006 in chat.db).
enum Reaction: Int, CaseIterable, Sendable {
    case love = 2000, like, dislike, laugh, emphasize, question, emoji

    var symbol: String {
        switch self {
        case .love: "❤️"
        case .like: "👍"
        case .dislike: "👎"
        case .laugh: "😂"
        case .emphasize: "‼️"
        case .question: "❓"
        case .emoji: "🫶"
        }
    }

    /// Text that older devices and SMS fallbacks send instead of a real tapback.
    static func fromFallbackText(_ text: String) -> Reaction? {
        let prefixes: [(String, Reaction)] = [
            ("Loved “", .love), ("Liked “", .like), ("Disliked “", .dislike),
            ("Laughed at “", .laugh), ("Emphasized “", .emphasize), ("Questioned “", .question),
        ]
        return prefixes.first { text.hasPrefix($0.0) }?.1
    }
}

struct ChatMessage: Sendable, Hashable {
    let date: Date
    let isFromMe: Bool
    /// Normalized handle of the sender (empty when `isFromMe`).
    let sender: String
    let text: String
    let reaction: Reaction?
    let hasAttachment: Bool
}

enum Handle {
    /// Phone numbers become their last 10 digits; emails are lowercased.
    static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("@") { return trimmed.lowercased() }
        let digits = trimmed.filter(\.isASCIIDigitCharacter)
        if digits.isEmpty { return trimmed.lowercased() }
        return String(digits.suffix(10))
    }

    static func display(_ normalized: String) -> String {
        guard normalized.count == 10, normalized.allSatisfy(\.isASCIIDigitCharacter) else { return normalized }
        let d = Array(normalized)
        return "(\(String(d[0..<3]))) \(String(d[3..<6]))-\(String(d[6..<10]))"
    }
}

private extension Character {
    var isASCIIDigitCharacter: Bool { isASCII && isNumber }
}
