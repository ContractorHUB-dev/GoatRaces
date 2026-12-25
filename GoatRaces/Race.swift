import Foundation

struct RaceConfig: Equatable, Codable {
    var goatCount: Int = 8
    var furlongs: Int = 10
    var rollIntervalSeconds: Double = 0.5

    static let standard = RaceConfig()
}

struct RollEvent: Equatable, Codable {
    let rollIndex: Int
    let face: Int                  // 1...goatCount
    let positionsAfter: [Int]
    let finisherThisRoll: Int?     // goat index (0-based) that just crossed, if any
}

struct RaceResult: Equatable, Codable {
    let seed: UInt64
    let config: RaceConfig
    let rolls: [RollEvent]
    let finishOrder: [Int]         // goat indices, 0-based, in finishing order
    let startedAt: Date
    /// Set when the Back Office tilted this race; nil for a straight dice race. Kept in the history.
    var rigNote: String? = nil

    var winnerIndex: Int { finishOrder[0] }
    var winnerNumber: Int { winnerIndex + 1 }

    /// Index into `rolls` of the first-place finish. Used to end the visual race.
    var firstPlaceRollIndex: Int {
        rolls.firstIndex(where: { $0.finisherThisRoll != nil }) ?? rolls.count - 1
    }
}
