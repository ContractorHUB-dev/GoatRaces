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

    private let history: RaceHistory

    init(history: RaceHistory = RaceHistory()) {
        self.history = history
    }

    func startRace() {
        var rng = SeededRNG()
        let result = RaceEngine(config: config).simulate(rng: &rng)
        phase = .racing(result)
    }

    func raceFinishedAnimating(result: RaceResult) {
        history.record(result)
        phase = .winner(result)
    }

    func returnToReady() {
        phase = .ready
    }
}
