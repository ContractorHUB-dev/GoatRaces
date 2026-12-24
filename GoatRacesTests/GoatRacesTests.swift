import Testing
@testable import GoatRaces

struct RaceEngineTests {

    @Test func determinismWithSameSeed() {
        var a = SeededRNG(seed: 42)
        var b = SeededRNG(seed: 42)
        let engine = RaceEngine(config: .standard)

        let first = engine.simulate(rng: &a)
        let second = engine.simulate(rng: &b)

        #expect(first.finishOrder == second.finishOrder)
        #expect(first.rolls.map(\.face) == second.rolls.map(\.face))
        #expect(first.rolls.map(\.positionsAfter) == second.rolls.map(\.positionsAfter))
    }

    @Test func differentSeedsProduceDifferentRaces() {
        var a = SeededRNG(seed: 1)
        var b = SeededRNG(seed: 2)
        let engine = RaceEngine(config: .standard)

        let first = engine.simulate(rng: &a).rolls.map(\.face)
        let second = engine.simulate(rng: &b).rolls.map(\.face)

        #expect(first != second)
    }

    @Test func everyGoatFinishes() {
        var rng = SeededRNG(seed: 7)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        #expect(result.finishOrder.count == 8)
        #expect(Set(result.finishOrder).count == 8)
        #expect(Set(result.finishOrder) == Set(0..<8))
    }

    @Test func winnerMatchesFinishOrder() {
        var rng = SeededRNG(seed: 123)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        #expect(result.winnerIndex == result.finishOrder[0])
        #expect(result.winnerNumber == result.finishOrder[0] + 1)
    }

    @Test func positionsNeverExceedFurlongs() {
        var rng = SeededRNG(seed: 99)
        let config = RaceConfig.standard
        let result = RaceEngine(config: config).simulate(rng: &rng)

        for event in result.rolls {
            for pos in event.positionsAfter {
                #expect(pos <= config.furlongs)
            }
        }
    }

    @Test func facesAreWithinRange() {
        var rng = SeededRNG(seed: 5)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        for event in result.rolls {
            #expect((1...8).contains(event.face))
        }
    }

    @Test func finisherMarkersMatchFinishOrder() {
        var rng = SeededRNG(seed: 2026)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        let markedFinishers = result.rolls.compactMap(\.finisherThisRoll)
        #expect(markedFinishers == result.finishOrder)
    }

    @Test func finalPositionsAreFurlongsForAllGoats() {
        var rng = SeededRNG(seed: 314)
        let config = RaceConfig.standard
        let result = RaceEngine(config: config).simulate(rng: &rng)

        let final = result.rolls.last!.positionsAfter
        for pos in final {
            #expect(pos == config.furlongs)
        }
    }

    @Test func firstPlaceRollIndexPointsToFirstFinisher() {
        var rng = SeededRNG(seed: 55)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        let firstRoll = result.rolls[result.firstPlaceRollIndex]
        #expect(firstRoll.finisherThisRoll == result.winnerIndex)
    }

    @Test func smallConfigFinishesFast() {
        var rng = SeededRNG(seed: 1)
        let tiny = RaceConfig(goatCount: 3, furlongs: 2, rollIntervalSeconds: 0.1)
        let result = RaceEngine(config: tiny).simulate(rng: &rng)

        #expect(result.finishOrder.count == 3)
        #expect(Set(result.finishOrder) == Set(0..<3))
    }
}
