import Foundation
import Observation

/// Everything staff can change from the Back Office, on the TV or from a phone. Saved on the Apple TV.
struct RaceSettings: Codable, Equatable {
    /// What a guest picks in a race: the winner, or the first two, three or four home in order.
    enum PickKind: String, Codable, CaseIterable, Identifiable {
        case win, exacta, trifecta, superfecta
        var id: String { rawValue }

        /// How many goats a guest names, in finishing order.
        var places: Int {
            switch self {
            case .win: return 1
            case .exacta: return 2
            case .trifecta: return 3
            case .superfecta: return 4
            }
        }

        var name: String {
            switch self {
            case .win: return "Winner"
            case .exacta: return "Exacta"
            case .trifecta: return "Trifecta"
            case .superfecta: return "Superfecta"
            }
        }

        var label: String {
            switch self {
            case .win: return "Single pick: the winner"
            case .exacta: return "Exacta: first two, in order"
            case .trifecta: return "Trifecta: first three, in order"
            case .superfecta: return "Superfecta: first four, in order"
            }
        }

        /// What a phone with the first `right` of its picks right is said to have.
        func tierName(_ right: Int) -> String {
            if right >= places { return name }
            return right == 1 ? "Winner only" : right == 2 ? "First two" : "First three"
        }
    }

    /// One level of prize in a race: what it takes, and what it wins.
    struct PrizeTier: Equatable {
        /// How many picks right, counting from the winner.
        let right: Int
        let name: String
        let prize: String
    }

    /// Deciding the winner by how many phones picked each goat. Unlike the odds on a character,
    /// this follows the number: it is the picks themselves that decide it.
    enum PickFix: String, Codable, CaseIterable, Identifiable {
        case none, fewest, most, middle
        var id: String { rawValue }

        var label: String {
            switch self {
            case .none: return "Off"
            case .fewest: return "Fewest picks wins"
            case .most: return "Most picks wins"
            case .middle: return "Middle of the pack wins"
            }
        }
    }

    /// How a character's chances are tilted.
    enum Odds: String, Codable, CaseIterable, Identifiable {
        case fair, favourite, longShot, cantWin, alwaysWins
        var id: String { rawValue }

        var label: String {
            switch self {
            case .fair: return "Fair"
            case .favourite: return "Favourite (3x)"
            case .longShot: return "Long shot (1/3)"
            case .cantWin: return "Can't win"
            case .alwaysWins: return "Always wins"
            }
        }

        var weight: Double {
            switch self {
            case .fair: return 1
            case .favourite: return 3
            case .longShot: return 1.0 / 3
            case .cantWin: return 0
            case .alwaysWins: return 1
            }
        }
    }

    /// The spots along the course, in the order the goats pass them: (id, what the Back Office
    /// calls it). What stands on each is in `Scenery`.
    static let places: [(id: String, name: String)] = Scenery.spots.map { ($0.id, $0.label) }

    static let defaultPrize = "$25 Boon Street Gift Card"
    static let maxCast = 16
    static let maxWhoLength = 16
    static let maxNameLength = 21
    static let maxNames = 60
    static let maxTaglineLength = 34
    static let maxTaglines = 20
    static let maxLineLength = 80
    static let maxLines = 30
    static let maxPrizeLength = 30
    static let maxPrizes = 12
    /// What the prize list holds before staff make it their own.
    static let starterPrizes = ["$10 Gift Card", "Free Appetizer", "Free Dessert", "Free T-Shirt"]

    /// Who the goats are send-ups of. Starts as the seed cast; from then on it is whatever staff make it.
    var cast: [GoatCharacter] = GoatCharacter.seedCast
    /// The goats that fill the lanes the cast leaves empty.
    var randoms: GoatCharacter = GoatCharacter.seedRandoms
    var hiddenPlaces: Set<String> = []
    var heckling = true
    /// Whether the race screen shows each roll of the die as it is run.
    var showDice = false
    /// Whether the winner is decided by how many phones picked each goat, and how.
    var byPicks: PickFix = .none
    /// Whether races are picked to come down to the wire (`Rigging.race(tight:)`).
    var tightRace = false
    /// Stage a late pass in the animation without changing the result.
    var comebackFinish = false
    /// What guests pick on their phones: the winner, or an exacta, trifecta or superfecta.
    var pickKind: PickKind = .win
    /// What getting only the front of an exacta, trifecta or superfecta right wins: the winner
    /// only, the first two, the first three. Blank: nothing. The whole pick right wins `prize`.
    var lesserPrizes = ["", "", ""]
    /// What the next race is for. Blank means `fallbackPrize`.
    var prize = ""
    /// Prizes staff keep on hand, to switch between without typing.
    var prizes: [String] = RaceSettings.starterPrizes
    /// Shown on the Ready screen next to the QR code, so people know which network to join. Optional.
    var wifiName = ""
    /// One pick per network address per race, so one person can't back every goat from eight
    /// browser tabs. Turn off if the Wi-Fi makes every phone look like the same address.
    var onePickPerAddress = true
    /// Whose place this is: name, look, tone, signs.
    var venue = Venue()
    /// How this place runs the game.
    var rules = HouseRules()
    /// How the race sounds: the crowd and bell, and who calls it.
    var call = RaceCallSettings()

    init() {}

    /// A clean slate for another bar or restaurant: its name on everything, no cast yet (so the
    /// lanes are filled by generic goats), the course signs made generic, the jokes kept clean
    /// until someone decides otherwise.
    static func newVenue(named name: String) -> RaceSettings {
        var fresh = RaceSettings()
        fresh.cast = []
        fresh.randoms = .genericRandoms
        fresh.venue.name = name
        fresh.venue.tagline = ""
        fresh.venue.logo = .lettered
        fresh.venue.tone = .clean
        fresh.venue.signs = genericSigns
        return fresh.sanitized()
    }

    /// What the spots along the course say when the venue is not in Narragansett.
    static let genericSigns: [String: Venue.Sign] = [
        "OceanMist": Venue.Sign(title: "THE BEACH BAR", subtitle: "LIVE MUSIC"),
        "Iggys": Venue.Sign(title: "THE CLAM SHACK", subtitle: "CHOWDER & DOUGHBOYS"),
        "CharlieOs": Venue.Sign(title: "THE TAVERN", subtitle: "COLD BEER  •  HOT WINGS"),
        "OldMountainLanes": Venue.Sign(title: "BOWLING LANES", subtitle: "BOWLING  •  ARCADE"),
        "BobbyGs": Venue.Sign(title: "Karaoke Bar", subtitle: "KARAOKE TONITE"),
    ]

    // Decoded field by field: anything missing keeps its default (for the cast, the seed).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cast = try c.decodeIfPresent([GoatCharacter].self, forKey: .cast) ?? GoatCharacter.seedCast
        randoms = try c.decodeIfPresent(GoatCharacter.self, forKey: .randoms) ?? GoatCharacter.seedRandoms
        hiddenPlaces = try c.decodeIfPresent(Set<String>.self, forKey: .hiddenPlaces) ?? []
        heckling = try c.decodeIfPresent(Bool.self, forKey: .heckling) ?? true
        showDice = try c.decodeIfPresent(Bool.self, forKey: .showDice) ?? false
        byPicks = (try? c.decodeIfPresent(PickFix.self, forKey: .byPicks)) ?? .none
        tightRace = try c.decodeIfPresent(Bool.self, forKey: .tightRace) ?? false
        comebackFinish = try c.decodeIfPresent(Bool.self, forKey: .comebackFinish) ?? false
        pickKind = (try? c.decodeIfPresent(PickKind.self, forKey: .pickKind)) ?? .win
        lesserPrizes = (try? c.decodeIfPresent([String].self, forKey: .lesserPrizes)) ?? ["", "", ""]
        prize = try c.decodeIfPresent(String.self, forKey: .prize) ?? ""
        prizes = try c.decodeIfPresent([String].self, forKey: .prizes) ?? Self.starterPrizes
        wifiName = try c.decodeIfPresent(String.self, forKey: .wifiName) ?? ""
        onePickPerAddress = try c.decodeIfPresent(Bool.self, forKey: .onePickPerAddress) ?? true
        venue = try c.decodeIfPresent(Venue.self, forKey: .venue) ?? Venue()
        rules = try c.decodeIfPresent(HouseRules.self, forKey: .rules) ?? HouseRules()
        call = try c.decodeIfPresent(RaceCallSettings.self, forKey: .call) ?? RaceCallSettings()
    }

    /// The cast, then the randoms.
    var everyone: [GoatCharacter] { cast + [randoms] }

    func character(_ id: String) -> GoatCharacter? {
        everyone.first { $0.id == id }
    }

    func odds(for id: String) -> Odds {
        character(id)?.odds ?? .fair
    }

    /// Changes one character in place. Call `sanitized()` afterwards if the change was typed in.
    mutating func edit(_ id: String, _ change: (inout GoatCharacter) -> Void) {
        if id == GoatCharacter.randomsID {
            change(&randoms)
        } else if let index = cast.firstIndex(where: { $0.id == id }) {
            change(&cast[index])
        }
    }

    /// What a lineup is drawn from. Odds are left out: tilting a race does not change who is in it.
    var lineupInputs: [GoatCharacter] {
        everyone.map { character in
            var copy = character
            copy.odds = .fair
            return copy
        }
    }

    var prizeHeadline: String {
        let custom = prize.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? fallbackPrize : custom
    }

    /// What phones pick in the next race. A paper ticket carries one number, so there it is the winner.
    var picking: PickKind { rules.entry == .tickets ? .win : pickKind }

    /// The prizes in a race of this kind, best first. A level that wins nothing is left out.
    static func tiers(_ kind: PickKind, prize: String, lesser: [String]) -> [PrizeTier] {
        stride(from: kind.places, through: 1, by: -1).compactMap { right in
            let wins = right == kind.places ? prize : right <= lesser.count ? lesser[right - 1] : ""
            return wins.isEmpty ? nil : PrizeTier(right: right, name: kind.tierName(right), prize: wins)
        }
    }

    /// The prize shown when staff have not typed one.
    var fallbackPrize: String { venue.isHouse ? Self.defaultPrize : "$25 Gift Card" }

    /// What the prize pickers offer: the standing prize, the saved ones, and the current one if
    /// it is neither.
    var prizeChoices: [String] {
        var seen: Set<String> = []
        return ([fallbackPrize] + prizes + [prizeHeadline]).filter { seen.insert($0.lowercased()).inserted }
    }

    /// Makes `text` the prize. `keep` also puts it on the saved list, as typing a new one does.
    mutating func choosePrize(_ text: String, keep: Bool = false) {
        guard let wanted = Self.clip(text, to: Self.maxPrizeLength) else { return }
        let standing = wanted.caseInsensitiveCompare(fallbackPrize) == .orderedSame
        prize = standing ? "" : wanted
        if keep, !standing, !prizes.contains(where: { $0.caseInsensitiveCompare(wanted) == .orderedSame }) {
            prizes.append(wanted)
            if prizes.count > Self.maxPrizes { prizes.removeFirst(prizes.count - Self.maxPrizes) }
        }
    }

    /// Takes a prize off the saved list. If it was the current one, the standing prize is back.
    mutating func removePrize(_ text: String) {
        prizes.removeAll { $0.caseInsensitiveCompare(text) == .orderedSame }
        if prize.caseInsensitiveCompare(text) == .orderedSame { prize = "" }
    }

    /// What a spot on the course is called in the Back Office.
    func placeName(_ id: String) -> String {
        Scenery.spot(id)?.label ?? id
    }

    // MARK: Cleaning up what was typed or posted

    /// A copy that is safe to keep, whatever it was typed or posted as: ids made unique, text
    /// trimmed to what fits on screen, duplicates and unknown places dropped, lists capped.
    func sanitized() -> RaceSettings {
        var clean = RaceSettings()
        var ids: Set<String> = [GoatCharacter.randomsID]
        var names: Set<String> = []
        clean.cast = cast.prefix(Self.maxCast).map { Self.tidied($0, asRandoms: false, ids: &ids, names: &names) }
        clean.randoms = Self.tidied(randoms, asRandoms: true, ids: &ids, names: &names)
        clean.hiddenPlaces = hiddenPlaces.intersection(Self.places.map(\.id))
        clean.heckling = heckling
        clean.showDice = showDice
        clean.byPicks = byPicks
        clean.tightRace = tightRace
        clean.comebackFinish = comebackFinish
        clean.pickKind = pickKind
        clean.lesserPrizes = (0..<3).map { $0 < lesserPrizes.count ? Self.clip(lesserPrizes[$0], to: Self.maxPrizeLength) ?? "" : "" }
        clean.prize = Self.clip(prize, to: Self.maxPrizeLength) ?? ""
        var listed: Set<String> = []
        clean.prizes = Array(prizes.compactMap { Self.clip($0, to: Self.maxPrizeLength) }
            .filter { listed.insert($0.lowercased()).inserted }.prefix(Self.maxPrizes))
        clean.wifiName = Self.clip(wifiName, to: 32) ?? ""
        clean.onePickPerAddress = onePickPerAddress
        clean.venue = venue.sanitized()
        clean.rules = rules.sanitized()
        clean.call = call.sanitized()
        return clean
    }

    private static func tidied(_ raw: GoatCharacter, asRandoms: Bool, ids: inout Set<String>, names: inout Set<String>) -> GoatCharacter {
        var character = raw
        if asRandoms {
            character.id = GoatCharacter.randomsID
            character.name = GoatCharacter.seedRandoms.name
        } else {
            let base = String(raw.id.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }.prefix(24))
            var id = base.isEmpty ? "goat" : base
            var copy = 2
            while ids.contains(id) {
                id = "\(base.isEmpty ? "goat" : base)-\(copy)"
                copy += 1
            }
            ids.insert(id)
            character.id = id
            character.name = clip(raw.name, to: maxWhoLength) ?? "New goat"
        }
        // A goat name belongs to one character only, so two goats can never share one.
        character.names = distinct(raw.names.compactMap(cleanName), seen: &names, limit: maxNames)
        var taglines: Set<String> = []
        character.taglines = distinct(raw.taglines.compactMap { clip($0, to: maxTaglineLength) }, seen: &taglines, limit: maxTaglines)
        var lines: [String: [String]] = [:]
        for moment in RaceCommentary.Moment.allCases {
            var seen: Set<String> = []
            let kept = distinct((raw.lines[moment.rawValue] ?? []).compactMap { clip($0, to: maxLineLength) }, seen: &seen, limit: maxLines)
            if !kept.isEmpty { lines[moment.rawValue] = kept }
        }
        character.lines = lines
        character.heckle = min(max(raw.heckle, 1), 5)
        return character
    }

    private static func distinct(_ items: [String], seen: inout Set<String>, limit: Int) -> [String] {
        var kept: [String] = []
        for item in items where kept.count < limit && !seen.contains(item) {
            seen.insert(item)
            kept.append(item)
        }
        return kept
    }

    /// A goat name as it will be shown, or nil if nothing is left of it.
    static func cleanName(_ raw: String) -> String? {
        clip(raw, to: maxNameLength)
    }

    /// One line of plain text, no longer than `limit`: no control characters, single spaces.
    static func clip(_ text: String, to limit: Int) -> String? {
        let junk = CharacterSet.controlCharacters.union(.newlines)
        let plain = String(String.UnicodeScalarView(text.unicodeScalars.map { junk.contains($0) ? " " : $0 }))
        let line = plain.split(separator: " ").joined(separator: " ")
        let clipped = String(line.prefix(limit)).trimmingCharacters(in: .whitespaces)
        return clipped.isEmpty ? nil : clipped
    }
}

/// What staff may do through the public address (the relay), where anyone on the internet can
/// knock. The codes are six digits, so the door is opened only as far as the venue needs.
enum OutsideStaff: String, CaseIterable, Identifiable {
    /// The staff page works on the TV's own network only.
    case nobody
    /// Running the night: the next race, starting it, coupons. Either code gets this much and no more.
    case bartender
    /// The admin code opens every setting from anywhere, sign-ups included.
    case everything

    var id: String { rawValue }
    var label: String {
        switch self {
        case .nobody: "Nothing"
        case .bartender: "Races and coupons"
        case .everything: "Every setting"
        }
    }
}

@Observable
final class SettingsStore {
    static let shared = SettingsStore()

    var settings: RaceSettings {
        didSet { save() }
    }

    /// Whether the app serves its settings page and API on the local network (`SettingsServer`).
    var webEnabled: Bool {
        didSet { defaults.set(webEnabled, forKey: Self.webKey) }
    }

    /// The public address phones use where they can't join the TV's own network: a relay on the
    /// internet that this Apple TV connects out to (`RelayLink`). "" for none. Belongs to this
    /// Apple TV, not to the venue's profile.
    var relayAddress: String {
        didSet { defaults.set(relayAddress, forKey: Self.relayKey) }
    }
    /// The address as it will be used, or nil if there is none or it isn't one.
    var relay: RelayAddress? { RelayAddress(relayAddress) }

    /// How much of the staff page works through the public address.
    var outsideStaff: OutsideStaff {
        didSet { defaults.set(outsideStaff.rawValue, forKey: Self.outsideStaffKey) }
    }

    /// The admin code: what a phone has to present before it may read or change anything. Shown on the TV.
    private(set) var accessCode: String
    /// The bartender code: enough to set up and start the next race and to redeem coupons, and
    /// nothing else. For whoever runs the night without running the place.
    private(set) var staffCode: String

    private let defaults: UserDefaults
    private static let key = "raceSettings.v2"
    private static let webKey = "settingsWeb.enabled"
    private static let codeKey = "settingsWeb.code"
    private static let staffCodeKey = "settingsWeb.staffCode"
    private static let relayKey = "relay.address"
    private static let outsideStaffKey = "relay.staff"

    /// Changes one character, then cleans up, as every edit from the TV does.
    func change(_ id: String, _ edit: (inout GoatCharacter) -> Void) {
        var next = settings
        next.edit(id, edit)
        settings = next.sanitized()
    }

    /// Adds a blank character to the cast and returns its id, or nil if the cast is full.
    @discardableResult
    func addCharacter() -> String? {
        guard settings.cast.count < RaceSettings.maxCast else { return nil }
        var next = settings
        next.cast.append(GoatCharacter(id: "", name: "New goat"))
        next = next.sanitized()
        settings = next
        return next.cast.last?.id
    }

    func removeCharacter(_ id: String) {
        settings.cast.removeAll { $0.id == id }
    }

    /// Throws away the old access code, locking out every phone that has it.
    func newAccessCode() {
        accessCode = Self.randomCode(not: staffCode)
        defaults.set(accessCode, forKey: Self.codeKey)
    }

    /// Throws away the old bartender code, locking out every phone that has it.
    func newStaffCode() {
        staffCode = Self.randomCode(not: accessCode)
        defaults.set(staffCode, forKey: Self.staffCodeKey)
    }

    /// Six digits, and never the other code: which one a phone typed says what it may do.
    private static func randomCode(not other: String = "") -> String {
        var rng = SystemRandomNumberGenerator()
        while true {
            let code = String(format: "%06d", Int.random(in: 0..<1_000_000, using: &rng))
            if code != other { return code }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        webEnabled = defaults.object(forKey: Self.webKey) as? Bool ?? true
        relayAddress = defaults.string(forKey: Self.relayKey) ?? ""
        outsideStaff = OutsideStaff(rawValue: defaults.string(forKey: Self.outsideStaffKey) ?? "") ?? .bartender
        let admin: String
        if let saved = defaults.string(forKey: Self.codeKey), saved.count == 6 {
            admin = saved
        } else {
            admin = Self.randomCode()
            defaults.set(admin, forKey: Self.codeKey)
        }
        accessCode = admin
        if let saved = defaults.string(forKey: Self.staffCodeKey), saved.count == 6, saved != admin {
            staffCode = saved
        } else {
            let fresh = Self.randomCode(not: admin)
            defaults.set(fresh, forKey: Self.staffCodeKey)
            staffCode = fresh
        }
        if let data = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode(RaceSettings.self, from: data) {
            settings = saved
        } else {
            settings = RaceSettings()
        }
        // The app first shipped with the Boon Street team as its cast. A TV that still has any of
        // them gets the seed cast in their place, once; whatever staff added themselves is kept.
        let seeded = defaults.integer(forKey: Self.seedKey)
        if seeded < Self.seedVersion {
            defaults.set(Self.seedVersion, forKey: Self.seedKey)
            var changed = false
            let kept = settings.cast.filter { !GoatCharacter.firstSeedIDs.contains($0.id) }
            if seeded < 2, kept.count < settings.cast.count {
                let taken = Set(kept.map(\.id))
                settings.cast = Array((GoatCharacter.seedCast.filter { !taken.contains($0.id) } + kept).prefix(RaceSettings.maxCast))
                changed = true
            }
            // The seed names were jokes; now they are racehorse names. A TV still running under
            // the old ones gets the new, once. Names staff typed themselves are kept.
            if GoatNames.refresh(&settings) { changed = true }
            if changed {
                settings = settings.sanitized()
                save()
            }
        }
    }

    private static let seedKey = "settings.seedVersion"
    private static let seedVersion = 3

    private func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

/// Tilting a race towards or away from a character.
///
/// The rig follows the *character*, never the ticket number. Whenever a rig is on, numbers are
/// dealt to the characters at the off (`redeal`), so before the race nobody can know which number
/// the rigged goat will carry, and every ticket number still wins exactly one race in eight.
enum Rigging {
    static func isActive(_ settings: RaceSettings) -> Bool {
        settings.everyone.contains { $0.odds != .fair }
    }

    /// The same goats, with the numbers (and so the colours) dealt afresh.
    static func redeal<R: RandomNumberGenerator>(_ lineup: [Goat], using rng: inout R) -> [Goat] {
        lineup.shuffled(using: &rng).enumerated().map { index, goat in
            Goat(number: index + 1, name: goat.name, color: Theme.goatColors[index % Theme.goatColors.count],
                 character: goat.character, tagline: goat.tagline)
        }
    }

    /// Index of the goat that should win, or nil to leave it to the dice.
    static func chooseWinner<R: RandomNumberGenerator>(in lineup: [Goat], settings: RaceSettings, using rng: inout R) -> Int? {
        guard isActive(settings) else { return nil }
        // Odds are read from the settings as they are now, not as they were when the lineup was drawn.
        let certain = lineup.indices.filter { settings.odds(for: lineup[$0].character.id) == .alwaysWins }
        if let pick = certain.randomElement(using: &rng) { return pick }
        let weights = lineup.map { settings.odds(for: $0.character.id).weight }
        let total = weights.reduce(0, +)
        guard total > 0 else { return nil }   // everybody "can't win": ignore the lot
        var roll = Double.random(in: 0..<total, using: &rng)
        for (index, weight) in weights.enumerated() {
            if roll < weight { return index }
            roll -= weight
        }
        return lineup.indices.last
    }

    /// The number that wins when the picks decide it, or nil to leave it to the dice: the rule
    /// is off, or nobody picked. Only goats somebody picked are in it, so somebody always wins
    /// the prize. Goats level on picks are split by chance.
    static func winner<R: RandomNumberGenerator>(by rule: RaceSettings.PickFix, picks: [Int], using rng: inout R) -> Int? {
        guard rule != .none else { return nil }
        var counts: [Int: Int] = [:]
        for number in picks { counts[number, default: 0] += 1 }
        // Shuffled first and then sorted by count alone, so chance decides between equals.
        let ranked = counts.keys.sorted().shuffled(using: &rng).sorted { counts[$0, default: 0] < counts[$1, default: 0] }
        guard let fewest = ranked.first, let most = ranked.last else { return nil }
        switch rule {
        case .none: return nil
        case .fewest: return fewest
        case .most: return most
        case .middle:
            // An even field has two in the middle: one of them, by chance.
            let upper = ranked.count / 2
            return ranked.count.isMultiple(of: 2) && Bool.random(using: &rng) ? ranked[upper - 1] : ranked[upper]
        }
    }

    /// A real dice race, re-rolled until the chosen goat wins it. The result is an ordinary
    /// `RaceResult` (its seed replays it exactly), marked as rigged in the history.
    ///
    /// `tight` asks for a finish that comes down to the wire: of a batch of real races (all won
    /// by the chosen goat, if one is chosen) the closest is the one that is run. It does not
    /// change who wins: with no goat chosen every goat is still as likely as any other.
    static func race(config: RaceConfig, winner: Int?, tight: Bool = false, note: String? = nil, attempts: Int = 4000) -> RaceResult {
        var result = roll(config)
        var tries = 1
        while let winner, result.winnerIndex != winner, tries < attempts {
            result = roll(config)
            tries += 1
        }
        if tight, winner == nil || result.winnerIndex == winner {
            var best = closeness(of: result), kept = 1
            while kept < tightField, tries < attempts {
                let other = roll(config)
                tries += 1
                guard winner == nil || other.winnerIndex == winner else { continue }
                kept += 1
                let score = closeness(of: other)
                if score > best { best = score; result = other }
            }
        }
        if winner != nil {
            result.rigNote = (note ?? "rigged") + (tight ? "; tight race" : "")
        } else if tight {
            result.rigNote = "tight race"
        }
        return result
    }

    /// How many races a tight race is the closest of.
    static let tightField = 40

    /// How close a race looks on screen, from the way `RaceTimeline` draws it: higher is closer.
    /// What counts most is the winner's margin at the wire, then how level it was coming into
    /// the last of the stretch, then how many others are right there at the finish.
    static func closeness(of result: RaceResult) -> Double {
        let timeline = RaceTimeline(result: result, courseLength: 240)
        let winner = result.winnerIndex
        func lead(at share: Double) -> (margin: Double, near: Int) {
            let places = timeline.distances(at: timeline.duration * share)
            let others = places.enumerated().filter { $0.offset != winner }.map(\.element)
            let front = max(places[winner], others.max() ?? 0)
            // Within a furlong of the front, as drawn.
            return (places[winner] - (others.max() ?? 0), others.filter { front - $0 < 3 }.count)
        }
        let wire = lead(at: 1), late = lead(at: 0.93), turn = lead(at: 0.84)
        return -3 * wire.margin - abs(late.margin) - 0.5 * abs(turn.margin) + 0.4 * Double(min(wire.near, 3))
            + (late.margin < 0 ? 1 : 0)   // the winner still had it to do: a finish won at the line
    }

    private static func roll(_ config: RaceConfig) -> RaceResult {
        var rng = SeededRNG()
        return RaceEngine(config: config).simulate(rng: &rng)
    }

    /// For the history file: what was switched on.
    static func note(for settings: RaceSettings) -> String {
        let parts = settings.everyone.compactMap { character -> String? in
            character.odds == .fair ? nil : "\(character.name)=\(character.odds.rawValue)"
        }
        return "rigged: " + parts.joined(separator: ", ")
    }
}
