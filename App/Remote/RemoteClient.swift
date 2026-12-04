#if os(iOS)
import Foundation
import Network
import Observation

/// Runs on the iPhone: finds the paired Mac on the local network and asks it for wraps.
@MainActor
@Observable
final class RemoteClient {
    enum State: Equatable {
        case unpaired
        case searching
        case connected
        case failed(String)
    }

    private(set) var state: State = .unpaired
    private(set) var macName: String?
    private(set) var threads: [RemoteThread] = []
    private(set) var threadsError: String?

    private var secret: String?
    private var browser: NWBrowser?
    private var connection: NWConnection?
    private var busy = false

    private static let secretKey = "paired-secret"
    private static let macKey = "paired-mac"

    init() {
        secret = Keychain.get(Self.secretKey)
        macName = Keychain.get(Self.macKey)
    }

    var isPaired: Bool { secret != nil }

    /// Handles `textwrapped://pair?secret=…&mac=…` from the Mac's QR code.
    @discardableResult
    func pair(with url: URL) -> Bool {
        guard url.scheme == "textwrapped", url.host == "pair",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let secret = items.first(where: { $0.name == "secret" })?.value, secret.count >= 16 else { return false }
        let mac = items.first(where: { $0.name == "mac" })?.value
        Keychain.set(secret, for: Self.secretKey)
        Keychain.set(mac, for: Self.macKey)
        self.secret = secret
        macName = mac
        disconnect()
        connect()
        return true
    }

    func forget() {
        disconnect()
        Keychain.set(nil, for: Self.secretKey)
        Keychain.set(nil, for: Self.macKey)
        secret = nil
        macName = nil
        threads = []
        state = .unpaired
    }

    /// Starts looking for the Mac if paired and not already connected.
    func connect() {
        guard let secret else { state = .unpaired; return }
        guard connection == nil, browser == nil else { return }
        state = .searching
        let params = NWParameters()
        params.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: Remote.serviceType, domain: nil), using: params)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in self?.found(results, secret: secret) }
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed = state { Task { @MainActor in self?.retrySoon("Couldn't search the local network.") } }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    private func found(_ results: Set<NWBrowser.Result>, secret: String) {
        guard connection == nil else { return }
        let named: (NWBrowser.Result) -> String? = { if case .service(let name, _, _, _) = $0.endpoint { name } else { nil } }
        guard let result = results.first(where: { named($0) == macName }) ?? results.first else { return }
        browser?.cancel()
        browser = nil
        if let name = named(result) { macName = name }

        let connection = NWConnection(to: result.endpoint, using: Remote.parameters(secret: secret))
        connection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self, self.connection === connection else { return }
                switch state {
                case .ready:
                    self.state = .connected
                    await self.refreshThreads()
                case .failed(let error):
                    if case .tls = error {
                        self.disconnect()
                        self.state = .failed("This iPhone's pairing doesn't match \(self.macName ?? "the Mac") anymore. Pair again from the Mac.")
                    } else {
                        self.retrySoon("Lost the connection to \(self.macName ?? "your Mac").")
                    }
                case .waiting(let error):
                    if case .tls = error {
                        self.disconnect()
                        self.state = .failed("This iPhone's pairing doesn't match \(self.macName ?? "the Mac") anymore. Pair again from the Mac.")
                    } else {
                        self.retrySoon("Waiting for \(self.macName ?? "your Mac") on Wi-Fi.")
                    }
                default:
                    break
                }
            }
        }
        connection.start(queue: .main)
        self.connection = connection
    }

    private func disconnect() {
        browser?.cancel()
        browser = nil
        connection?.cancel()
        connection = nil
    }

    private func retrySoon(_ message: String) {
        disconnect()
        state = .failed(message)
        Task {
            try? await Task.sleep(for: .seconds(4))
            if case .failed = state, secret != nil { connect() }
        }
    }

    func refreshThreads() async {
        threadsError = nil
        do {
            if case .threads(let list) = try await send(.listThreads, progress: { _ in }) { threads = list }
        } catch {
            threadsError = error.localizedDescription
        }
    }

    /// Asks the Mac to build a wrap; returns the `.textwrap` file's bytes.
    func wrap(_ id: String, progress: @escaping (String) -> Void) async throws -> Data {
        guard case .wrap(let data) = try await send(.wrap(id: id), progress: progress) else { throw RemoteError.unexpected }
        return data
    }

    /// Asks the Mac to build your year across every thread.
    func yearInText(_ year: Int, progress: @escaping (String) -> Void) async throws -> YearInText {
        guard case .year(let data) = try await send(.yearInText(year: year), progress: progress) else { throw RemoteError.unexpected }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(YearInText.self, from: data)
    }

    /// Years the Mac's threads cover, newest first.
    var years: [Int] {
        let cal = Calendar.current
        let lo = threads.compactMap(\.firstDate).map { cal.component(.year, from: $0) }.min()
        let hi = threads.compactMap(\.lastDate).map { cal.component(.year, from: $0) }.max()
        guard let lo, let hi else { return [cal.component(.year, from: Date())] }
        return Array((lo...hi).reversed())
    }

    private func send(_ request: RemoteRequest, progress: @escaping (String) -> Void) async throws -> RemoteResponse {
        guard let connection, state == .connected else { throw RemoteError.notConnected(macName) }
        while busy { try await Task.sleep(for: .milliseconds(100)) }
        busy = true
        defer { busy = false }
        RemoteFraming.send(request, on: connection)
        while true {
            let response: RemoteResponse = try await withCheckedThrowingContinuation { cont in
                RemoteFraming.receive(RemoteResponse.self, on: connection) { cont.resume(with: $0) }
            }
            switch response {
            case .progress(let message): progress(message)
            case .failure(let message): throw RemoteError.mac(message)
            default: return response
            }
        }
    }
}

enum RemoteError: LocalizedError {
    case notConnected(String?)
    case mac(String)
    case unexpected

    var errorDescription: String? {
        switch self {
        case .notConnected(let name): "Not connected to \(name ?? "your Mac"). Make sure Text Wrapped is open on it and you're on the same Wi-Fi."
        case .mac(let message): message
        case .unexpected: "The Mac sent something unexpected. Update Text Wrapped on both devices."
        }
    }
}
#endif
