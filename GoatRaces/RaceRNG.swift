import Foundation

protocol RaceRNG {
    var seed: UInt64 { get }
    mutating func nextFace(sides: Int) -> Int
}

/// SplitMix64-based deterministic RNG. Given the same seed, reproduces the same race exactly —
/// this is the audit trail: log the seed, the race can be replayed.
struct SeededRNG: RaceRNG {
    let seed: UInt64
    private var state: UInt64

    init(seed: UInt64) {
        self.seed = seed
        self.state = seed == 0 ? 0xDEAD_BEEF_CAFE_BABE : seed
    }

    init() {
        self.init(seed: UInt64.random(in: .min ... .max))
    }

    mutating func nextFace(sides: Int) -> Int {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        return Int(z % UInt64(sides)) + 1
    }
}
