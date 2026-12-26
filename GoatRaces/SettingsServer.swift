import CoreImage.CIFilterBuiltins
import CryptoKit
import Foundation
import Network
import Observation
import UIKit

// The Back Office as a web page and a JSON API, served by the app itself on the local network.
//
// For everyone in the room (no code needed):
//   GET   /               the page the Ready screen's QR code opens: pick a goat, collect a coupon
//   GET   /api/game       the race as that phone should see it (send the phone's id as `X-Player`)
//   POST  /api/pick       { "round": 12, "number": 3 }
//   POST  /api/coupon/redeem   { "code": "K7WQ2M" } a winner using up their own coupon, on their own phone
//
// For staff (every call needs a six-digit code shown on the TV, as an `X-Access-Code` header).
// There are two codes. The admin code opens everything below. The bartender code opens only the
// calls marked (b): running the night, not running the place.
//   GET   /api/night          (b) { "role": "admin" | "bartender", ...the next race's settings and their choices }
//   PATCH /api/night          (b) any of { "goats", "raceSeconds", "pickMinutes", "prize", "heckling", "showDice", "byPicks", "tightRace", "entry", "pickKind", "lesserPrizes" }, or { "newEntryCode": true }
//   GET   /office                 the Back Office form (asks for the code, then talks to the API)
//   GET   /api/settings           { "settings": {...}, "catalog": {...} }
//   PUT   /api/settings           replace the settings with the JSON body
//   PATCH /api/settings           change only the top-level keys in the JSON body
//   GET   /coupon/K7WQ2M.png      (no code needed) the QR code a winner's phone shows: it says /r/K7WQ2M at this address
//   GET   /r/K7WQ2M               the staff page, opened on that coupon
//   GET   /api/coupons        (b) coupons still to be redeemed
//   POST  /api/coupons/redeem (b) { "code": "K7WQ2M" }
//   GET   /api/race           (b) the race on the TV now: where it is, who is running, how many picks
//   POST  /api/race           (b) { "action": "start" | "ready" } or { "action": "fix", "goat": "Name" | null }
//                                 start: calls the race to the post; once it is called, sends them off now
//
// It is plain HTTP on the local network: fine for goat names, not for anything that matters.
//
// Where guests can't join that network, the same pages and calls are also reached through a
// public address: a relay on the internet that this Apple TV connects out to (`RelayLink`, and
// the Worker in `relay/`). Requests from there are answered here too, marked as from outside:
// staff codes are throttled harder, how much of the staff side works is a setting, and the
// one-pick-per-address rule is not applied, because a whole bar shares one address.

struct HTTPRequest: Equatable {
    var method: String
    var path: String                 // without the query string
    var headers: [String: String]    // names in lower case
    var body: Data

    enum Parsed: Equatable {
        case incomplete, invalid, tooLarge
        case complete(HTTPRequest)
    }

    static let maxHeader = 16 * 1024
    static let maxBody = 512 * 1024   // the whole cast with every line is a few tens of kilobytes

    /// Reads one request from the bytes received so far.
    static func parse(_ data: Data) -> Parsed {
        guard let split = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > maxHeader ? .invalid : .incomplete
        }
        guard split.lowerBound - data.startIndex <= maxHeader,
              let head = String(data: data[data.startIndex..<split.lowerBound], encoding: .utf8) else { return .invalid }
        var lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count == 3, requestLine[2].hasPrefix("HTTP/1.") else { return .invalid }

        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { return .invalid }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        guard headers["transfer-encoding"] == nil else { return .invalid }
        var length = 0
        if let declared = headers["content-length"] {
            guard let value = Int(declared), value >= 0 else { return .invalid }
            length = value
        }
        guard length <= maxBody else { return .tooLarge }
        let bodyStart = split.upperBound
        guard data.endIndex - bodyStart >= length else { return .incomplete }

        let path = requestLine[1].split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? "/"
        return .complete(HTTPRequest(method: requestLine[0].uppercased(), path: path, headers: headers,
                                     body: Data(data[bodyStart..<bodyStart + length])))
    }
}

struct HTTPResponse {
    var status: Int
    var contentType: String
    var body: Data
    var extraHeaders: [(String, String)] = []

    static func json<T: Encodable>(_ value: T, status: Int = 200) -> HTTPResponse {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return HTTPResponse(status: status, contentType: "application/json; charset=utf-8",
                            body: (try? encoder.encode(value)) ?? Data("{}".utf8))
    }

    static func error(_ status: Int, _ message: String) -> HTTPResponse {
        json(["error": message], status: status)
    }

    static func html(_ text: String) -> HTTPResponse {
        HTTPResponse(status: 200, contentType: "text/html; charset=utf-8", body: Data(text.utf8), extraHeaders: [
            ("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; img-src 'self' blob:; base-uri 'none'; form-action 'none'"),
            ("X-Frame-Options", "DENY"),
        ])
    }

    func serialized() -> Data {
        let reasons = [200: "OK", 400: "Bad Request", 401: "Unauthorized", 404: "Not Found", 405: "Method Not Allowed",
                       413: "Payload Too Large", 429: "Too Many Requests"]
        var head = "HTTP/1.1 \(status) \(reasons[status] ?? "Error")\r\n"
        let headers = [("Content-Type", contentType), ("Content-Length", "\(body.count)"), ("Connection", "close"),
                       ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff"), ("Referrer-Policy", "no-referrer")]
        for (name, value) in headers + extraHeaders {
            head += "\(name): \(value)\r\n"
        }
        return Data((head + "\r\n").utf8) + body
    }
}

/// Slows down anyone guessing the access code: five wrong codes a minute per device, forty in all.
struct AttemptLimiter {
    static let window: TimeInterval = 60
    static let perClient = 5
    static let overall = 40

    var perClient: Int
    var overall: Int
    var window: TimeInterval
    private var failures: [(client: String, at: Date)] = []

    // Written out: older compilers (the one on GitHub's Macs) hide the one Swift would make,
    // because of the private property above.
    init(perClient: Int = AttemptLimiter.perClient, overall: Int = AttemptLimiter.overall, window: TimeInterval = AttemptLimiter.window) {
        self.perClient = perClient
        self.overall = overall
        self.window = window
    }

    mutating func isLocked(_ client: String, now: Date) -> Bool {
        failures.removeAll { now.timeIntervalSince($0.at) > window }
        return failures.count >= overall || failures.filter { $0.client == client }.count >= perClient
    }

    mutating func recordFailure(_ client: String, now: Date) {
        failures.append((client, now))
    }
}

/// What each request gets back. Main thread only: it reads and writes the settings store.
final class SettingsAPI {
    private let store: SettingsStore
    private let room: PickRoom
    private let guests: GuestList
    private var limiter = AttemptLimiter()
    /// For sign-ups: plenty for a busy bar behind one address, not enough to fill the list by script.
    private var signupLimiter = AttemptLimiter(perClient: 30, overall: 300)
    /// For guests guessing the entry code. Looser than the staff one: a whole bar can sit behind
    /// one address, and honest typos happen.
    private var entryLimiter = AttemptLimiter(perClient: 10, overall: 400)
    /// For staff codes typed through the public address, where anyone on the internet can guess
    /// and a whole bar shares one address: ten wrong codes in twenty minutes shuts that door to
    /// codes (not to phones already in, which hold a pass). That is thirty guesses an hour at a
    /// one-in-a-million code.
    private var outsideLimiter = AttemptLimiter(perClient: 6, overall: 10, window: 20 * 60)
    private let makePassSecret: () -> SymmetricKey
    private lazy var passSecret = makePassSecret()

    /// True while answering a request that came through the public address (`RelayLink`): the
    /// caller may be anywhere, and its address is its network's, shared with everyone on it.
    private var outside = false
    /// A pass to hand the phone with this answer, because it has just typed a right code from outside.
    private var handOver: String?

    /// `guests` defaults to a list kept in memory only; the app passes the one saved on the device.
    /// `passSecret` signs the passes handed to staff phones outside; the app passes one that lasts.
    init(store: SettingsStore, room: PickRoom = .shared, guests: GuestList = GuestList(),
         passSecret: @escaping () -> SymmetricKey = { SymmetricKey(size: .bits256) }) {
        self.store = store
        self.room = room
        self.guests = guests
        makePassSecret = passSecret
    }

    /// `relayed` says the request came through the public address, not off the local network.
    func respond(to request: HTTPRequest, from client: String, relayed: Bool = false, now: Date = Date()) -> HTTPResponse {
        outside = relayed
        handOver = nil
        defer { outside = false; handOver = nil }
        var response = route(request, from: client, now: now)
        if let handOver, response.status < 400 { response.extraHeaders.append(("X-Staff-Pass", handOver)) }
        return response
    }

    private func route(_ request: HTTPRequest, from client: String, now: Date) -> HTTPResponse {
        switch request.path {
        case "/", "/index.html", "/play":
            guard request.method == "GET" else { return .error(405, "Use GET.") }
            return .html(PlayerWebPage.html)
        case "/api/game":
            guard request.method == "GET" else { return .error(405, "Use GET.") }
            return game(for: request.headers["x-player"], now: now)
        case "/api/pick":
            guard request.method == "POST" else { return .error(405, "Use POST.") }
            return pick(request, from: client, now: now)
        case "/api/coupon/redeem":
            guard request.method == "POST" else { return .error(405, "Use POST.") }
            return redeemOwn(request, now: now)
        case "/api/signup":
            guard request.method == "POST" else { return .error(405, "Use POST.") }
            return signUp(request, from: client, now: now)
        case "/api/signup/forget":
            guard request.method == "POST" else { return .error(405, "Use POST.") }
            guard let player = request.headers["x-player"], PickRoom.isValid(player: player) else { return .error(400, "Reload the page and try again.") }
            guests.forget(player: player)
            return game(for: player, now: now)
        case "/api/contacts":
            if let refusal = refuse(request, from: client, now: now) { return refusal }
            guard request.method == "GET" else { return .error(405, "Use GET.") }
            return contacts()
        case "/api/contacts.csv":
            if let refusal = refuse(request, from: client, now: now) { return refusal }
            guard request.method == "GET" else { return .error(405, "Use GET.") }
            // The byte-order mark is what makes a spreadsheet read accented names correctly.
            return HTTPResponse(status: 200, contentType: "text/csv; charset=utf-8", body: Data([0xEF, 0xBB, 0xBF]) + Data(guests.csv().utf8),
                                extraHeaders: [("Content-Disposition", "attachment; filename=\"sign-ups.csv\"")])
        case "/api/contacts/remove":
            if let refusal = refuse(request, from: client, now: now) { return refusal }
            guard request.method == "POST" else { return .error(405, "Use POST.") }
            struct Body: Decodable { let id: String }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error(400, "Send the sign-up's id.") }
            guard guests.remove(id: body.id) else { return .error(404, "Nobody on the list has that id.") }
            return contacts()
        case "/api/contacts/clear":
            if let refusal = refuse(request, from: client, now: now) { return refusal }
            guard request.method == "POST" else { return .error(405, "Use POST.") }
            guests.removeAll()
            return contacts()
        case "/logo.png":
            guard request.method == "GET" else { return .error(405, "Use GET.") }
            return HTTPResponse(status: 200, contentType: "image/png", body: VenueLogo.png(for: store.settings.venue))
        case "/office":
            guard request.method == "GET" else { return .error(405, "Use GET.") }
            return .html(SettingsWebPage.html)
        case "/api/logo":
            if let refusal = refuse(request, from: client, now: now) { return refusal }
            guard request.method == "PUT" || request.method == "POST" else { return .error(405, "Use PUT.") }
            guard VenueLogo.store(upload: request.body) else { return .error(400, "That isn't an image this app can use (PNG or JPEG, under 480 KB).") }
            var next = store.settings
            next.venue.logo = .uploaded
            next.venue.logoStamp += 1
            store.settings = next
            return current()
        case "/api/venue/new":
            if let refusal = refuse(request, from: client, now: now) { return refusal }
            guard request.method == "POST" else { return .error(405, "Use POST.") }
            struct Body: Decodable { let name: String }
            guard let body = try? JSONDecoder().decode(Body.self, from: request.body),
                  let name = RaceSettings.clip(body.name, to: Venue.maxNameLength) else { return .error(400, "Send the venue's name.") }
            store.settings = RaceSettings.newVenue(named: name)
            return current()
        case "/api/coupons":
            if let refusal = refuse(request, from: client, now: now, bartender: true) { return refusal }
            guard request.method == "GET" else { return .error(405, "Use GET.") }
            return .json(["coupons": room.unredeemed.map { StaffCoupon($0) }])
        case "/api/coupons/redeem":
            if let refusal = refuse(request, from: client, now: now, bartender: true) { return refusal }
            guard request.method == "POST" else { return .error(405, "Use POST.") }
            return redeem(request, now: now)
        case "/api/night":
            let role: Role
            switch staff(request, from: client, now: now) {
            case .failure(let refused): return refused.response
            case .success(let who): role = who
            }
            switch request.method {
            case "GET": return .json(Night(store.settings, role: role))
            case "PATCH", "POST": return changeNight(request, role: role)
            default: return .error(405, "Use GET or PATCH.")
            }
        case "/api/race":
            if let refusal = refuse(request, from: client, now: now, bartender: true) { return refusal }
            switch request.method {
            case "GET": return .json(StaffRace(room, settings: store.settings, now: now))
            case "POST": return race(request, now: now)
            default: return .error(405, "Use GET or POST.")
            }
        case "/api/settings":
            if let refusal = refuse(request, from: client, now: now) { return refusal }
            switch request.method {
            case "GET": return current()
            case "PUT", "POST": return update(with: request.body, merging: false)
            case "PATCH": return update(with: request.body, merging: true)
            default: return .error(405, "Use GET, PUT or PATCH.")
            }
        default:
            // A coupon's QR code, for the winner's phone to show the bar.
            if let code = Self.couponCode(in: request.path, after: "/coupon/", before: ".png") {
                guard request.method == "GET" else { return .error(405, "Use GET.") }
                guard let link = Self.couponLink(code, host: request.headers["host"], secure: outside && store.relay?.secure != false), let png = QRCode.image(for: link)?.pngData() else {
                    return .error(400, "Open this from the address on the TV.")
                }
                return HTTPResponse(status: 200, contentType: "image/png", body: png, extraHeaders: [("Cache-Control", "max-age=86400")])
            }
            // And where that code takes the phone that scans it: the staff page, which asks for the coupon by its code.
            if Self.couponCode(in: request.path, after: "/r/", before: "") != nil {
                guard request.method == "GET" else { return .error(405, "Use GET.") }
                return .html(SettingsWebPage.html)
            }
            return .error(404, "Nothing here.")
        }
    }

    /// The coupon code in a path such as "/coupon/K7WQ2M.png", if what is there could be one.
    /// Any code of the right shape is answered, so these addresses do not say which coupons exist.
    static func couponCode(in path: String, after prefix: String, before suffix: String) -> String? {
        let lower = path.lowercased()
        guard lower.hasPrefix(prefix), lower.hasSuffix(suffix), lower.count > prefix.count + suffix.count else { return nil }
        let code = String(path.dropFirst(prefix.count).dropLast(suffix.count)).uppercased()
        return PickRoom.isCouponCode(code) ? code : nil
    }

    /// What a coupon's QR code says: the staff page's address for that coupon, at whatever address
    /// the phone reached this Apple TV by. In capitals, which a QR code packs tighter, so the
    /// code is coarser and reads more easily off a phone's screen.
    static func couponLink(_ code: String, host: String?, secure: Bool = false) -> String? {
        guard PickRoom.isCouponCode(code), let host, !host.isEmpty, host.count <= 80,
              host.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-:".contains($0)) }) else { return nil }
        return "\(secure ? "HTTPS" : "HTTP")://\(host.uppercased())/R/\(code)"
    }

    /// Who a code lets in as.
    enum Role: String { case admin, bartender }

    /// Nil if the request carries a code that may make this call: the admin code always, the
    /// bartender code only where `bartender` says so.
    private func refuse(_ request: HTTPRequest, from client: String, now: Date, bartender: Bool = false) -> HTTPResponse? {
        switch staff(request, from: client, now: now) {
        case .failure(let refused): return refused.response
        case .success(.admin): return nil
        case .success(.bartender):
            if bartender { return nil }
            return outside && store.outsideStaff != .everything
                ? .error(403, "From outside the building this page runs the races and nothing else. Every other setting needs the TV's own network.")
                : .error(403, "That is the bartender code: it runs the races. This needs the admin code.")
        }
    }

    private struct Refused: Error { let response: HTTPResponse }

    /// Who is calling, by the code they sent, or why they are turned away.
    private func staff(_ request: HTTPRequest, from client: String, now: Date) -> Result<Role, Refused> {
        if outside, store.outsideStaff == .nobody {
            return .failure(Refused(response: .error(403, "Here the staff page only works on the same network as the TV.")))
        }
        guard let offered = request.headers["x-access-code"], !offered.isEmpty else {
            return .failure(Refused(response: .error(401, "Send the access code shown on the TV as an X-Access-Code header.")))
        }
        var role: Role
        if outside, offered.count > 6 {
            // A pass: what a phone outside is handed once it has typed a right code. Far too long
            // to guess, so it is never counted or locked out, and it dies with the code it came from.
            let admin = Self.matches(offered, pass(for: .admin)), bartender = Self.matches(offered, pass(for: .bartender))
            guard admin || bartender else { return .failure(Refused(response: .error(401, "Wrong access code."))) }
            role = admin ? .admin : .bartender
        } else {
            if outside ? outsideLimiter.isLocked(client, now: now) : limiter.isLocked(client, now: now) {
                var response = HTTPResponse.error(429, outside ? "Too many wrong codes from outside the building. Wait a few minutes, or use the TV's own Wi-Fi."
                                                               : "Too many wrong codes. Wait a minute.")
                response.extraHeaders.append(("Retry-After", outside ? "600" : "60"))
                return .failure(Refused(response: response))
            }
            // Both are compared every time, so the time taken does not say which kind of code it nearly was.
            let admin = Self.matches(offered, store.accessCode), bartender = Self.matches(offered, store.staffCode)
            guard admin || bartender else {
                if outside { outsideLimiter.recordFailure(client, now: now) } else { limiter.recordFailure(client, now: now) }
                return .failure(Refused(response: .error(401, "Wrong access code.")))
            }
            role = admin ? .admin : .bartender
            if outside { handOver = pass(for: role) }
        }
        // From outside, the admin code runs the night like the bartender's unless the venue has opened the rest.
        if outside, store.outsideStaff != .everything { role = .bartender }
        return .success(role)
    }

    /// The pass for whoever holds `role`'s code as it is now. A new code makes every old pass wrong.
    private func pass(for role: Role) -> String {
        let code = role == .admin ? store.accessCode : store.staffCode
        let mac = HMAC<SHA256>.authenticationCode(for: Data("\(role.rawValue):\(code)".utf8), using: passSecret)
        return "P" + mac.map { String(format: "%02x", $0) }.joined()
    }

    /// The handful of settings that change from one race to the next, and what each can be set
    /// to. It is all a bartender's phone is told about the settings.
    private struct Night: Encodable {
        struct Number: Encodable { let id: Int; let name: String }
        struct Choice: Encodable { let id: String; let name: String }
        let role: String
        let event: String
        let goats: Int, raceSeconds: Int, pickMinutes: Int, raceEveryMinutes: Int
        let prize: String
        let heckling: Bool, showDice: Bool, tightRace: Bool
        let byPicks: String
        /// How guests get into a race, and the code servers hand out if that is one of the ways.
        let entry: String
        let entryCode: String?
        /// What guests pick ("win", "exacta", …), how many goats that is, and what getting only
        /// the winner, the first two or the first three of them right wins ("" for nothing).
        let pickKind: String
        let places: Int
        let lesserPrizes: [String]
        let prizes: [String]
        let fields: [Number], lengths: [Number], pickTimes: [Number]
        let pickFixes: [Choice], entries: [Choice], pickKinds: [Choice]

        init(_ settings: RaceSettings, role: Role) {
            self.role = role.rawValue
            event = settings.venue.event
            goats = settings.rules.goats
            raceSeconds = settings.rules.raceSeconds
            pickMinutes = settings.rules.pickMinutes
            raceEveryMinutes = settings.rules.raceEveryMinutes
            prize = settings.prizeHeadline
            heckling = settings.heckling
            showDice = settings.showDice
            tightRace = settings.tightRace
            byPicks = settings.byPicks.rawValue
            entry = settings.rules.entry.rawValue
            entryCode = settings.rules.entry.takesCode ? settings.rules.entryCode : nil
            entries = HouseRules.Entry.allCases.map { Choice(id: $0.rawValue, name: settings.rules.entryLabel($0)) }
            pickKind = settings.pickKind.rawValue
            places = settings.pickKind.places
            lesserPrizes = settings.lesserPrizes
            pickKinds = RaceSettings.PickKind.allCases.map { Choice(id: $0.rawValue, name: $0.label) }
            pickFixes = RaceSettings.PickFix.allCases.map { Choice(id: $0.rawValue, name: $0 == .none ? "Off: leave it to the dice" : $0.label) }
            prizes = settings.prizeChoices
            fields = HouseRules.goatChoices.map { Number(id: $0, name: "\($0)") }
            lengths = HouseRules.lengthChoices.map { Number(id: $0, name: HouseRules.lengthLabel($0)) }
            pickTimes = HouseRules.pickChoices.map { Number(id: $0, name: HouseRules.pickLabel($0)) }
        }
    }

    /// Changes some of the next race's settings, each to one of the choices on offer: a
    /// bartender picks from the house's list, and cannot add to it.
    private func changeNight(_ request: HTTPRequest, role: Role) -> HTTPResponse {
        struct Change: Decodable { let goats: Int?; let raceSeconds: Int?; let pickMinutes: Int?; let prize: String?; let heckling: Bool?; let showDice: Bool?; let byPicks: String?; let tightRace: Bool?; let entry: String?; let newEntryCode: Bool?
                              let pickKind: String?; let lesserPrizes: [String]? }
        guard let change = try? JSONDecoder().decode(Change.self, from: request.body) else { return .error(400, "Send a JSON object.") }
        var next = store.settings
        if let goats = change.goats {
            guard HouseRules.goatChoices.contains(goats) else { return .error(400, "A race has \(HouseRules.goatChoices.first ?? 4) to \(HouseRules.goatChoices.last ?? 12) goats.") }
            next.rules.goats = goats
        }
        if let seconds = change.raceSeconds {
            guard HouseRules.lengthChoices.contains(seconds) else { return .error(400, "Pick one of the race lengths on the list.") }
            next.rules.raceSeconds = seconds
        }
        if let minutes = change.pickMinutes {
            guard HouseRules.pickChoices.contains(minutes) else { return .error(400, "Pick one of the picking times on the list.") }
            next.rules.pickMinutes = minutes
        }
        if let prize = change.prize {
            guard let saved = next.prizeChoices.first(where: { $0.caseInsensitiveCompare(prize) == .orderedSame }) else {
                return .error(400, "Pick one of the saved prizes.")
            }
            next.choosePrize(saved)
        }
        if let heckling = change.heckling { next.heckling = heckling }
        if let showDice = change.showDice { next.showDice = showDice }
        if let tight = change.tightRace { next.tightRace = tight }
        if let wanted = change.entry {
            guard let entry = HouseRules.Entry(rawValue: wanted) else { return .error(400, "Pick one of the ways on the list.") }
            next.rules.entry = entry
        }
        // A fresh code to hand out: the old one stops working for anyone who has not picked yet.
        if change.newEntryCode == true { next.rules.entryCode = HouseRules.newEntryCode() }
        if let wanted = change.byPicks {
            guard let rule = RaceSettings.PickFix(rawValue: wanted) else { return .error(400, "Pick one of the ways on the list.") }
            next.byPicks = rule
        }
        if let wanted = change.pickKind {
            guard let kind = RaceSettings.PickKind(rawValue: wanted) else { return .error(400, "Pick one of the kinds of pick on the list.") }
            next.pickKind = kind
        }
        if let lesser = change.lesserPrizes {
            // One for each level below the whole pick: a saved prize, or blank for nothing.
            guard lesser.count == next.lesserPrizes.count else { return .error(400, "Send a prize (or a blank) for each of the three levels.") }
            var saved: [String] = []
            for prize in lesser {
                if prize.trimmingCharacters(in: .whitespaces).isEmpty { saved.append(""); continue }
                guard let match = next.prizeChoices.first(where: { $0.caseInsensitiveCompare(prize) == .orderedSame }) else {
                    return .error(400, "Pick one of the saved prizes.")
                }
                saved.append(match)
            }
            next.lesserPrizes = saved
        }
        next = next.sanitized()
        if next != store.settings { store.settings = next }
        return .json(Night(store.settings, role: role))
    }

    /// Compares every character, so the time taken says nothing about how close a guess was.
    private static func matches(_ offered: String, _ expected: String) -> Bool {
        let a = Array(offered.utf8), b = Array(expected.utf8)
        guard a.count == b.count else { return false }
        return zip(a, b).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    private func update(with body: Data, merging: Bool) -> HTTPResponse {
        do {
            var data = body
            if merging {
                guard let changes = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                      var whole = try JSONSerialization.jsonObject(with: JSONEncoder().encode(store.settings)) as? [String: Any] else {
                    return .error(400, "Send a JSON object.")
                }
                whole.merge(changes) { _, new in new }
                data = try JSONSerialization.data(withJSONObject: whole)
            }
            let cleaned = try JSONDecoder().decode(RaceSettings.self, from: data).sanitized()
            if cleaned != store.settings { store.settings = cleaned }
            return current()
        } catch {
            return .error(400, "That isn't settings JSON this app understands.")
        }
    }

    private func current() -> HTTPResponse {
        .json(Payload(settings: store.settings, catalog: .current(for: store.settings)))
    }

    private struct Payload: Encodable {
        let settings: RaceSettings
        let catalog: Catalog
    }

    // MARK: Picking goats

    /// The race as one phone should see it. Nothing here says who wins until the Winner screen is up.
    private func game(for player: String?, now: Date) -> HTTPResponse {
        let player = player.flatMap { PickRoom.isValid(player: $0) ? $0 : nil }
        let settings = store.settings
        let rules = settings.rules
        // With a rig on, numbers are dealt at the off, so until then a number has no goat.
        let hidden = (room.phase == .open || room.phase == .idle) && (Rigging.isActive(settings) || room.fixedWinner != nil)
        // A venue on paper tickets has nothing to pick here; old coupons are still shown.
        let playing = rules.entry != .tickets
        var view = GameView(
            venue: settings.venue.name, event: settings.venue.event, tagline: settings.venue.tagline,
            accent: settings.venue.accent, accentSoft: settings.venue.accentSoft, logoStamp: settings.venue.logoStamp,
            prize: room.prize ?? settings.prizeHeadline, entry: rules.entry.rawValue, prizesPerRace: rules.prizesPerRace,
            round: room.round, phase: "open", numbersHidden: hidden,
            goats: !playing ? [] : room.goats.map { goat in
                GameView.GoatView(number: goat.number, name: hidden ? nil : goat.name, tagline: hidden ? nil : goat.tagline,
                                  color: Theme.goatHex[(goat.number - 1) % Theme.goatHex.count],
                                  // When the picks decide the race, how they stand is not for guests to play to.
                                  backers: settings.byPicks == .none ? room.backers(of: goat.number) : nil)
            },
            players: room.picks.count,
            pick: playing ? player.flatMap { room.picks[$0] } : nil,
            winner: nil,
            coupons: player.map { room.coupons(for: $0, now: now).map { PlayerCoupon($0, now: now) } } ?? [],
            signup: rules.signupOnPhones.rawValue)
        // What is being picked: as the settings stand until the off, then as the race was run.
        let decided = room.phase == .open || room.phase == .idle
        let kind = decided ? settings.picking : room.kind
        view.picking = kind.rawValue
        view.pickName = kind.name
        view.places = min(kind.places, max(room.goats.count, 1))
        view.order = playing ? player.flatMap { room.orders[$0] } : nil
        view.tiers = RaceSettings.tiers(kind, prize: view.prize, lesser: decided ? settings.lesserPrizes : room.lesser)
            .map { GameView.Tier(right: $0.right, name: $0.name, prize: $0.prize) }
        if rules.signupOnPhones != .off {
            let mine = player.flatMap { guests.contact(for: $0) }
            view.signedUp = mine != nil
            view.signedUpAs = mine?.hint
            view.emailConsent = GuestList.emailConsent(venue: settings.venue.name)
            view.textConsent = GuestList.textConsent(venue: settings.venue.name)
            view.privacyLink = settings.venue.privacyLink.isEmpty ? nil : settings.venue.privacyLink
        }
        switch room.phase {
        case .idle: view.phase = "idle"
        case .open:
            view.startsIn = room.startsAt.map { max(0, Int($0.timeIntervalSince(now).rounded(.up))) }
        case .racing: view.phase = "racing"
        case .finished(let winner):
            view.phase = "finished"
            view.winner = winner
            view.backers = room.lastBackers
            view.drawn = player.map { room.lastDrawn.contains($0) }
            view.placings = room.lastPlacings
            view.right = player.map { room.lastRight[$0] ?? 0 }
        }
        return .json(view)
    }

    private func pick(_ request: HTTPRequest, from client: String, now: Date) -> HTTPResponse {
        struct Body: Decodable { let round: Int; let number: Int?; let numbers: [Int]?; let code: String? }
        guard let player = request.headers["x-player"], let body = try? JSONDecoder().decode(Body.self, from: request.body),
              let numbers = body.numbers ?? body.number.map({ [$0] }) else {
            return .error(400, "Reload the page and try again.")
        }
        let rules = store.settings.rules
        switch rules.entry {
        case .phones: break
        case .tickets: return .error(403, "This place uses paper tickets. Ask your server for one.")
        case .code:
            if entryLimiter.isLocked(client, now: now) { return .error(429, "Too many wrong codes. Wait a minute.") }
            guard rules.matches(entryCode: body.code ?? "") else {
                entryLimiter.recordFailure(client, now: now)
                return .error(403, "That's not tonight's code. Ask your server.")
            }
        case .either:
            // Two ways in: signing up, which is free, or the code a server hands out.
            if !guests.isSignedUp(player) {
                let typed = (body.code ?? "").filter { $0.isLetter || $0.isNumber }
                guard !typed.isEmpty else { return .error(403, "Sign up to play free, or type a code from the bar, then pick.") }
                if entryLimiter.isLocked(client, now: now) { return .error(429, "Too many wrong codes. Wait a minute, or sign up to play free.") }
                guard rules.matches(entryCode: typed) else {
                    entryLimiter.recordFailure(client, now: now)
                    return .error(403, "That's not tonight's code. Ask at the bar, or sign up to play free.")
                }
            }
        }
        if rules.entry != .either, rules.signupOnPhones == .required, !guests.isSignedUp(player) {
            return .error(403, "Sign up first, then pick your goat.")
        }
        // An exacta is two goats in order, a trifecta three, a superfecta four: no more, no fewer.
        let kind = store.settings.picking
        let wanted = min(kind.places, max(room.goats.count, 1))
        guard numbers.count == wanted else {
            return .error(400, wanted == 1 ? "Pick one goat." : "This race is \(kind.name.lowercased()) picks: choose \(wanted) goats, in the order they'll finish.")
        }
        // Through the public address every phone on the bar's Wi-Fi shows the same address, so the
        // one-per-address rule would let one guest in and shut out the rest. It applies on the TV's own network only.
        let address = store.settings.onePickPerAddress && !outside ? client : nil
        switch room.pick(player: player, address: address, numbers: numbers, round: body.round) {
        case nil: return game(for: player, now: now)
        case .badPlayer: return .error(400, "Reload the page and try again.")
        case .closed: return .error(409, "The race has started. Picks are closed.")
        case .staleRound: return .error(409, "That race is over. Pick again for this one.")
        case .noSuchGoat: return .error(400, "There's no goat with that number.")
        case .anotherPhoneHere: return .error(403, "One pick per phone, and this one has already picked.")
        case .full: return .error(403, "This race is full. Catch the next one.")
        case .badOrder: return .error(400, "Pick each goat once, in the order they'll finish.")
        }
    }

    /// A guest's details and what they ticked. The wording they agreed to is the server's own,
    /// for the venue as it is named now, never anything the phone sends.
    private func signUp(_ request: HTTPRequest, from client: String, now: Date) -> HTTPResponse {
        if signupLimiter.isLocked(client, now: now) { return .error(429, "Too many sign-ups from here. Wait a minute.") }
        signupLimiter.recordFailure(client, now: now)
        guard let player = request.headers["x-player"], let form = try? JSONDecoder().decode(GuestList.Form.self, from: request.body) else {
            return .error(400, "Reload the page and try again.")
        }
        guard store.settings.rules.signupOnPhones != .off else { return .error(403, "There's no sign-up here. Just pick a goat.") }
        if let refusal = guests.signUp(player: player, form: form, venue: store.settings.venue.name, now: now) {
            return .error(refusal == .full ? 403 : 400, refusal.message)
        }
        return game(for: player, now: now)
    }

    private func contacts() -> HTTPResponse {
        struct Row: Encodable {
            let id: String, name: String, email: String, phone: String, signedUpAt: Double
        }
        struct List: Encodable { let count: Int; let emails: Int; let phones: Int; let latest: [Row] }
        let all = guests.contacts
        let latest = all.sorted { $0.signedUpAt > $1.signedUpAt }.prefix(40)
        return .json(List(count: all.count, emails: all.filter { !$0.email.isEmpty }.count, phones: all.filter { !$0.phone.isEmpty }.count,
                          latest: latest.map { Row(id: $0.id, name: $0.name, email: $0.email, phone: $0.phone, signedUpAt: $0.signedUpAt.timeIntervalSince1970) }))
    }

    /// A winner tapping "Redeem now" on their own phone, with the bartender watching. It takes
    /// both the coupon's code and the id of the phone it was won on, so no other phone can do it.
    private func redeemOwn(_ request: HTTPRequest, now: Date) -> HTTPResponse {
        struct Body: Decodable { let code: String }
        guard let player = request.headers["x-player"], PickRoom.isValid(player: player) else { return .error(400, "Reload the page and try again.") }
        guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error(400, "Send the coupon code.") }
        switch room.redeem(code: body.code, player: player, now: now) {
        case .redeemed: return game(for: player, now: now)
        case .alreadyRedeemed: return .error(409, "That coupon has already been redeemed.")
        case .expired: return .error(410, "That coupon has run out.")
        case .unknown: return .error(404, "That coupon isn't on this phone.")
        }
    }

    private func redeem(_ request: HTTPRequest, now: Date) -> HTTPResponse {
        struct Body: Decodable { let code: String }
        guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error(400, "Send the coupon code.") }
        switch room.redeem(code: body.code, now: now) {
        case .redeemed(let coupon): return .json(["redeemed": StaffCoupon(coupon)])
        case .alreadyRedeemed: return .error(409, "That coupon has already been redeemed.")
        case .expired: return .error(410, "That coupon has run out.")
        case .unknown: return .error(404, "No coupon has that code.")
        }
    }

    private struct GameView: Encodable {
        struct GoatView: Encodable { let number: Int; let name: String?; let tagline: String?; let color: String; let backers: Int? }

        let venue: String
        let event: String
        let tagline: String
        let accent: String
        let accentSoft: String
        let logoStamp: Int
        let prize: String
        /// "phones", "code" (a code from a server is needed to pick) or "tickets" (no picking here).
        let entry: String
        /// 0: everyone on the winner gets the prize. Otherwise that many are drawn.
        let prizesPerRace: Int
        let round: Int
        var phase: String
        let numbersHidden: Bool
        let goats: [GoatView]
        let players: Int
        let pick: Int?
        var winner: Int?
        /// Seconds until the race starts on its own, when races run on a schedule.
        var startsIn: Int?
        /// After the race: how many phones had the winner, and whether this one got the prize.
        var backers: Int?
        var drawn: Bool?
        /// What is picked in this race ("win", "exacta", "trifecta", "superfecta"), its name, how
        /// many goats that is, this phone's picks in order, and what each level of it wins.
        struct Tier: Encodable { let right: Int; let name: String; let prize: String }
        var picking = "win"
        var pickName = "Winner"
        var places = 1
        var order: [Int]?
        var tiers: [Tier] = []
        /// After the race: the numbers in the places that were picked, and how many of this
        /// phone's picks were right, counting from the winner.
        var placings: [Int]?
        var right: Int?
        let coupons: [PlayerCoupon]
        /// "off", "optional" or "required": whether this phone is asked for contact details before picking.
        let signup: String
        /// Whether this phone has signed up, and a masked reminder of what with.
        var signedUp: Bool?
        var signedUpAs: String?
        /// The words beside the two boxes on the sign-up form.
        var emailConsent: String?
        var textConsent: String?
        var privacyLink: String?
    }

    /// A coupon as its owner's phone sees it.
    private struct PlayerCoupon: Encodable {
        let code: String, prize: String, goatNumber: Int, goatName: String, issuedAt: Double, redeemed: Bool
        let expired: Bool, expiresAt: Double?
        /// When it was used, so the phone can show the bartender it happened just now.
        let redeemedAt: Double?
        /// What won it when it took more than the winner: "Trifecta 3-5-1".
        let call: String?

        init(_ coupon: Coupon, now: Date) {
            call = coupon.call
            code = coupon.code
            prize = coupon.prize
            goatNumber = coupon.goatNumber
            goatName = coupon.goatName
            issuedAt = coupon.issuedAt.timeIntervalSince1970
            redeemed = coupon.redeemedAt != nil
            redeemedAt = coupon.redeemedAt?.timeIntervalSince1970
            expired = coupon.isExpired(at: now)
            expiresAt = coupon.expiresAt?.timeIntervalSince1970
        }
    }

    /// A coupon as staff see it: everything but whose phone it is on.
    /// Staff start the race, bring the start screen back, or fix the next race, from a phone.
    private func race(_ request: HTTPRequest, now: Date) -> HTTPResponse {
        struct Body: Decodable { let action: String; let goat: String? }
        guard let body = try? JSONDecoder().decode(Body.self, from: request.body) else { return .error(400, "Send an action.") }
        switch body.action {
        case "start":
            guard room.ask(.start, now: now) else { return .error(409, "A race is running.") }
        case "ready":
            guard room.ask(.ready, now: now) else { return .error(409, "The TV is not on the Winner screen.") }
        case "fix":
            guard room.fix(winner: body.goat) else { return .error(409, "That goat is not in the race on the TV.") }
        default:
            return .error(400, "The action is start, ready or fix.")
        }
        return .json(StaffRace(room, settings: store.settings, now: now))
    }

    /// The race on the TV, as staff see it. Unlike a guest's view it says which goat is fixed.
    private struct StaffRace: Encodable {
        struct Runner: Encodable { let number: Int?, name: String, who: String, picks: Int? }
        let phase: String, round: Int, picks: Int
        /// How the picks decide the winner, in words, if they do.
        let byPicks: String?
        let goats: [Runner]
        let numbersHidden: Bool
        let fixed: String?
        let standingRig: Bool
        let winner: String?
        let asked: String?
        /// Seconds until the race goes off by the clock, while guests are picking.
        let startsIn: Int?

        init(_ room: PickRoom, settings: RaceSettings, now: Date) {
            round = room.round
            picks = room.picks.count
            standingRig = Rigging.isActive(settings)
            let hidden = (room.phase == .open || room.phase == .idle) && (standingRig || room.fixedWinner != nil)
            numbersHidden = hidden
            startsIn = room.phase == .open ? room.startsAt.map { max(0, Int($0.timeIntervalSince(now).rounded(.up))) } : nil
            // With numbers covered, a count would say which number a goat carries.
            goats = room.goats.map { Runner(number: hidden ? nil : $0.number, name: $0.name, who: $0.character.name, picks: hidden ? nil : room.backers(of: $0.number)) }
            byPicks = settings.byPicks == .none ? nil : settings.byPicks.label
            fixed = room.fixedWinner
            asked = room.waiting(now: now).map { $0 == .start ? "start" : "ready" }
            switch room.phase {
            case .idle: phase = "idle"; winner = nil
            case .open: phase = "open"; winner = nil
            case .racing: phase = "racing"; winner = nil
            case .finished(let number):
                phase = "finished"
                winner = room.goats.first { $0.number == number }.map { "#\($0.number) \($0.name)" }
            }
        }
    }

    private struct StaffCoupon: Encodable {
        let code: String, prize: String, goatNumber: Int, goatName: String, issuedAt: Double, expiresAt: Double?
        let call: String?

        init(_ coupon: Coupon) {
            call = coupon.call
            code = coupon.code
            prize = coupon.prize
            goatNumber = coupon.goatNumber
            goatName = coupon.goatName
            issuedAt = coupon.issuedAt.timeIntervalSince1970
            expiresAt = coupon.expiresAt?.timeIntervalSince1970
        }
    }

    /// What the form needs to draw itself: the choices on offer and the limits on what can be typed.
    private struct Catalog: Encodable {
        struct Choice: Encodable { let id: String; let name: String }
        struct Limits: Encodable { let cast: Int; let who: Int; let name: Int; let tagline: Int; let line: Int; let prize: Int }

        let odds: [Choice]
        let pickFixes: [Choice]
        /// The entry rules as the Next race card words them.
        let nightEntries: [Choice]
        let pickKinds: [Choice]
        let costumes: [Choice]
        let gaits: [Choice]
        let moments: [Choice]
        let places: [Choice]
        let limits: Limits
        let defaultPrize: String
        /// The prizes to choose from, and which one is on now.
        let prizes: [String]
        let prize: String
        let maxPrizes: Int
        // The venue and its house rules.
        struct Palette: Encodable { let name: String; let accent: String; let accentSoft: String }
        struct Number: Encodable { let id: Int; let name: String }
        /// One spot on the course: what stands there now ("" when it is empty), what could, and
        /// what its sign says when the venue has typed nothing.
        struct SpotView: Encodable {
            let id: String; let name: String; let kind: String; let choices: [Choice]
            let hasSign: Bool; let title: String; let subtitle: String; let summary: String
        }
        struct VenueLimits: Encodable { let name: Int; let tagline: Int; let event: Int; let signTitle: Int; let signSubtitle: Int; let logoBytes: Int; let link: Int }
        let palettes: [Palette]
        let logos: [Choice]
        let tones: [Choice]
        let entries: [Choice]
        let signups: [Choice]
        let prizeCounts: [Number]
        let couponHours: [Number]
        let schedules: [Number]
        let pickTimes: [Number]
        let spots: [SpotView]
        let lengths: [Number]
        let fields: [Number]
        let callers: [Choice]
        let energies: [Choice]
        let volumes: [Number]
        /// Whether the voice service's key has been typed into the TV. The key itself never leaves it.
        let callerKeySet: Bool
        let venueLimits: VenueLimits
        let hasUploadedLogo: Bool

        static func current(for settings: RaceSettings) -> Catalog {
            Catalog(
                odds: RaceSettings.Odds.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                pickFixes: RaceSettings.PickFix.allCases.map { Choice(id: $0.rawValue, name: $0 == .none ? "Off: leave it to the dice" : $0.label) },
                nightEntries: HouseRules.Entry.allCases.map { Choice(id: $0.rawValue, name: settings.rules.entryLabel($0)) },
                pickKinds: RaceSettings.PickKind.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                costumes: GoatCharacter.Costume.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                gaits: GoatCharacter.Gait.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                moments: RaceCommentary.Moment.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                places: RaceSettings.places.map { Choice(id: $0.id, name: $0.name) },
                limits: Limits(cast: RaceSettings.maxCast, who: RaceSettings.maxWhoLength, name: RaceSettings.maxNameLength,
                               tagline: RaceSettings.maxTaglineLength, line: RaceSettings.maxLineLength,
                               prize: RaceSettings.maxPrizeLength),
                defaultPrize: settings.fallbackPrize,
                prizes: settings.prizeChoices, prize: settings.prizeHeadline, maxPrizes: RaceSettings.maxPrizes,
                palettes: Venue.palettes.map { Palette(name: $0.name, accent: $0.accent, accentSoft: $0.accentSoft) },
                logos: settings.venue.logoChoices.map { Choice(id: $0.rawValue, name: $0.label) },
                tones: Venue.Tone.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                entries: HouseRules.Entry.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                signups: HouseRules.Signup.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                prizeCounts: HouseRules.prizeChoices.map { Number(id: $0, name: HouseRules.prizeLabel($0)) },
                couponHours: HouseRules.couponHourChoices.map { Number(id: $0, name: HouseRules.couponLabel($0)) },
                schedules: HouseRules.scheduleChoices.map { Number(id: $0, name: HouseRules.scheduleLabel($0)) },
                pickTimes: HouseRules.pickChoices.map { Number(id: $0, name: HouseRules.pickLabel($0)) },
                spots: Scenery.spots.map { spot in
                    let kind = Scenery.kind(at: spot, in: settings)
                    let standing = kind.map { Scenery.standingLettering(for: $0, at: spot, in: settings) }
                    return SpotView(id: spot.id, name: spot.label, kind: kind?.id ?? "",
                                    choices: Scenery.choices(for: spot).map { Choice(id: $0.id, name: $0.label) },
                                    hasSign: kind?.hasSign ?? false, title: standing?.title ?? "", subtitle: standing?.subtitle ?? "",
                                    summary: Scenery.summary(of: spot, in: settings))
                },
                lengths: HouseRules.lengthChoices.map { Number(id: $0, name: HouseRules.lengthLabel($0)) },
                fields: HouseRules.goatChoices.map { Number(id: $0, name: "\($0)") },
                callers: RaceCallSettings.Voice.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                energies: RaceCallSettings.Energy.allCases.map { Choice(id: $0.rawValue, name: $0.label) },
                volumes: RaceCallSettings.volumes.map { Number(id: $0, name: "\($0)%") },
                callerKeySet: VoiceKey.isSet,
                venueLimits: VenueLimits(name: Venue.maxNameLength, tagline: Venue.maxTaglineLength, event: Venue.maxEventLength,
                                         signTitle: Venue.maxSignTitle, signSubtitle: Venue.maxSignSubtitle,
                                         logoBytes: VenueLogo.maxUploadBytes, link: Venue.maxLinkLength),
                hasUploadedLogo: VenueLogo.hasUpload)
        }
    }
}

/// Listens on the local network and hands each request to `SettingsAPI`.
@Observable
final class SettingsServer {
    static let shared = SettingsServer(store: .shared)
    static let port: UInt16 = 4628   // G-O-A-T on a phone keypad

    enum Status: Equatable {
        case off, starting, running
        case failed(String)
    }

    private(set) var status: Status = .off
    /// This device's address on the local network while the server is on, for the QR codes.
    private(set) var address: String?

    /// Where guests' phones should go to pick: the public address if this Apple TV has one, or
    /// its own on the local network. Nil if they can't reach us at all.
    var url: String? { publicURL ?? localURL }

    /// This Apple TV on its own network, e.g. "http://192.168.1.40:4628".
    var localURL: String? {
        guard status == .running, let address else { return nil }
        return "http://\(address):\(Self.port)"
    }

    /// The public address, e.g. "https://goats.example.com", for phones that are not on this network.
    var publicURL: String? { store.webEnabled ? store.relay?.base : nil }

    /// Where a staff phone should go: the public address if that door is open to it, or the local one.
    func staffURL(admin: Bool) -> String? {
        if let publicURL, admin ? store.outsideStaff == .everything : store.outsideStaff != .nobody { return publicURL }
        return localURL
    }

    /// The connection out to the relay behind the public address.
    let relay: RelayLink

    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private let api: SettingsAPI
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private let queue = DispatchQueue(label: "goatraces.settings-server")
    @ObservationIgnored private var openConnections = 0   // touched on `queue` only

    private static let maxConnections = 96   // a bar full of phones, each asking every two seconds
    private static let patience: TimeInterval = 10

    init(store: SettingsStore) {
        self.store = store
        let api = SettingsAPI(store: store, guests: .shared, passSecret: RelayKey.passSecret)
        self.api = api
        relay = RelayLink { request, client in api.respond(to: request, from: client, relayed: true) }
    }

    /// Starts or stops listening to match the "Phone control" switch. Safe to call at any time.
    func sync() {
        // The unit tests launch the app as their host; it has no business opening a port there.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        if store.webEnabled {
            address = Self.localAddress()
            start()
            relay.connect(to: store.relay)
        } else {
            stop()
            relay.connect(to: nil)
        }
    }

    private func start() {
        guard listener == nil, let port = NWEndpoint.Port(rawValue: Self.port) else { return }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: parameters, on: port) else {
            status = .failed("this Apple TV would not open port \(Self.port)")
            return
        }
        self.listener = listener
        status = .starting
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            DispatchQueue.main.async {
                guard let self, let listener, self.listener === listener else { return }
                switch state {
                case .ready:
                    self.status = .running
                case .failed(let error), .waiting(let error):
                    listener.cancel()
                    self.listener = nil
                    self.status = .failed(error.localizedDescription)
                default:
                    break
                }
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.start(queue: queue)
    }

    private func stop() {
        listener?.cancel()
        listener = nil
        status = .off
    }

    // MARK: One connection, one request

    private final class Exchange {
        var received = Data()
    }

    private func accept(_ connection: NWConnection) {
        guard openConnections < Self.maxConnections else {
            connection.cancel()
            return
        }
        openConnections += 1
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed:
                connection.cancel()
            case .cancelled:
                self?.openConnections -= 1
            default:
                break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + Self.patience) { connection.cancel() }
        read(connection, into: Exchange())
    }

    private func read(_ connection: NWConnection, into exchange: Exchange) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 32 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data { exchange.received.append(data) }
            switch HTTPRequest.parse(exchange.received) {
            case .complete(let request):
                let client = Self.name(of: connection.endpoint)
                DispatchQueue.main.async {
                    self.send(self.api.respond(to: request, from: client), on: connection)
                }
            case .incomplete:
                if error != nil || isComplete {
                    connection.cancel()
                } else {
                    self.read(connection, into: exchange)
                }
            case .tooLarge:
                self.send(.error(413, "That's too much."), on: connection)
            case .invalid:
                self.send(.error(400, "That isn't a request this app understands."), on: connection)
            }
        }
    }

    private func send(_ response: HTTPResponse, on connection: NWConnection) {
        connection.send(content: response.serialized(), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private static func name(of endpoint: NWEndpoint) -> String {
        if case .hostPort(let host, _) = endpoint { return "\(host)" }
        return "\(endpoint)"
    }

    // MARK: Where to find it

    /// This device's address on the local network, e.g. "192.168.1.40".
    static func localAddress() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }

        var found: [(interface: String, address: String)] = []
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let socket = entry.ifa_addr, socket.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(socket, socklen_t(socket.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let address = String(cString: host)
            guard !address.hasPrefix("169.254.") else { continue }
            found.append((String(cString: entry.ifa_name), address))
        }
        return (found.first { $0.interface.hasPrefix("en") } ?? found.first)?.address
    }
}

enum QRCode {
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let rendered = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: rendered)
    }
}
