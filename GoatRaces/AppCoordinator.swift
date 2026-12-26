import Foundation
import Observation

@Observable
final class AppCoordinator {
    enum Phase: Equatable {
        /// Nothing called: the logo is up until staff call a race to the post.
        case idle
        /// Called to the post: the start screen, with the code to scan and the clock running.
        case ready
        case racing(RaceResult)
        case winner(RaceResult)
    }

    /// How the race itself is drawn. The outcome is identical either way.
    enum RaceStyle {
        case scene3D   // SceneKit beach course (RaceView)
        case flat      // original 2D lanes (FlatRaceView)
    }

    var phase: Phase = .idle
    var config: RaceConfig = .standard
    var raceStyle: RaceStyle = .scene3D
    /// Who is running under which number. Redrawn for every race; shown on the Ready screen first.
    private(set) var lineup: [Goat] = [] {
        didSet { room.show(lineup) }
    }

    private let history: RaceHistory
    let settings: SettingsStore
    /// Phones picking goats for the next race, and the coupons they win.
    let room: PickRoom

    init(history: RaceHistory = RaceHistory(), settings: SettingsStore = .shared, room: PickRoom = .shared) {
        self.history = history
        self.settings = settings
        self.room = room
        lineup = Goat.lineup(settings: settings.settings)   // this house's cast and field, not another store's
        rest()
    }

    /// Between races. A house that runs races on a schedule goes straight to the post for the
    /// next one; any other waits on the logo until staff call it.
    private func rest(now: Date = Date()) {
        if settings.settings.rules.raceEveryMinutes > 0 {
            room.open(with: lineup)
            phase = .ready
            scheduleNextRace(now: now)
        } else {
            room.rest(with: lineup)
            phase = .idle
        }
    }

    /// Staff call the race to the post: the bugle, the start screen with the code to scan, and
    /// (unless the house starts races by hand) a clock that starts the race when it runs out.
    func callToPost(now: Date = Date()) {
        guard phase == .idle else { return }
        room.open(with: lineup)
        phase = .ready
        scheduleNextRace(now: now)
    }

    /// Sets when the race on the start screen goes off by itself: the schedule's gap if races
    /// run themselves, else the house's picking time. Neither: it waits for staff.
    func scheduleNextRace(now: Date = Date()) {
        let minutes = settings.settings.rules.minutesToPost
        room.startsAt = minutes > 0 && phase == .ready ? now.addingTimeInterval(Double(minutes) * 60) : nil
    }

    /// Called every second while the Ready screen is up and nobody is in the Back Office.
    func tick(now: Date = Date()) {
        // Staff can start the race, or bring the start screen back, from the staff page.
        switch (room.takeAsk(now: now), phase) {
        case (.start, .idle): callToPost(now: now); return
        case (.start, .ready): startRace(); return
        case (.start, .winner): returnToReady(); callToPost(now: now); return   // straight on to the next race
        case (.ready, .winner): returnToReady(); return
        default: break
        }
        guard phase == .ready, let due = room.startsAt, now >= due else { return }
        startRace()
    }

    /// With a rig on, numbers are only dealt at the off, so the Ready screen keeps them covered.
    var numbersHidden: Bool { Rigging.isActive(settings.settings) || room.fixedWinner != nil }

    func startRace() {
        callToPost()   // a race started straight from the logo is called and sent off in one go
        guard phase == .ready else { return }
        let current = settings.settings
        config.goatCount = lineup.count   // the field on the Ready screen is the field that runs
        let fixed = room.fixedWinner      // staff fixed this one race from the staff page
        room.close(prize: current.prizeHeadline, kind: current.picking, lesser: current.lesserPrizes)   // picks are in, and the prize is fixed, before anything about this race is decided
        var rng = SystemRandomNumberGenerator()
        // The picks decide it, if the house says so and somebody picked. A goat fixed for this one race comes first.
        let crowd = fixed == nil ? Rigging.winner(by: current.byPicks, picks: Array(room.picks.values), using: &rng) : nil
        guard Rigging.isActive(current) || fixed != nil else {
            if let crowd, let goat = lineup.firstIndex(where: { $0.number == crowd }) {
                phase = .racing(Rigging.race(config: config, winner: goat, tight: current.tightRace, note: Self.note(current.byPicks, number: crowd, in: room)))
                return
            }
            var number: Int?
            #if DEBUG
            // `-raceWinner <number>` decides which number wins, for demos and recordings.
            let asked = UserDefaults.standard.integer(forKey: "raceWinner")
            if (1...config.goatCount).contains(asked) { number = asked - 1 }
            #endif
            phase = .racing(Rigging.race(config: config, winner: number, tight: current.tightRace, note: number == nil ? nil : "demo: -raceWinner"))
            return
        }
        // Picks are on numbers, and numbers are dealt to the goats only now, so tilting a
        // character never tilts anybody's pick: every number still wins its fair share of races.
        lineup = Rigging.redeal(lineup, using: &rng)
        if let fixed, let goat = lineup.firstIndex(where: { $0.name == fixed }) {
            phase = .racing(Rigging.race(config: config, winner: goat, tight: current.tightRace, note: "fixed from the staff page: \(fixed)"))
            return
        }
        // The picks are on numbers, so they outrank the odds on any character.
        if let crowd, let goat = lineup.firstIndex(where: { $0.number == crowd }) {
            phase = .racing(Rigging.race(config: config, winner: goat, tight: current.tightRace, note: Self.note(current.byPicks, number: crowd, in: room)))
            return
        }
        let winner = Rigging.chooseWinner(in: lineup, settings: current, using: &rng)
        phase = .racing(Rigging.race(config: config, winner: winner, tight: current.tightRace, note: Rigging.note(for: current)))
    }

    /// What the history says about a race the picks decided.
    private static func note(_ rule: RaceSettings.PickFix, number: Int, in room: PickRoom) -> String {
        "by the picks: \(rule.label.lowercased()) (#\(number) had \(room.backers(of: number)) of \(room.picks.count))"
    }

    /// Settings changed, on the TV or from a phone. If the cast did, and nobody is racing, draw a
    /// lineup from the new cast so the Ready screen shows it.
    func settingsChanged(from old: RaceSettings, to new: RaceSettings) {
        if old.rules.minutesToPost != new.rules.minutesToPost { scheduleNextRace() }
        // Races now run themselves: no waiting on the logo for somebody to call one.
        if phase == .idle, new.rules.raceEveryMinutes > 0 { callToPost() }
        guard phase == .ready || phase == .idle, old.lineupInputs != new.lineupInputs || old.venue.tone != new.venue.tone
                || old.rules.goats != new.rules.goats else { return }
        lineup = Goat.lineup(settings: new)
    }

    func raceFinishedAnimating(result: RaceResult) {
        history.record(result)
        let current = settings.settings
        room.settle(winner: result.winnerNumber, prize: room.prize ?? current.prizeHeadline,
                    limit: current.rules.prizesPerRace, hours: current.rules.couponHours,
                    placings: result.placings().map { $0 + 1 })
        phase = .winner(result)
    }

    /// After the Winner screen: a new field, and on to the next race or back to the logo.
    func returnToReady() {
        lineup = Goat.lineup(avoiding: lineup, settings: settings.settings)
        rest()
    }
}
