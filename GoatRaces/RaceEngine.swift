import Foundation

struct RaceEngine {
    let config: RaceConfig

    init(config: RaceConfig = .standard) {
        self.config = config
    }

    /// Pre-simulates the full race: every d8 roll, each goat's position after each roll,
    /// and the complete finish order. Runs until all goats have reached the finish line so
    /// exacta/trifecta features can read finishOrder[1] and finishOrder[2] later.
    ///
    /// Rolls that land on an already-finished goat are recorded but don't advance anyone —
    /// this matches a physical d8 that doesn't know which goats have finished.
    func simulate<R: RaceRNG>(rng: inout R) -> RaceResult {
        var positions = Array(repeating: 0, count: config.goatCount)
        var rolls: [RollEvent] = []
        var finishOrder: [Int] = []
        var finished = Set<Int>()

        while finishOrder.count < config.goatCount {
            let face = rng.nextFace(sides: config.goatCount)
            let idx = face - 1
            var finisher: Int? = nil

            if !finished.contains(idx) {
                positions[idx] += 1
                if positions[idx] >= config.furlongs {
                    finished.insert(idx)
                    finishOrder.append(idx)
                    finisher = idx
                }
            }

            rolls.append(RollEvent(
                rollIndex: rolls.count,
                face: face,
                positionsAfter: positions,
                finisherThisRoll: finisher
            ))
        }

        return RaceResult(
            seed: rng.seed,
            config: config,
            rolls: rolls,
            finishOrder: finishOrder,
            startedAt: Date()
        )
    }
}
