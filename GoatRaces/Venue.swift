import SwiftUI
import UIKit

/// What makes this install one particular bar or restaurant: its name, its look, how rough the
/// jokes are, and what the signs along the course say. Part of `RaceSettings`, so it is saved,
/// served and edited with everything else.
struct Venue: Codable, Equatable {
    enum Logo: String, Codable, CaseIterable, Identifiable {
        case house      // the logo shipped in the app (Boon Street Market's)
        case lettered   // a sign board drawn from the venue's name
        case uploaded   // an image staff sent from the Back Office page
        var id: String { rawValue }

        var label: String {
            switch self {
            case .house: return "Boon Street Market's"
            case .lettered: return "A sign made from the name"
            case .uploaded: return "The uploaded image"
            }
        }
    }

    /// How rough the names and lines are allowed to be.
    enum Tone: String, Codable, CaseIterable, Identifiable {
        case anything, clean
        var id: String { rawValue }

        var label: String {
            switch self {
            case .anything: return "Anything goes"
            case .clean: return "Keep it clean"
            }
        }
    }

    /// What one of the spots along the course says on its sign. Blank means the built-in lettering.
    struct Sign: Codable, Equatable {
        var title = ""
        var subtitle = ""
    }

    /// A pair of colours for headlines and highlights.
    struct Palette: Identifiable, Equatable {
        let name: String
        let accent: String
        let accentSoft: String
        var id: String { accent + accentSoft }
    }

    static let houseName = "Boon Street Market"
    static let palettes = [
        Palette(name: "Burnt orange and gold", accent: "#E86124", accentSoft: "#FFB847"),
        Palette(name: "Kelly green and cream", accent: "#2FA65A", accentSoft: "#F2E3A6"),
        Palette(name: "Royal blue and gold", accent: "#3B7BE0", accentSoft: "#FFD257"),
        Palette(name: "Crimson and silver", accent: "#D9343D", accentSoft: "#D8DDE3"),
        Palette(name: "Purple and gold", accent: "#8B5BD6", accentSoft: "#FFCB52"),
        Palette(name: "Teal and coral", accent: "#17A7A0", accentSoft: "#FF9A7B"),
    ]
    static let maxNameLength = 28
    static let maxTaglineLength = 44
    static let maxEventLength = 16
    static let maxSignTitle = 24
    static let maxSignSubtitle = 34
    static let maxLinkLength = 200

    var name = Venue.houseName
    var tagline = "Food Hall & Bar · Narragansett, RI"
    /// What the game is called on screen.
    var event = "Goat Races"
    /// Headline colour and highlight colour, as #RRGGBB.
    var accent = Venue.palettes[0].accent
    var accentSoft = Venue.palettes[0].accentSoft
    var logo: Logo = .house
    /// Goes up each time a logo is uploaded, so every screen redraws it.
    var logoStamp = 0
    var tone: Tone = .anything
    /// Lettering for the spots along the course, by spot id (see `Scenery.spots`).
    var signs: [String: Sign] = [:]
    /// What stands on a spot when it is not the spot's own building: spot id → kind id (`Scenery`).
    var buildings: [String: String] = [:]
    /// Where the venue's privacy policy is, shown on the guests' sign-up form. "" for none.
    var privacyLink = ""

    init() {}

    // Field by field, so a profile written by an older build still loads.
    init(from decoder: Decoder) throws {
        let fresh = Venue()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? fresh.name
        tagline = try c.decodeIfPresent(String.self, forKey: .tagline) ?? fresh.tagline
        event = try c.decodeIfPresent(String.self, forKey: .event) ?? fresh.event
        accent = try c.decodeIfPresent(String.self, forKey: .accent) ?? fresh.accent
        accentSoft = try c.decodeIfPresent(String.self, forKey: .accentSoft) ?? fresh.accentSoft
        logo = try c.decodeIfPresent(Logo.self, forKey: .logo) ?? fresh.logo
        logoStamp = try c.decodeIfPresent(Int.self, forKey: .logoStamp) ?? 0
        tone = try c.decodeIfPresent(Tone.self, forKey: .tone) ?? fresh.tone
        signs = try c.decodeIfPresent([String: Sign].self, forKey: .signs) ?? [:]
        buildings = try c.decodeIfPresent([String: String].self, forKey: .buildings) ?? [:]
        privacyLink = try c.decodeIfPresent(String.self, forKey: .privacyLink) ?? ""
    }

    var isHouse: Bool { name == Self.houseName }

    /// A web address safe to put on a page as a link: http or https, no spaces, not too long.
    static func link(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        guard lower.hasPrefix("https://") || lower.hasPrefix("http://"), text.count <= maxLinkLength,
              text.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value < 127 && !"\"'<>`".unicodeScalars.contains($0) }),
              let url = URL(string: text), let host = url.host, host.contains(".") else { return nil }
        return text
    }

    /// The kinds of logo this venue can choose from.
    var logoChoices: [Logo] {
        Logo.allCases.filter { kind in
            switch kind {
            case .house: return isHouse
            case .lettered: return true
            case .uploaded: return VenueLogo.hasUpload
            }
        }
    }

    /// The palette these colours came from, if they are one of the presets.
    var palette: Palette? {
        Self.palettes.first { $0.accent == accent && $0.accentSoft == accentSoft }
    }

    /// A copy safe to keep, whatever was typed or posted.
    func sanitized() -> Venue {
        let fresh = Venue()
        var clean = self
        clean.name = RaceSettings.clip(name, to: Self.maxNameLength) ?? fresh.name
        clean.tagline = RaceSettings.clip(tagline, to: Self.maxTaglineLength) ?? ""
        clean.event = RaceSettings.clip(event, to: Self.maxEventLength) ?? fresh.event
        clean.accent = Self.hex(accent) ?? fresh.accent
        clean.accentSoft = Self.hex(accentSoft) ?? fresh.accentSoft
        clean.logoStamp = max(0, logoStamp)
        clean.privacyLink = Self.link(privacyLink) ?? ""
        // The logo shipped in the app is one venue's own; nobody else gets to fly it.
        if clean.logo == .house, !clean.isHouse { clean.logo = .lettered }
        var kept: [String: Sign] = [:]
        for place in RaceSettings.places {
            guard let sign = signs[place.id] else { continue }
            let title = RaceSettings.clip(sign.title, to: Self.maxSignTitle) ?? ""
            let subtitle = RaceSettings.clip(sign.subtitle, to: Self.maxSignSubtitle) ?? ""
            if !title.isEmpty || !subtitle.isEmpty { kept[place.id] = Sign(title: title, subtitle: subtitle) }
        }
        clean.signs = kept
        // Only spots that exist, holding a kind that fits there and is not simply the spot's own.
        var standing: [String: String] = [:]
        for spot in Scenery.spots {
            guard let kind = buildings[spot.id].flatMap(Scenery.kind), kind.id != spot.home, Scenery.allowed(kind, at: spot) else { continue }
            standing[spot.id] = kind.id
        }
        clean.buildings = standing
        return clean
    }

    /// "#RRGGBB" in capitals, or nil if `text` is not a colour.
    static func hex(_ text: String) -> String? {
        let digits = text.trimmingCharacters(in: .whitespaces).uppercased()
        guard digits.count == 7, digits.hasPrefix("#"), digits.dropFirst().allSatisfy({ $0.isHexDigit && $0.isASCII }) else { return nil }
        return digits
    }
}

extension Venue.Tone {
    /// Words and phrases "Keep it clean" leaves out. Staff can still type anything they like; this
    /// only decides which of the stored names and lines are used.
    private static let roughWords: Set<String> = [
        "ass", "asses", "dumbass", "smartass", "crap", "crappy", "damn", "damned", "dammit", "hell", "piss", "pissed",
        "puke", "puked", "shit", "shitty", "bastard", "bitch", "screw", "screwed", "sucks", "drunk", "hungover",
        "hangover", "blackout", "neuter", "boozy", "wasted", "whiskey", "shots",
    ]
    private static let roughPhrases = ["passed out", "walk of shame", "cut off", "beer goggles", "day drinker", "smoke break",
                                       "bar tab", "last call"]

    func allows(_ text: String) -> Bool {
        guard self == .clean else { return true }
        let lowered = text.lowercased()
        if Self.roughPhrases.contains(where: lowered.contains) { return false }
        let words = lowered.split { !$0.isLetter }.map(String.init)
        return !words.contains(where: Self.roughWords.contains)
    }
}

/// How this venue runs the game: who can enter, who wins, how long a coupon lasts, when races start.
struct HouseRules: Codable, Equatable {
    enum Entry: String, Codable, CaseIterable, Identifiable {
        case phones    // anyone who scans the code picks a goat
        case code      // scan, then type the code a server hands out
        case either    // sign up, which is free, or type the code a server hands out
        case tickets   // paper tickets only: no picking on phones
        var id: String { rawValue }

        var label: String {
            switch self {
            case .phones: return "Anyone who scans the code"
            case .code: return "Scan, then a code from their server"
            case .either: return "Sign up free, or a code from their server"
            case .tickets: return "Paper tickets only"
            }
        }

        /// Whether guests can get in with the code servers hand out.
        var takesCode: Bool { self == .code || self == .either }
    }

    static let prizeChoices = [0, 1, 2, 3, 5, 10]
    static let couponHourChoices = [12, 24, 168, 720]
    static let scheduleChoices = [0, 2, 3, 5, 10, 15, 30]
    /// Minutes between the call to the post and the off. 0: no clock, staff start it.
    static let pickChoices = [0, 1, 2, 3, 5, 10]
    static let lengthChoices = [30, 45, 0, 120, 180]
    /// How many goats a race can have. The die has a side for each.
    static let goatChoices = Array(4...12)
    static let standardGoats = 8

    /// Whether a guest gives the venue a way to reach them before picking a goat.
    enum Signup: String, Codable, CaseIterable, Identifiable {
        case off        // scan and pick
        case optional   // asked, with a way to skip
        case required   // no pick until they have signed up
        var id: String { rawValue }

        var label: String {
            switch self {
            case .off: return "Just pick (no sign-up)"
            case .optional: return "Are asked to sign up, and can skip"
            case .required: return "Must sign up first"
            }
        }
    }

    var entry: Entry = .phones
    /// An email or mobile number, with a ticked box agreeing to hear from the venue (`GuestList`).
    var signup: Signup = .required
    /// What guests type when `entry` is `.code`. Staff choose it or have one made.
    var entryCode = ""
    /// 0: everyone on the winner gets the prize. Otherwise that many phones are drawn from them.
    var prizesPerRace = 0
    /// How long a coupon can be redeemed for.
    var couponHours = 720
    /// 0: staff start each race. Otherwise the Ready screen counts down and starts it.
    var raceEveryMinutes = 0
    /// When staff call a race to the post, how many minutes guests get to pick before it starts
    /// by itself. 0: it waits for staff to start it.
    var pickMinutes = 2
    /// About how long a race runs on screen, in seconds. 0: the standard 60 to 90, by how the dice
    /// fell. The dice decide the race either way; this only sets how fast it is shown.
    var raceSeconds = 0
    /// How many goats run in a race.
    var goats = HouseRules.standardGoats

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entry = try c.decodeIfPresent(Entry.self, forKey: .entry) ?? .phones
        entryCode = try c.decodeIfPresent(String.self, forKey: .entryCode) ?? ""
        prizesPerRace = try c.decodeIfPresent(Int.self, forKey: .prizesPerRace) ?? 0
        couponHours = try c.decodeIfPresent(Int.self, forKey: .couponHours) ?? 720
        raceEveryMinutes = try c.decodeIfPresent(Int.self, forKey: .raceEveryMinutes) ?? 0
        pickMinutes = try c.decodeIfPresent(Int.self, forKey: .pickMinutes) ?? 2
        raceSeconds = try c.decodeIfPresent(Int.self, forKey: .raceSeconds) ?? 0
        goats = try c.decodeIfPresent(Int.self, forKey: .goats) ?? HouseRules.standardGoats
        signup = try c.decodeIfPresent(Signup.self, forKey: .signup) ?? .required
    }

    /// What a guest's phone should do about signing up. Paper-ticket venues have nothing to pick
    /// on a phone, so nothing to sign up for there.
    var signupOnPhones: Signup { entry == .tickets ? .off : entry == .either ? .required : signup }

    /// The entry rule as the Next race card puts it, where "free" says what the sign-up rule makes of it.
    func entryLabel(_ entry: Entry) -> String {
        switch entry {
        case .phones: return signup == .required ? "Free with sign-up" : signup == .optional ? "Free (sign-up optional)" : "Free: anyone who scans"
        case .code: return "Code from the bar (with a purchase)"
        case .either: return "Free with sign-up, or a code from the bar"
        case .tickets: return "Paper tickets only"
        }
    }

    func sanitized() -> HouseRules {
        var clean = self
        clean.entryCode = String(entryCode.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
        if clean.entry.takesCode, clean.entryCode.isEmpty { clean.entryCode = Self.newEntryCode() }
        clean.prizesPerRace = min(max(prizesPerRace, 0), 50)
        clean.couponHours = min(max(couponHours, 1), 24 * 90)
        clean.raceEveryMinutes = min(max(raceEveryMinutes, 0), 120)
        clean.pickMinutes = min(max(pickMinutes, 0), 30)
        clean.raceSeconds = raceSeconds <= 0 ? 0 : min(max(raceSeconds, RaceTimeline.shortest), RaceTimeline.longest)
        clean.goats = min(max(goats, Self.goatChoices[0]), Self.goatChoices[Self.goatChoices.count - 1])
        return clean
    }

    /// Four digits: short enough to say across a bar.
    static func newEntryCode() -> String {
        var rng = SystemRandomNumberGenerator()
        return String(format: "%04d", Int.random(in: 0..<10_000, using: &rng))
    }

    func matches(entryCode offered: String) -> Bool {
        let typed = offered.uppercased().filter { $0.isLetter || $0.isNumber }
        return !entryCode.isEmpty && typed == entryCode
    }

    static func prizeLabel(_ count: Int) -> String {
        switch count {
        case 0: return "Everyone who picked the winner"
        case 1: return "One phone, drawn from them"
        default: return "\(count) phones, drawn from them"
        }
    }

    static func couponLabel(_ hours: Int) -> String {
        switch hours {
        case ..<24: return "\(hours) hours (tonight only)"
        case 24: return "24 hours"
        default: return "\(hours / 24) days"
        }
    }

    static func lengthLabel(_ seconds: Int) -> String {
        switch seconds {
        case ...0: return "60 to 90 seconds (standard)"
        case 60...: return seconds % 60 == 0 ? "About \(seconds / 60) minute\(seconds == 60 ? "" : "s")" : "About \(seconds) seconds"
        default: return "About \(seconds) seconds"
        }
    }

    static func scheduleLabel(_ minutes: Int) -> String {
        minutes == 0 ? "When staff call one" : "Every \(minutes) minutes, on its own"
    }

    static func pickLabel(_ minutes: Int) -> String {
        minutes == 0 ? "No clock: staff start it" : minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }

    /// How long guests have to pick once a race is called: the schedule's gap when races run
    /// themselves, the picking time otherwise. 0: until staff start it.
    var minutesToPost: Int { raceEveryMinutes > 0 ? raceEveryMinutes : pickMinutes }
}

/// The venue's logo as an image, whichever kind it is, and where an uploaded one is kept.
enum VenueLogo {
    static let maxUploadBytes = 480_000
    private static let side: CGFloat = 512
    private static var cache: (key: String, image: UIImage)?

    private static var file: URL? {
        let folder = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return folder?.appendingPathComponent("venue-logo.png")
    }

    static var hasUpload: Bool {
        file.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    /// The logo to show for `venue`. Always an image: a missing upload falls back to the lettered sign.
    static func image(for venue: Venue) -> UIImage {
        let key = "\(venue.logo.rawValue)|\(venue.name)|\(venue.logoStamp)"
        if let cache, cache.key == key { return cache.image }
        let image: UIImage
        switch venue.logo {
        case .house:
            image = UIImage(named: "BoonStreetLogo") ?? lettered(venue.name)
        case .uploaded:
            image = file.flatMap { UIImage(contentsOfFile: $0.path) } ?? lettered(venue.name)
        case .lettered:
            image = lettered(venue.name)
        }
        cache = (key, image)
        return image
    }

    static var current: UIImage { image(for: SettingsStore.shared.settings.venue) }

    static func png(for venue: Venue) -> Data {
        image(for: venue).pngData() ?? Data()
    }

    /// Keeps an uploaded image: decoded, redrawn at a sensible size on a square, and stored as PNG
    /// (so nothing of the original file but its pixels is kept). False if it is not a usable image.
    @discardableResult
    static func store(upload data: Data) -> Bool {
        guard data.count <= maxUploadBytes, let file, let source = UIImage(data: data),
              source.size.width >= 16, source.size.height >= 16,
              source.size.width * source.scale <= 4096, source.size.height * source.scale <= 4096 else { return false }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let square = CGRect(x: 0, y: 0, width: side, height: side)
        let image = UIGraphicsImageRenderer(size: square.size, format: format).image { _ in
            let fit = min(side / source.size.width, side / source.size.height)
            let size = CGSize(width: source.size.width * fit, height: source.size.height * fit)
            source.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        guard let png = image.pngData(), (try? png.write(to: file, options: .atomic)) != nil else { return false }
        cache = nil
        return true
    }

    /// A sign board in the manner of the market's: white square, black border, the name stacked
    /// in heavy condensed capitals, each word as wide as the board.
    static func lettered(_ name: String) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
            UIColor.black.setFill()
            context.fill(rect)
            UIColor.white.setFill()
            context.fill(rect.insetBy(dx: 18, dy: 18))
            UIColor.black.setFill()
            context.fill(rect.insetBy(dx: 30, dy: 30))
            UIColor.white.setFill()
            context.fill(rect.insetBy(dx: 38, dy: 38))

            var words = name.uppercased().split(separator: " ").map(String.init)
            if words.isEmpty { words = ["GOATS"] }
            // No more than four rows: join the shortest neighbours until it fits.
            while words.count > 4 {
                // In steps, with the types said: older compilers give up on this as one expression.
                let lengths: [Int] = words.map { $0.count }
                let pairs: [Int] = (0..<(words.count - 1)).map { lengths[$0] + lengths[$0 + 1] }
                let at: Int = pairs.indices.min { pairs[$0] < pairs[$1] } ?? 0
                words[at] += " " + words.remove(at: at + 1)
            }
            let inner = rect.insetBy(dx: 62, dy: 58)
            let rowHeight = inner.height / CGFloat(words.count)
            for (row, word) in words.enumerated() {
                let probe = Theme.brandUIFont(200)
                let natural = NSAttributedString(string: word, attributes: [.font: probe]).size()
                let scale = min(inner.width / max(natural.width, 1), rowHeight * 1.12 / max(probe.capHeight, 1))
                let font = probe.withSize(200 * scale)
                let text = NSAttributedString(string: word, attributes: [.font: font, .foregroundColor: UIColor.black])
                let size = text.size()
                let middle = inner.minY + rowHeight * (CGFloat(row) + 0.5)
                // Centre on the capitals, not on the line box.
                let top = middle - font.ascender + font.capHeight / 2
                text.draw(at: CGPoint(x: inner.midX - size.width / 2, y: top))
            }
        }
    }
}

extension UIColor {
    /// From "#RRGGBB"; nil if it is not one.
    convenience init?(hex: String) {
        guard let clean = Venue.hex(hex), let value = UInt32(clean.dropFirst(), radix: 16) else { return nil }
        self.init(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
