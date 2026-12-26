import Foundation
import Observation

/// A prize won on a phone. The code is what staff check and redeem in the Back Office.
struct Coupon: Codable, Equatable, Identifiable {
    let code: String
    /// The phone it belongs to (the random id that phone's browser keeps). Never shown to staff.
    let player: String
    let prize: String
    let goatNumber: Int
    let goatName: String
    let issuedAt: Date
    var redeemedAt: Date?
    /// After this it can no longer be redeemed. Nil (coupons from an older build): never expires.
    var expiresAt: Date?
    /// What won it, in a race with more than one goat to pick: "Trifecta 3-5-1", "First two 3-5".
    /// Nil for a single pick, where the goat says it all.
    var call: String?

    var id: String { code }

    func isExpired(at now: Date) -> Bool {
        redeemedAt == nil && expiresAt.map { now >= $0 } == true
    }
}

/// Who has picked which goat for the race about to run, and the coupons won so far.
///
/// Phones pick a goat *number* while the Ready screen is up. When the race starts picks close;
/// when the Winner screen appears, every phone on the winning number gets a coupon. Main thread only.
@Observable
final class PickRoom {
    static let shared = PickRoom(file: PickRoom.couponFile)

    enum Phase: Equatable {
        case idle                     // nothing called yet: the TV shows the logo, and there is nothing to pick
        case open                     // called to the post: picks welcome
        case racing                   // picks closed; nobody is told the result yet
        case finished(winner: Int)    // Winner screen
    }

    enum Refusal: Equatable {
        case closed, staleRound, noSuchGoat, anotherPhoneHere, full, badPlayer, badOrder
    }

    /// One level of prize in the last finished race: how many phones had it, and how many got a coupon.
    struct Payout: Equatable {
        let right: Int
        let name: String
        let prize: String
        let phones: Int
        let coupons: Int
    }

    enum Redemption: Equatable {
        case redeemed(Coupon), alreadyRedeemed(Coupon), expired(Coupon), unknown
    }

    static let maxPlayers = 400
    /// Unredeemed coupons are kept this long, then dropped.
    static let keepDays = 30

    private(set) var round = 0
    private(set) var phase: Phase = .open
    /// The lineup as it stands, so phones can be shown who is running under which number.
    private(set) var goats: [Goat] = []
    /// Phone id → goat number, for this round only.
    private(set) var picks: [String: Int] = [:]
    /// Phone id → the goats it picked to finish first, second and so on. One number in a
    /// single-pick race; `picks` is always the first of them.
    private(set) var orders: [String: [Int]] = [:]
    /// What phones were picking in the race now running or just finished, and what the lesser
    /// levels win (`RaceSettings.lesserPrizes`). Fixed at the off, like the prize.
    private(set) var kind: RaceSettings.PickKind = .win
    private(set) var lesser: [String] = []
    /// The last finished race: the numbers that filled the places that were picked, what each
    /// level paid, and how many each phone had right from the front.
    private(set) var lastPlacings: [Int] = []
    private(set) var lastPayouts: [Payout] = []
    private(set) var lastRight: [String: Int] = [:]
    private(set) var coupons: [Coupon] = []
    /// How many coupons the last finished race handed out.
    private(set) var lastWinners = 0
    /// How many phones had picked the winner of the last finished race (more than `lastWinners`
    /// when the house rules draw only some of them for the prize).
    private(set) var lastBackers = 0
    /// The phones that got a coupon from the last finished race.
    private(set) var lastDrawn: Set<String> = []
    /// When the next race starts on its own, if the house rules run races on a schedule.
    var startsAt: Date?
    /// A goat (by name) that staff have fixed to win the race on the Ready screen: this race only.
    private(set) var fixedWinner: String?
    /// Something staff asked for from a phone, and when. The app acts on it within a second or
    /// two; one it could not act on in that time (the Back Office is open on the TV) lapses.
    enum Remote: Equatable { case start, ready }
    private(set) var asked: (what: Remote, at: Date)?
    static let askLapses = 6.0

    /// What the race now running (or just finished) is for. Fixed at the off, so changing the
    /// prize in the Back Office during a race counts from the next one. Nil on the Ready screen.
    private(set) var prize: String?

    @ObservationIgnored private var addresses: [String: String] = [:]   // network address → phone id
    @ObservationIgnored private let file: URL?

    static var couponFile: URL? {
        let folder = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return folder?.appendingPathComponent("coupons.json")
    }

    /// `file` is where coupons are kept between launches; nil keeps them in memory only.
    init(file: URL? = nil) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Coupon].self, from: data) {
            coupons = saved
        }
    }

    // MARK: The race, as the app drives it

    /// No race is called: the TV shows the logo until staff call one. `goats` are who will run
    /// in it, so staff can see the field (and fix it) before they do.
    func rest(with goats: [Goat]) {
        phase = .idle
        fixedWinner = nil
        asked = nil
        startsAt = nil
        prize = nil
        self.goats = goats
    }

    /// A race is called to the post: everybody picks again.
    func open(with goats: [Goat]) {
        let fixed = phase == .idle ? fixedWinner : nil   // a fix made before the call still stands
        round += 1
        phase = .open
        fixedWinner = fixed.flatMap { name in goats.contains { $0.name == name } ? name : nil }
        asked = nil
        prize = nil
        picks = [:]
        orders = [:]
        addresses = [:]
        self.goats = goats
    }

    /// The lineup changed (new names, or numbers dealt at the off). Picks stay on their numbers.
    func show(_ goats: [Goat]) {
        self.goats = goats
        // A fix is on a goat by name: if that goat is no longer in the field, there is no fix.
        if let fixedWinner, phase == .open || phase == .idle, !goats.contains(where: { $0.name == fixedWinner }) { self.fixedWinner = nil }
        // A smaller field than the one somebody picked from: a pick on a number that is gone is no pick.
        if orders.values.contains(where: { $0.contains { $0 > goats.count } }) {
            orders = orders.filter { !$0.value.contains { $0 > goats.count } }
            picks = picks.filter { orders[$0.key] != nil }
        }
    }

    /// Staff fix the next race for a goat in the lineup, or (nil) leave it to the dice again.
    /// False if there is no such goat or the race has already started.
    @discardableResult
    func fix(winner name: String?) -> Bool {
        guard phase == .open || phase == .idle else { return false }
        guard let name else { fixedWinner = nil; return true }
        guard goats.contains(where: { $0.name == name }) else { return false }
        fixedWinner = name
        return true
    }

    /// Staff ask, from a phone, for the race to start or for the start screen to come back.
    /// False if that makes no sense right now.
    @discardableResult
    func ask(_ what: Remote, now: Date = Date()) -> Bool {
        switch (what, phase) {
        // Start: call the race to the post, or (once it is called) send them off now.
        case (.start, .idle), (.start, .open), (.start, .finished), (.ready, .finished): asked = (what, now); return true
        default: return false
        }
    }

    /// What staff asked for and the app has not done yet, if it was asked recently enough to still happen.
    func waiting(now: Date = Date()) -> Remote? {
        guard let asked, now.timeIntervalSince(asked.at) <= Self.askLapses else { return nil }
        return asked.what
    }

    /// What staff asked for, once: nil if nothing, or if it was asked too long ago to be meant still.
    func takeAsk(now: Date = Date()) -> Remote? {
        guard let asked else { return nil }
        self.asked = nil
        return now.timeIntervalSince(asked.at) <= Self.askLapses ? asked.what : nil
    }

    /// The race has started: no more picks, and what it is for no longer changes.
    func close(prize: String? = nil, kind: RaceSettings.PickKind = .win, lesser: [String] = []) {
        startsAt = nil
        fixedWinner = nil
        guard phase == .open else { return }
        phase = .racing
        self.prize = prize
        self.kind = kind
        self.lesser = lesser
    }

    /// The Winner screen is up: the phones on the winning number get a coupon for `prize`. With
    /// `limit` above zero only that many of them do, drawn at random. Coupons last `hours`.
    ///
    /// `placings` are the numbers in finishing order, winner first. In an exacta, trifecta or
    /// superfecta a phone is paid for as many of its picks as are right counting from the winner:
    /// all of them wins `prize`, fewer wins what that level is set to (often nothing). One coupon
    /// a phone, for the best it did; `limit` is per level.
    func settle(winner number: Int, prize: String, limit: Int = 0, hours: Int = 720, now: Date = Date(), placings: [Int] = []) {
        var rng = SystemRandomNumberGenerator()
        settle(winner: number, prize: prize, limit: limit, hours: hours, now: now, placings: placings, using: &rng)
    }

    func settle<R: RandomNumberGenerator>(winner number: Int, prize: String, limit: Int, hours: Int, now: Date, placings: [Int] = [],
                                          using rng: inout R) {
        if case .finished = phase { return }
        let name = goats.first { $0.number == number }?.name ?? "Goat #\(number)"
        let order = placings.first == number ? placings : [number]
        // A race of four goats has four places; a result that names fewer pays on what it names.
        let places = min(kind.places, order.count)
        var right: [String: Int] = [:]
        for (player, first) in picks {
            let chosen = orders[player] ?? [first]
            var count = 0
            while count < min(chosen.count, places), chosen[count] == order[count] { count += 1 }
            if count > 0 { right[player] = count }
        }
        var drawn: Set<String> = []
        var payouts: [Payout] = []
        for level in stride(from: places, through: 1, by: -1) {
            let wins = level == places ? prize : level <= lesser.count ? lesser[level - 1] : ""
            guard !wins.isEmpty else { continue }
            let phones = right.filter { $0.value == level }.keys.sorted()
            let winners = limit > 0 ? Array(phones.shuffled(using: &rng).prefix(limit)).sorted() : phones
            let levelName = places == kind.places ? kind.tierName(level) : RaceSettings.PickKind.win.name
            let call = kind == .win ? nil : levelName + " " + order.prefix(level).map(String.init).joined(separator: "-")
            for player in winners {
                coupons.append(Coupon(code: newCode(), player: player, prize: wins, goatNumber: number, goatName: name,
                                      issuedAt: now, expiresAt: now.addingTimeInterval(Double(hours) * 3600), call: call))
            }
            drawn.formUnion(winners)
            payouts.append(Payout(right: level, name: levelName, prize: wins, phones: phones.count, coupons: winners.count))
        }
        lastBackers = picks.values.filter { $0 == number }.count
        lastWinners = drawn.count
        lastDrawn = drawn
        lastPlacings = Array(order.prefix(places))
        lastPayouts = payouts
        lastRight = right
        phase = .finished(winner: number)
        // Tidy up: nothing older than `keepDays`, nothing that ran out more than a day ago.
        coupons.removeAll { coupon in
            now.timeIntervalSince(coupon.issuedAt) > Double(Self.keepDays) * 86_400
                || (coupon.redeemedAt == nil && coupon.expiresAt.map { now.timeIntervalSince($0) > 86_400 } == true)
        }
        save()
    }

    // MARK: Phones

    /// A phone's id is made up by its browser; this only checks it looks like one.
    static func isValid(player: String) -> Bool {
        (16...64).contains(player.count) && player.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    /// Records (or changes) a phone's pick. `address` is the phone's network address when picks are
    /// limited to one per address, nil when they are not. Returns why not, or nil if it was taken.
    func pick(player: String, address: String?, number: Int, round: Int) -> Refusal? {
        pick(player: player, address: address, numbers: [number], round: round)
    }

    /// The same for a pick of several goats in finishing order: first, second and so on, no goat twice.
    func pick(player: String, address: String?, numbers: [Int], round: Int) -> Refusal? {
        guard Self.isValid(player: player) else { return .badPlayer }
        guard round == self.round else { return .staleRound }
        guard phase == .open else { return .closed }
        guard let first = numbers.first, numbers.count <= RaceSettings.PickKind.superfecta.places,
              Set(numbers).count == numbers.count else { return .badOrder }
        guard numbers.allSatisfy({ number in goats.contains { $0.number == number } }) else { return .noSuchGoat }
        if picks[player] == nil {
            guard picks.count < Self.maxPlayers else { return .full }
            if let address, let other = addresses[address], other != player { return .anotherPhoneHere }
        }
        if let address { addresses[address] = player }
        picks[player] = first
        orders[player] = numbers
        return nil
    }

    func backers(of number: Int) -> Int {
        picks.values.filter { $0 == number }.count
    }

    /// What a phone should be shown: its coupons still to use, and those redeemed or run out in
    /// the last few hours.
    func coupons(for player: String, now: Date = Date()) -> [Coupon] {
        coupons.filter { coupon in
            guard coupon.player == player else { return false }
            if let redeemed = coupon.redeemedAt { return now.timeIntervalSince(redeemed) < 6 * 3600 }
            if let expires = coupon.expiresAt { return now.timeIntervalSince(expires) < 6 * 3600 }
            return true
        }
        .sorted { $0.issuedAt > $1.issuedAt }
    }

    // MARK: Staff

    var unredeemed: [Coupon] { unredeemed(at: Date()) }

    /// Coupons that can still be redeemed.
    func unredeemed(at now: Date) -> [Coupon] {
        coupons.filter { $0.redeemedAt == nil && !$0.isExpired(at: now) }.sorted { $0.issuedAt > $1.issuedAt }
    }

    func redeem(code: String, now: Date = Date()) -> Redemption {
        let wanted = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let index = coupons.firstIndex(where: { $0.code == wanted }) else { return .unknown }
        if coupons[index].redeemedAt != nil { return .alreadyRedeemed(coupons[index]) }
        if coupons[index].isExpired(at: now) { return .expired(coupons[index]) }
        coupons[index].redeemedAt = now
        save()
        return .redeemed(coupons[index])
    }

    /// The winner redeeming it on their own phone, at the bar: only a coupon that is on that phone.
    /// Anyone else's code is answered like one that doesn't exist.
    func redeem(code: String, player: String, now: Date = Date()) -> Redemption {
        let wanted = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard coupons.contains(where: { $0.code == wanted && $0.player == player }) else { return .unknown }
        return redeem(code: wanted, now: now)
    }

    // MARK: Private

    /// What coupon codes are made of: nothing that is hard to tell apart across a bar (no 0/O, 1/I/L).
    static let codeAlphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

    /// Whether this could be a coupon's code: says nothing about whether there is such a coupon.
    static func isCouponCode(_ text: String) -> Bool {
        text.count == 6 && text.allSatisfy { codeAlphabet.contains($0) }
    }

    /// Six characters that are hard to misread across a bar.
    private func newCode() -> String {
        let alphabet = Array(Self.codeAlphabet)
        var rng = SystemRandomNumberGenerator()
        while true {
            let code = String((0..<6).map { _ in alphabet.randomElement(using: &rng)! })
            if !coupons.contains(where: { $0.code == code }) { return code }
        }
    }

    private func save() {
        guard let file, let data = try? JSONEncoder().encode(coupons) else { return }
        try? data.write(to: file, options: .atomic)
    }
}
