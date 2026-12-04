import CryptoKit
import Foundation
import Network
import Security

/// The iPhone drives the Mac over the local network: it lists the Mac's threads and asks it to
/// build a wrap, and the Mac does the work and sends the finished `.textwrap` back.
///
/// Security: the Mac shows a QR code holding a random 32-character pairing secret. The secret
/// becomes a TLS pre-shared key, so only a paired iPhone can complete the handshake and
/// everything on the wire is encrypted. Nothing is reachable beyond the local network.
enum Remote {
    static let serviceType = "_textwrap._tcp"
    static let maxFrame = 64 * 1024 * 1024

    static func parameters(secret: String) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let key = SymmetricKey(data: Data(secret.utf8))
        let psk = HMAC<SHA256>.authenticationCode(for: Data("TextWrapped-PSK".utf8), using: key)
        let pskData = psk.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("TextWrapped".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(tls.securityProtocolOptions, pskData as __DispatchData, identity as __DispatchData)
        sec_protocol_options_append_tls_ciphersuite(tls.securityProtocolOptions, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        sec_protocol_options_set_max_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)

        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 5
        let params = NWParameters(tls: tls, tcp: tcp)
        params.includePeerToPeer = true
        return params
    }

    static func newSecret() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }

    /// `textwrapped://pair?secret=…&mac=…`, shown on the Mac as a QR code and opened by the iPhone Camera.
    static func pairingURL(secret: String, macName: String) -> URL {
        var c = URLComponents()
        c.scheme = "textwrapped"
        c.host = "pair"
        c.queryItems = [URLQueryItem(name: "secret", value: secret), URLQueryItem(name: "mac", value: macName)]
        return c.url!
    }
}

struct RemoteThread: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var messageCount: Int
    var firstDate: Date?
    var lastDate: Date?
    var isGroup: Bool
    /// Up to two small JPEGs: the group photo or contact photos, as Messages shows them.
    var avatars: [Data]? = nil
}

enum RemoteRequest: Codable, Sendable {
    case listThreads
    case wrap(id: String)
    case yearInText(year: Int)
}

enum RemoteResponse: Codable, Sendable {
    case threads([RemoteThread])
    case progress(String)
    case wrap(Data)
    case year(Data)
    case failure(String)
}

/// Length-prefixed JSON frames over an NWConnection.
enum RemoteFraming {
    /// Encodes off the main thread (thread lists with photos run to megabytes), then sends.
    static func send<T: Encodable & Sendable>(_ value: T, on connection: NWConnection) {
        DispatchQueue.global(qos: .userInitiated).async {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            guard let body = try? encoder.encode(value) else { return }
            var length = UInt32(body.count).bigEndian
            let header = Data(bytes: &length, count: 4)
            connection.send(content: header + body, completion: .contentProcessed { _ in })
        }
    }

    static func receive<T: Decodable>(_ type: T.Type, on connection: NWConnection, handler: @escaping @Sendable (Result<T, Error>) -> Void) {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { header, _, _, error in
            if let error { return handler(.failure(error)) }
            guard let header, header.count == 4 else { return handler(.failure(URLError(.networkConnectionLost))) }
            let length = Int(header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).bigEndian })
            guard length > 0, length <= Remote.maxFrame else { return handler(.failure(URLError(.dataLengthExceedsMaximum))) }
            connection.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, _, error in
                if let error { return handler(.failure(error)) }
                guard let body, body.count == length else { return handler(.failure(URLError(.networkConnectionLost))) }
                // Decode off the main thread so a big thread list never freezes the UI.
                DispatchQueue.global(qos: .userInitiated).async {
                    let decoder = JSONDecoder()
                    decoder.dateDecodingStrategy = .iso8601
                    handler(Result { try decoder.decode(T.self, from: body) })
                }
            }
        }
    }
}

/// Small Keychain wrapper for the pairing secret.
enum Keychain {
    private static let service = "dev.nathancoleman.TextWrapped"

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String?, for key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        guard let value else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}
