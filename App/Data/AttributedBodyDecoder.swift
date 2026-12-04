import Foundation

/// Since macOS Ventura / iOS 16, many rows in chat.db leave `message.text` empty and store
/// the text inside `attributedBody`, an NSAttributedString archived as a typedstream.
/// The plain string follows the first `NSString` class marker, after a `+` type byte and a
/// length prefix (one byte, or 0x81 + UInt16 LE, or 0x82 + UInt32 LE).
enum AttributedBodyDecoder {
    private static let marker = Array("NSString".utf8)

    static func text(from data: Data) -> String? {
        let bytes = [UInt8](data)
        guard let markerStart = firstIndex(of: marker, in: bytes) else { return nil }

        var i = markerStart + marker.count
        let searchLimit = min(bytes.count, i + 16)
        while i < searchLimit, bytes[i] != 0x2B { i += 1 }
        guard i < searchLimit else { return nil }
        i += 1
        guard i < bytes.count else { return nil }

        let length: Int
        switch bytes[i] {
        case 0x81:
            guard i + 2 < bytes.count else { return nil }
            length = Int(bytes[i + 1]) | Int(bytes[i + 2]) << 8
            i += 3
        case 0x82:
            guard i + 4 < bytes.count else { return nil }
            length = Int(bytes[i + 1]) | Int(bytes[i + 2]) << 8 | Int(bytes[i + 3]) << 16 | Int(bytes[i + 4]) << 24
            i += 5
        default:
            length = Int(bytes[i])
            i += 1
        }

        guard length > 0, i + length <= bytes.count else { return nil }
        return String(decoding: bytes[i..<(i + length)], as: UTF8.self)
    }

    private static func firstIndex(of needle: [UInt8], in haystack: [UInt8]) -> Int? {
        guard needle.count <= haystack.count else { return nil }
        let first = needle[0]
        var i = 0
        let last = haystack.count - needle.count
        while i <= last {
            if haystack[i] == first, Array(haystack[i..<(i + needle.count)]) == needle { return i }
            i += 1
        }
        return nil
    }
}
