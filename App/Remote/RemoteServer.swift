#if os(macOS)
import Foundation
import Network
import Observation

/// Runs on the Mac: advertises over Bonjour and answers a paired iPhone's requests.
@MainActor
@Observable
final class RemoteServer {
    private(set) var secret: String
    let macName: String
    private(set) var connectedDevices = 0
    /// Set after many failed handshakes (someone guessing); the server stops until relaunch.
    private(set) var lockedOut = false

    private weak var model: AppModel?
    private var listener: NWListener?
    private var ready = Set<ObjectIdentifier>()
    private var failedHandshakes = 0

    private static let secretKey = "pairing-secret"

    init() {
        // Only write a secret when none exists, so a launch never silently unpairs the iPhone.
        let existing = Keychain.get(Self.secretKey)
        let saved = existing ?? Remote.newSecret()
        if existing == nil { Keychain.set(saved, for: Self.secretKey) }
        secret = saved
        macName = Host.current().localizedName ?? "Mac"
    }

    var pairingURL: URL { Remote.pairingURL(secret: secret, macName: macName) }

    func start(model: AppModel) {
        self.model = model
        listen()
        #if DEBUG
        NSLog("Pairing URL: %@", pairingURL.absoluteString)
        #endif
    }

    /// Makes a new secret; previously paired iPhones have to scan again.
    func resetPairing() {
        secret = Remote.newSecret()
        Keychain.set(secret, for: Self.secretKey)
        failedHandshakes = 0
        lockedOut = false
        listen()
    }

    private func listen() {
        listener?.cancel()
        guard !lockedOut, let listener = try? NWListener(using: Remote.parameters(secret: secret)) else { return }
        listener.service = NWListener.Service(name: macName, type: Remote.serviceType)
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in self?.accept(connection) }
        }
        #if DEBUG
        listener.serviceRegistrationUpdateHandler = { change in NSLog("Remote service: %@", String(describing: change)) }
        #endif
        listener.stateUpdateHandler = { [weak self] state in
            #if DEBUG
            NSLog("Remote listener: %@", String(describing: state))
            #endif
            if case .failed = state { Task { @MainActor in try? await Task.sleep(for: .seconds(5)); self?.listen() } }
        }
        listener.start(queue: .main)
        self.listener = listener
    }

    private func accept(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        connection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self else { return }
                switch state {
                case .ready:
                    self.ready.insert(id)
                    self.connectedDevices = self.ready.count
                    self.serve(connection)
                case .failed(let error), .waiting(let error):
                    if case .tls = error { self.handshakeFailed() }
                    connection.cancel()
                case .cancelled:
                    self.ready.remove(id)
                    self.connectedDevices = self.ready.count
                default:
                    break
                }
            }
        }
        connection.start(queue: .main)
    }

    private func handshakeFailed() {
        failedHandshakes += 1
        if failedHandshakes >= 20 {
            lockedOut = true
            listener?.cancel()
        }
    }

    private func serve(_ connection: NWConnection) {
        RemoteFraming.receive(RemoteRequest.self, on: connection) { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .failure:
                    connection.cancel()
                case .success(let request):
                    await self.handle(request, on: connection)
                    self.serve(connection)
                }
            }
        }
    }

    private func handle(_ request: RemoteRequest, on connection: NWConnection) async {
        guard let model else { return }
        guard model.phase == .ready else {
            let message = switch model.phase {
            case .needsAccess: "Text Wrapped on \(macName) needs Full Disk Access. Open it on the Mac to finish setup."
            case .loading: "\(macName) is still reading Messages. Try again in a moment."
            default: "Text Wrapped on \(macName) couldn't read Messages. Open it on the Mac to see why."
            }
            RemoteFraming.send(RemoteResponse.failure(message), on: connection)
            return
        }

        switch request {
        case .listThreads:
            var threads: [RemoteThread] = []
            for c in model.conversations where c.messageCount >= 10 {
                let avatars = await model.threadAvatars(for: c)
                threads.append(RemoteThread(id: c.id, title: c.title, messageCount: c.messageCount,
                                            firstDate: c.firstDate, lastDate: c.lastDate, isGroup: c.isGroup,
                                            avatars: avatars.isEmpty ? nil : avatars))
            }
            RemoteFraming.send(RemoteResponse.threads(threads), on: connection)
        case .yearInText(let year):
            RemoteFraming.send(RemoteResponse.progress("Reading every thread from \(year)…"), on: connection)
            do {
                let result = try await model.yearInText(year)
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                RemoteFraming.send(RemoteResponse.year(try encoder.encode(result)), on: connection)
            } catch {
                RemoteFraming.send(RemoteResponse.failure(error.localizedDescription), on: connection)
            }
        case .wrap(let id):
            let conversation = model.conversations.first { $0.id == id } ?? (id == DemoThread.conversation.id ? DemoThread.conversation : nil)
            guard let conversation else {
                RemoteFraming.send(RemoteResponse.failure("That thread isn't on \(macName) anymore."), on: connection)
                return
            }
            RemoteFraming.send(RemoteResponse.progress(conversation.messageCount > 0 ? "Reading \(conversation.messageCount.formatted()) messages…" : "Reading messages…"), on: connection)
            do {
                let stats = try await model.wrapped(for: conversation)
                RemoteFraming.send(RemoteResponse.progress("Packing photos…"), on: connection)
                let url = try await model.makeWrapFile(stats)
                let data = try Data(contentsOf: url)
                try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
                RemoteFraming.send(RemoteResponse.wrap(data), on: connection)
            } catch {
                RemoteFraming.send(RemoteResponse.failure(error.localizedDescription), on: connection)
            }
        }
    }
}
#endif
