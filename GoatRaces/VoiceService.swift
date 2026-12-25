import CryptoKit
import Foundation
import Security

/// The voice service's API key. Kept in the Apple TV's keychain: it is typed on the TV, never
/// leaves it except to the voice service itself, and is not part of the settings a phone can read
/// or the profile file staff can download.
enum VoiceKey {
    private static let service = "goatraces.voice"
    private static let account = "elevenlabs"

    static var isSet: Bool { read() != nil }

    static func read() -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        return key
    }

    /// Stores the key, or removes it when given nothing. Returns what was kept.
    @discardableResult
    static func store(_ typed: String) -> String? {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard let key = clean(typed) else { return nil }
        var item = base
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess ? key : nil
    }

    /// A key is one run of printable characters; anything else was a slip of the remote.
    static func clean(_ typed: String) -> String? {
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (8...200).contains(key.count), key.unicodeScalars.allSatisfy({ $0.isASCII && $0.value > 32 && $0.value < 127 }) else { return nil }
        return key
    }

    /// Enough of the key to recognise it by, for the Back Office.
    static func hint(_ key: String) -> String {
        "••••" + key.suffix(4)
    }
}

/// One of the voices the account can use.
struct ServiceVoice: Identifiable, Equatable {
    let id: String
    let name: String
    /// What the service says about it: accent, age, what it suits.
    let about: String
    /// One of the service's own stock voices, which every plan can use.
    var premade = false
}

/// A voice in the service's public library, which anyone can add to their account.
struct LibraryVoice: Identifiable, Equatable {
    let id: String
    /// Whose voice it is: needed to add it.
    let owner: String
    let name: String
    /// Accent, age, what it suits, and the owner's description.
    let about: String
    /// A recording of the voice, to hear before adding it.
    let preview: URL?
    /// Already on this account.
    let added: Bool
}

enum VoiceError: Error, Equatable {
    case noKey, badKey, outOfCredit, needsPlan, busy, noVoice, refused(String), offline

    var message: String {
        switch self {
        case .noKey: return "No API key yet. Type it in below."
        case .badKey: return "ElevenLabs did not accept that key."
        case .outOfCredit: return "The ElevenLabs account is out of credit."
        case .needsPlan: return "That voice is from ElevenLabs' voice library, which a free ElevenLabs account can't use from an app. Move the account to a paid plan, or choose one of its own voices."
        case .busy: return "ElevenLabs is busy. Try again in a moment."
        case .noVoice: return "That voice is not on this ElevenLabs account. Choose another."
        case .refused(let why): return "ElevenLabs said: \(why)"
        case .offline: return "Couldn't reach ElevenLabs. Is this Apple TV online?"
        }
    }
}

/// Talks to ElevenLabs: lists the account's voices and turns a line into speech.
struct ElevenLabs {
    static let host = "https://api.elevenlabs.io"
    /// Tried in order: the expressive low-latency model first, then the older fast one for
    /// accounts that cannot use it.
    static let models = ["eleven_v4_turbo", "eleven_flash_v2_5"]

    /// How the caller should sound: a wide emotional range, plenty of style, and as quick as the
    /// energy setting asks for.
    /// Both are pushed further the later in the race the line comes.
    static func delivery(_ energy: RaceCallSettings.Energy, drama: RaceCallLine.Drama = .settled, excitement: Double? = nil) -> [String: Any] {
        let lift = Double(level(excitement, drama))
        return ["stability": max(0.1, energy.stability + 0.07 - 0.05 * lift), "similarity_boost": 0.75,
                "style": min(1, energy.style - 0.12 + 0.055 * lift), "use_speaker_boost": true, "speed": energy.speed]
    }

    /// The build in five steps, 0 to 4. A recording is made (and kept) for a step, not for an
    /// exact moment, so a line that comes up race after race is still only paid for once a step.
    static func level(_ excitement: Double?, _ drama: RaceCallLine.Drama) -> Int {
        Int((min(max(excitement ?? RaceCallLine.usual(drama), 0), 1) * 4).rounded())
    }

    /// The newer models act on a direction in square brackets; the older ones would read it out.
    static func takesDirection(_ model: String) -> Bool {
        model.hasPrefix("eleven_v4") || model.hasPrefix("eleven_v3")
    }

    /// What is sent to be spoken: the line, with a direction for the models that take one.
    /// At the very top of the build the line is also sent in capitals, which those models read
    /// as more force still.
    static func script(_ text: String, model: String, energy: RaceCallSettings.Energy, drama: RaceCallLine.Drama, excitement: Double? = nil) -> String {
        let text = RaceCallScript.cadence(text, drama: drama)
        guard takesDirection(model) else { return text }
        let shouted = energy.shouts(drama)
        return (shouted ? "[shouting] " : "[excited] ") + (shouted && level(excitement, drama) == 4 ? text.uppercased() : text)
    }

    /// What tells one recording of a line from another made with a different delivery.
    static func style(_ energy: RaceCallSettings.Energy, drama: RaceCallLine.Drama, excitement: Double? = nil) -> String {
        // The full stop marks recordings made with the falling last word, so older ones are not played.
        energy.rawValue + "\(level(excitement, drama))" + (energy.shouts(drama) ? "!" : "") + "."
    }

    let key: String
    var session: URLSession = .shared

    func voices() async throws -> [ServiceVoice] {
        var request = URLRequest(url: URL(string: Self.host + "/v2/voices?page_size=100")!)
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        let data = try await send(request)
        return Self.voices(from: data)
    }

    static func voices(from data: Data) -> [ServiceVoice] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["voices"] as? [[String: Any]] else { return [] }
        return list.compactMap { entry in
            guard let id = entry["voice_id"] as? String, let name = entry["name"] as? String else { return nil }
            let labels = (entry["labels"] as? [String: Any] ?? [:]).values.compactMap { $0 as? String }.sorted()
            let about = ([entry["description"] as? String ?? ""] + labels).filter { !$0.isEmpty }.joined(separator: ", ")
            return ServiceVoice(id: id, name: name, about: about, premade: entry["category"] as? String == "premade")
        }
    }

    // MARK: Which voice

    /// The voice a venue starts with: David, a booming arena announcer from the public library.
    static let houseVoice = LibraryVoice(id: "DduhIyyKkOosbP8VefhP", owner: houseVoiceOwner, name: "David - Sports Arena Announcer",
                                         about: "", preview: nil, added: false)
    static let houseVoiceOwner = "fd99b11504e8c1aac6e847ea61616cd450db4e2b1b8aaa196c35d58c85fd9f28"

    /// The house voice, if it is already on the account.
    static func houseVoice(among voices: [ServiceVoice]) -> ServiceVoice? {
        voices.first { $0.id == houseVoice.id } ?? voices.first { $0.name == houseVoice.name }
    }

    /// Who calls when the chosen voice is one this account's plan cannot use: the most
    /// caller-like of the service's stock voices, which every plan can.
    static func standIn(among voices: [ServiceVoice], for refused: String) -> ServiceVoice? {
        bestCaller(among: voices.filter { $0.premade && $0.id != refused })
    }

    /// The voice for a venue that has not chosen one: the house voice, added to the account from
    /// the library if it is not there yet; failing that, the most caller-like voice it has.
    func startingVoice() async -> ServiceVoice? {
        let found = (try? await voices()) ?? []
        if let house = Self.houseVoice(among: found) { return house }
        if let id = try? await add(Self.houseVoice) { return ServiceVoice(id: id, name: Self.houseVoice.name, about: "") }
        return Self.bestCaller(among: found)
    }

    /// How much a voice sounds like a race caller, going by its name and how the service describes
    /// it. Narrators and soothing voices score below nothing: they are the ones that sound slow.
    static func callerScore(_ description: String) -> Int {
        let wanted: [(word: String, points: Int)] = [
            ("announcer", 6), ("commentator", 6), ("commentary", 6), ("sportscaster", 6), ("sports", 5), ("sport", 5),
            ("racing", 5), ("broadcaster", 4), ("hype", 4), ("hyped", 4), ("energetic", 3), ("intense", 3),
            ("excited", 3), ("exciting", 3), ("enthusiastic", 3), ("dynamic", 3), ("fast", 3), ("lively", 2),
            ("upbeat", 2), ("booming", 2), ("loud", 2), ("stadium", 2), ("radio", 2), ("news", 2), ("confident", 2),
            ("deep", 1), ("american", 1), ("male", 1),
            ("steady", -2), ("calm", -3), ("soothing", -3), ("gentle", -3), ("soft", -3), ("slow", -3), ("relaxed", -3),
            ("meditation", -3), ("asmr", -3), ("audiobook", -2), ("narration", -1), ("narrator", -1),
        ]
        // Whole words only: "female" is not "male".
        let words = Set(description.lowercased().split { !$0.isLetter }.map(String.init))
        return wanted.reduce(0) { $0 + (words.contains($1.word) ? $1.points : 0) }
    }

    /// The most caller-like first; voices that score the same stay in the order they came.
    static func callersFirst<Voice>(_ voices: [Voice], describedBy words: (Voice) -> String) -> [Voice] {
        voices.enumerated().map { (score: callerScore(words($0.element)), offset: $0.offset, voice: $0.element) }
            .sorted { ($0.score, -$0.offset) > ($1.score, -$1.offset) }.map(\.voice)
    }

    static func bestCaller(among voices: [ServiceVoice]) -> ServiceVoice? {
        callersFirst(voices) { $0.name + " " + $0.about }.first
    }

    // MARK: The voice library

    /// Announcer voices from the service's public library, the most caller-like first.
    func library(search: String) async throws -> [LibraryVoice] {
        Self.libraryVoices(from: try await send(Self.libraryRequest(search: search, key: key)))
    }

    static func libraryRequest(search: String, key: String) -> URLRequest {
        var parts = URLComponents(string: host + "/v1/shared-voices")!
        parts.queryItems = [URLQueryItem(name: "page_size", value: "40"), URLQueryItem(name: "language", value: "en"),
                            URLQueryItem(name: "sort", value: "usage_character_count_1y"),
                            URLQueryItem(name: "search", value: String(search.prefix(60)))]
        var request = URLRequest(url: parts.url!)
        request.timeoutInterval = 20
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        return request
    }

    static func libraryVoices(from data: Data) -> [LibraryVoice] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["voices"] as? [[String: Any]] else { return [] }
        let found: [LibraryVoice] = list.compactMap { entry in
            guard let id = entry["voice_id"] as? String, let owner = entry["public_owner_id"] as? String,
                  let name = entry["name"] as? String, !id.isEmpty, !owner.isEmpty else { return nil }
            let tags = ["accent", "gender", "age", "descriptive", "use_case"]
                .compactMap { (entry[$0] as? String)?.replacingOccurrences(of: "_", with: " ") }.filter { !$0.isEmpty }
            let said = plain(entry["description"] as? String ?? "", limit: 160)
            let preview = (entry["preview_url"] as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
            return LibraryVoice(id: id, owner: owner, name: plain(name, limit: 60),
                                about: (tags + [said]).filter { !$0.isEmpty }.joined(separator: " · "),
                                preview: preview, added: entry["is_added_by_user"] as? Bool ?? false)
        }
        return callersFirst(found) { $0.name + " " + $0.about }
    }

    /// Adds a library voice to the account, and returns the id it has there.
    func add(_ voice: LibraryVoice) async throws -> String {
        let data = try await send(Self.addRequest(voice, key: key))
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = root["voice_id"] as? String, !id.isEmpty else { throw VoiceError.refused("no voice came back") }
        return id
    }

    static func addRequest(_ voice: LibraryVoice, key: String) -> URLRequest {
        let allowed = CharacterSet.alphanumerics
        let owner = voice.owner.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let id = voice.id.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        var request = URLRequest(url: URL(string: host + "/v1/voices/add/\(owner)/\(id)")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["new_name": voice.name])
        return request
    }

    /// A library voice's own recording. Fetched without the key: it is a public file.
    static func sample(of voice: LibraryVoice, session: URLSession = .shared) async throws -> Data {
        guard let url = voice.preview else { throw VoiceError.noVoice }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        guard let (data, response) = try? await session.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              !data.isEmpty else { throw VoiceError.offline }
        return data
    }

    // MARK: Speech

    /// One line, spoken, as MP3.
    func speech(_ text: String, voice: String, energy: RaceCallSettings.Energy = .hyped, drama: RaceCallLine.Drama = .settled,
                excitement: Double? = nil) async throws -> Data {
        var refusal = VoiceError.refused("no model accepted the request")
        for (index, model) in Self.models.enumerated() {
            do {
                return try await send(Self.speechRequest(text: text, voice: voice, model: model, key: key, energy: energy, drama: drama, excitement: excitement))
            } catch VoiceError.refused(let why) where index < Self.models.count - 1 {
                refusal = .refused(why)   // most likely this account cannot use that model: try the next
                #if DEBUG
                print("voice: \(model) refused the line (\(why)); trying the next model")
                #endif
            }
        }
        throw refusal
    }

    static func speechRequest(text: String, voice: String, model: String, key: String,
                              energy: RaceCallSettings.Energy = .hyped, drama: RaceCallLine.Drama = .settled, excitement: Double? = nil) -> URLRequest {
        var request = URLRequest(url: URL(string: host + "/v1/text-to-speech/\(voice)?output_format=mp3_44100_128")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "text": script(text, model: model, energy: energy, drama: drama, excitement: excitement), "model_id": model,
            "voice_settings": delivery(energy, drama: drama, excitement: excitement),
        ])
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw VoiceError.offline
        }
        guard let http = response as? HTTPURLResponse else { throw VoiceError.offline }
        if (200..<300).contains(http.statusCode) { return data }
        #if DEBUG
        print("voice: the service answered \(http.statusCode): \(Self.message(in: data))")
        #endif
        throw Self.error(status: http.statusCode, body: data)
    }

    /// The service's refusals, in the Back Office's words.
    static func error(status: Int, body: Data) -> VoiceError {
        let said = message(in: body)
        let lowered = said.lowercased()
        // A free account asking for a voice from the public library. It has credit; it has the wrong plan.
        if lowered.contains("library voice") || lowered.contains("free users") || (lowered.contains("upgrade") && lowered.contains("voice")) {
            return .needsPlan
        }
        if lowered.contains("quota") || lowered.contains("credit") || status == 402 { return .outOfCredit }
        if lowered.contains("voice") && (status == 404 || lowered.contains("not found") || lowered.contains("does not exist")) { return .noVoice }
        switch status {
        // A key that is fine but not allowed to do this (no permission, wrong plan) says why.
        case 401, 403: return said.isEmpty || lowered.contains("invalid") ? .badKey : .refused(said)
        case 429, 500...599: return .busy
        default: return .refused(said.isEmpty ? "error \(status)" : said)
        }
    }

    /// Finds the sentence in an error body, whichever of the service's shapes it came in.
    static func message(in body: Data) -> String {
        guard let root = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return "" }
        var text = ""
        if let detail = root["detail"] as? [String: Any] {
            text = detail["message"] as? String ?? detail["status"] as? String ?? ""
        } else if let detail = root["detail"] as? [[String: Any]] {
            text = detail.first?["msg"] as? String ?? ""
        } else if let detail = root["detail"] as? String {
            text = detail
        } else if let message = root["message"] as? String {
            text = message
        }
        return plain(text, limit: 140)
    }

    /// Whatever the service sends goes on a TV screen: one short line, nothing but ordinary characters.
    static func plain(_ text: String, limit: Int) -> String {
        let kept = text.unicodeScalars.map { $0.value < 32 || $0.value == 127 ? " " : Character($0) }
        return String(String(kept).split(separator: " ").joined(separator: " ").prefix(limit))
    }
}

/// Lines already spoken by the voice service, kept so the same line is never paid for twice.
///
/// They live in the caches folder: the Apple TV may clear it when it is short of space, and then
/// the lines are simply fetched again.
final class VoiceClips {
    static let shared = VoiceClips()

    private let folder: URL
    private let defaults: UserDefaults
    private static let countKey = "voice.charactersVoiced"

    init(folder: URL? = nil, defaults: UserDefaults = .standard) {
        let base = folder ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("RaceCall", isDirectory: true)
        self.folder = base
        self.defaults = defaults
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    }

    /// How many characters have been sent to the voice service from this Apple TV, ever.
    var charactersVoiced: Int { defaults.integer(forKey: Self.countKey) }

    /// `style` is how the line was delivered: the same words at another energy are another recording.
    func file(for text: String, voice: String, style: String = "") -> URL {
        let digest = SHA256.hash(data: Data((voice + "\n" + style + "\n" + text).utf8))
        return folder.appendingPathComponent(digest.prefix(16).map { String(format: "%02x", $0) }.joined() + ".mp3")
    }

    func cached(_ text: String, voice: String, style: String = "") -> Data? {
        try? Data(contentsOf: file(for: text, voice: voice, style: style))
    }

    func keep(_ audio: Data, for text: String, voice: String, style: String = "") {
        try? audio.write(to: file(for: text, voice: voice, style: style), options: .atomic)
        defaults.set(charactersVoiced + text.count, forKey: Self.countKey)
    }

    func removeAll() {
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: file)
        }
    }

    var count: Int {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).count
    }
}
