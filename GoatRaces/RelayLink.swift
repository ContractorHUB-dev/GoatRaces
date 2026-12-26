import CryptoKit
import Foundation
import Observation
import Security

// The way out of the building.
//
// The Apple TV serves its pages on the local network (`SettingsServer`). Where guests' phones are
// on a different network from the TV, that is no use to them, so the TV can also keep one
// connection open to a relay on the internet (the Worker in `relay/`). Phones go to the relay's
// address; the relay passes each request down this connection and the answer back up it. The
// answers are made by the same `SettingsAPI` as on the local network, told the caller is outside.

/// The public address staff typed, tidied: a host name, reached over HTTPS.
struct RelayAddress: Equatable {
    let host: String
    /// False only for a relay on this machine, for development: plain HTTP to a loopback address.
    let secure: Bool

    /// What goes in the QR codes, e.g. "https://goats.example.com".
    var base: String { "\(secure ? "https" : "http")://\(host)" }
    /// Where this Apple TV connects.
    var socket: URL? { URL(string: "\(secure ? "wss" : "ws")://\(host)/_tv") }

    static let maxLength = 100

    /// Reads "goats.example.com", "https://goats.example.com/" and the like. Nil if it isn't an address.
    init?(_ typed: String) {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var plain = false
        if text.hasPrefix("https://") { text.removeFirst(8) } else if text.hasPrefix("http://") { text.removeFirst(7); plain = true }
        if let slash = text.firstIndex(of: "/") { text = String(text[..<slash]) }
        guard !text.isEmpty, text.count <= Self.maxLength,
              text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-:".contains($0)) }) else { return nil }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, let name = parts.first, !name.isEmpty, !name.hasPrefix("."), !name.hasSuffix("."),
              !name.hasPrefix("-"), !name.contains("..") else { return nil }
        if parts.count == 2 { guard let port = Int(parts[1]), (1...65535).contains(port) else { return nil } }
        let loopback = name == "localhost" || name == "127.0.0.1"
        // Everything but a relay on this machine goes over TLS, whatever was typed in front of it.
        guard loopback || name.contains(".") else { return nil }
        host = text
        secure = !(loopback && (plain || parts.count == 2))
    }
}

/// This Apple TV's own key for the relay: made here once, kept in the keychain, never shown.
/// The relay remembers a fingerprint of the first key to reach an address and lets no other in.
enum RelayKey {
    private static let service = "goatraces.relay"
    private static let account = "tv"
    private static var cached: String?

    static func current() -> String {
        if let cached { return cached }
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data,
           let key = String(data: data, encoding: .utf8), key.count == 64 {
            cached = key
            return key
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess {
            var rng = SystemRandomNumberGenerator()
            bytes = bytes.map { _ in UInt8.random(in: 0...255, using: &rng) }
        }
        let key = bytes.map { String(format: "%02x", $0) }.joined()
        var item = base
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemDelete(base as CFDictionary)
        SecItemAdd(item as CFDictionary, nil)   // if the keychain refuses, the key lasts until the app closes
        cached = key
        return key
    }

    /// What staff passes are signed with: tied to this Apple TV, and not the relay key itself.
    static func passSecret() -> SymmetricKey {
        SymmetricKey(data: Data(SHA256.hash(data: Data("staff-pass:\(current())".utf8))))
    }
}

/// One request as the relay hands it down, and the answer as it goes back up. Bodies are base64.
enum RelayExchange {
    private struct Down: Decodable {
        let id: String
        let method: String
        let path: String
        let headers: [String: String]?
        let client: String?
        let body: String?
    }
    private struct Up: Encodable {
        let id: String
        let status: Int
        let contentType: String
        let headers: [[String]]
        let body: String
    }

    struct Asked: Equatable {
        let id: String
        let request: HTTPRequest
        /// The phone's address on the internet, as the relay saw it.
        let client: String
    }

    private static let methods: Set<String> = ["GET", "POST", "PUT", "PATCH"]
    private static let headers: Set<String> = ["host", "x-player", "x-access-code", "content-type"]

    /// Reads a frame from the relay. Nil for anything that isn't a request this app would take.
    static func request(from text: String) -> Asked? {
        guard let down = try? JSONDecoder().decode(Down.self, from: Data(text.utf8)),
              (1...64).contains(down.id.count), methods.contains(down.method),
              down.path.hasPrefix("/"), down.path.count <= 2048, !down.path.contains("?") else { return nil }
        var body = Data()
        if let encoded = down.body, !encoded.isEmpty {
            guard encoded.count <= HTTPRequest.maxBody * 4 / 3 + 4, let decoded = Data(base64Encoded: encoded),
                  decoded.count <= HTTPRequest.maxBody else { return nil }
            body = decoded
        }
        var kept: [String: String] = [:]
        for (name, value) in down.headers ?? [:] where headers.contains(name.lowercased()) && value.count <= 256 {
            kept[name.lowercased()] = value
        }
        let client = (down.client ?? "").filter { $0.isASCII && ($0.isLetter || $0.isNumber || ".:".contains($0)) }
        return Asked(id: down.id, request: HTTPRequest(method: down.method, path: down.path, headers: kept, body: body),
                     client: client.isEmpty || client.count > 64 ? "outside" : client)
    }

    /// The answer, as a frame for the relay.
    static func reply(to id: String, with response: HTTPResponse) -> String {
        let up = Up(id: id, status: response.status, contentType: response.contentType,
                    headers: response.extraHeaders.map { [$0.0, $0.1] }, body: response.body.base64EncodedString())
        return (try? JSONEncoder().encode(up)).map { String(decoding: $0, as: UTF8.self) } ?? #"{"id":"\#(id)","status":500}"#
    }
}

/// The connection to the relay: opened when there is a public address, reopened when it drops.
/// Main thread only, like the server it answers for.
@Observable
final class RelayLink {
    enum Status: Equatable {
        case off
        case connecting
        case online
        /// Not connected, and why; it keeps trying.
        case trying(String)
    }

    private(set) var status: Status = .off
    private(set) var address: RelayAddress?

    @ObservationIgnored private let answer: (HTTPRequest, String) -> HTTPResponse
    @ObservationIgnored private let session: URLSession
    @ObservationIgnored private var task: URLSessionWebSocketTask?
    /// Counts connections, so a late callback from an old one is ignored.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var heard = Date()
    @ObservationIgnored private var pulse: Timer?
    @ObservationIgnored private var retry: Timer?

    private static let beat: TimeInterval = 20
    private static let silence: TimeInterval = 50

    init(answer: @escaping (HTTPRequest, String) -> HTTPResponse) {
        self.answer = answer
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    /// Connects to `address`, or disconnects when given nil. Safe to call as often as you like.
    func connect(to address: RelayAddress?) {
        // Nothing to do if it is already up, or already waiting to try again. A connection that has
        // been silent for two beats (the app was in the background, say) is not trusted: start over.
        if address == self.address,
           address == nil || retry != nil || (task != nil && Date().timeIntervalSince(heard) < Self.beat * 2) { return }
        close()
        self.address = address
        guard address != nil else {
            status = .off
            return
        }
        failures = 0
        open()
    }

    private func close() {
        generation += 1
        retry?.invalidate(); retry = nil
        pulse?.invalidate(); pulse = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    private func open() {
        guard let address, let url = address.socket else { return }
        generation += 1
        let mine = generation
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("Bearer \(RelayKey.current())", forHTTPHeaderField: "Authorization")
        let task = session.webSocketTask(with: request)
        task.maximumMessageSize = 2 * 1024 * 1024
        self.task = task
        if status != .online, failures == 0 { status = .connecting }
        heard = Date()
        task.resume()
        listen(to: task, mine)
        // The relay answers a ping itself, so the first pong says this TV is in.
        send("ping", on: task, mine)
        pulse?.invalidate()
        pulse = Timer.scheduledTimer(withTimeInterval: Self.beat, repeats: true) { [weak self] _ in
            guard let self, self.generation == mine else { return }
            if Date().timeIntervalSince(self.heard) > Self.silence {
                self.dropped(task, mine)
            } else {
                self.send("ping", on: task, mine)
            }
        }
    }

    private func send(_ text: String, on task: URLSessionWebSocketTask, _ mine: Int) {
        task.send(.string(text)) { [weak self] error in
            guard error != nil else { return }
            DispatchQueue.main.async { self?.dropped(task, mine) }
        }
    }

    private func listen(to task: URLSessionWebSocketTask, _ mine: Int) {
        task.receive { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.generation == mine else { return }
                switch result {
                case .failure:
                    self.dropped(task, mine)
                case .success(let message):
                    self.heard = Date()
                    self.failures = 0
                    self.status = .online
                    if case .string(let text) = message, text != "pong", let asked = RelayExchange.request(from: text) {
                        self.send(RelayExchange.reply(to: asked.id, with: self.answer(asked.request, asked.client)), on: task, mine)
                    }
                    self.listen(to: task, mine)
                }
            }
        }
    }

    /// The connection has gone, or never came up: say why as best we can, and try again shortly.
    private func dropped(_ task: URLSessionWebSocketTask, _ mine: Int) {
        guard generation == mine else { return }
        let refusal = (task.response as? HTTPURLResponse)?.statusCode
        close()
        failures += 1
        var wait = min(30, pow(2, Double(min(failures, 5))))
        switch refusal {
        case 403:
            status = .trying("That address belongs to another Apple TV.")
            wait = 60
        case .some(let code) where code != 101:
            status = .trying("That address isn't a Goat Races relay.")
            wait = 60
        default:
            status = .trying("Can't reach it. Trying again.")
        }
        retry = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.retry = nil
            self.open()
        }
    }
}
