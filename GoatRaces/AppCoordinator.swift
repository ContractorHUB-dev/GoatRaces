import Foundation
import Observation

@Observable
final class AppCoordinator {
    enum Phase: Equatable {
        case ready
        case racing(RaceResult)
        case winner(RaceResult)
    }

    /// How the race itself is drawn. The outcome is identical either way.
    enum RaceStyle {
        case scene3D   // SceneKit beach course (RaceView)
        case flat      // original 2D lanes (FlatRaceView)
    }

    var phase: Phase = .ready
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
        room.open(with: lineup)
        scheduleNextRace()
    }

    /// Sets when the next race starts on its own, if the house rules say races run on a schedule.
    func scheduleNextRace(now: Date = Date()) {
        let minutes = settings.settings.rules.raceEveryMinutes
        room.startsAt = minutes > 0 && phase == .ready ? now.addingTimeInterval(Double(minutes) * 60) : nil
    }

    /// Called every second while the Ready screen is up and nobody is in the Back Office.
    func tick(now: Date = Date()) {
        guard phase == .ready, let due = room.startsAt, now >= due else { return }
        startRace()
    }

    /// With a rig on, numbers are only dealt at the off, so the Ready screen keeps them covered.
    var numbersHidden: Bool { Rigging.isActive(settings.settings) }

    func startRace() {
        let current = settings.settings
        config.goatCount = lineup.count   // the field on the Ready screen is the field that runs
        room.close(prize: current.prizeHeadline)   // picks are in, and the prize is fixed, before anything about this race is decided
        guard Rigging.isActive(current) else {
            var number: Int?
            #if DEBUG
            // `-raceWinner <number>` decides which number wins, for demos and recordings.
            let asked = UserDefaults.standard.integer(forKey: "raceWinner")
            if (1...config.goatCount).contains(asked) { number = asked - 1 }
            #endif
            phase = .racing(Rigging.race(config: config, winner: number, note: number == nil ? nil : "demo: -raceWinner"))
            return
        }
        // Picks are on numbers, and numbers are dealt to the goats only now, so tilting a
        // character never tilts anybody's pick: every number still wins its fair share of races.
        var rng = SystemRandomNumberGenerator()
        lineup = Rigging.redeal(lineup, using: &rng)
        let winner = Rigging.chooseWinner(in: lineup, settings: current, using: &rng)
        phase = .racing(Rigging.race(config: config, winner: winner, note: Rigging.note(for: current)))
    }

    /// Settings changed, on the TV or from a phone. If the cast did, and nobody is racing, draw a
    /// lineup from the new cast so the Ready screen shows it.
    func settingsChanged(from old: RaceSettings, to new: RaceSettings) {
        if old.rules.raceEveryMinutes != new.rules.raceEveryMinutes { scheduleNextRace() }
        guard phase == .ready, old.lineupInputs != new.lineupInputs || old.venue.tone != new.venue.tone
                || old.rules.goats != new.rules.goats else { return }
        lineup = Goat.lineup(settings: new)
    }

    func raceFinishedAnimating(result: RaceResult) {
        history.record(result)
        let current = settings.settings
        room.settle(winner: result.winnerNumber, prize: room.prize ?? current.prizeHeadline,
                    limit: current.rules.prizesPerRace, hours: current.rules.couponHours)
        phase = .winner(result)
    }

    func returnToReady() {
        lineup = Goat.lineup(avoiding: lineup, settings: settings.settings)
        room.open(with: lineup)
        phase = .ready
        scheduleNextRace()
    }
}
