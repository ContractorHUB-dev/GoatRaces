import Foundation

/// Turns a dice-decided race into continuous running.
///
/// The outcome still comes entirely from `RaceEngine`: who advanced on which roll. This type only
/// decides how that is *shown*. Rolls are spread evenly over the race's duration, each goat's
/// furlong count becomes a smooth curve through the moments it was rolled, and the field is drawn
/// as a pack around a steady pace, so goats surge and fade instead of hopping a furlong at a time.
///
/// Guarantees (covered by tests):
/// - every goat only ever moves forward;
/// - nobody reaches the finish before `duration`;
/// - at `duration` the engine's winner is exactly on the line and everyone else is short of it;
/// - only the optional comeback animation can change the running order before the finish.
struct RaceTimeline {
    /// Seconds from the start until the winner crosses the line.
    let duration: Double
    /// Distance from the start line to the finish line, in scene units.
    let courseLength: Double
    let goatCount: Int
    /// How long each roll of the die gets on screen.
    let secondsPerRoll: Double
    /// How many rolls it took for the winner to finish.
    let rollCount: Int

    private let furlongs: Double
    private let curves: [MonotoneCurve]
    private let rampTotal: Double
    private let comebackGoat: Int?

    /// Seconds over which the field gets up to speed from a standing start.
    private static let startRamp = 1.5
    /// Scene units between two goats that are one furlong apart on the dice.
    private static let gapScale = 3.0
    /// Stragglers bunch up: however far back on the dice, a goat trails the pace by at most
    /// `gapScale * maxTrail` units, so the field stays a pack.
    private static let maxTrail = 4.5
    /// Time constant for pulling up after the finish.
    private static let runOut = 2.2

    /// The shortest and longest a race can be asked to run, in seconds.
    static let shortest = 20
    static let longest = 300

    /// `seconds` is about how long the race should run (a house rule); 0 leaves it at the standard
    /// 60 to 90. Either way a race decided in few rolls runs a little shorter than one that took many.
    init(result: RaceResult, courseLength: Double, seconds: Int = 0, comebackFinish: Bool = false) {
        let rollsToFinish = result.firstPlaceRollIndex + 1
        // A typical race is decided in about 48 rolls, which this puts at a little over 70 seconds.
        let standard = min(max(Double(rollsToFinish) * 1.5, 60), 90)
        let duration = seconds > 0 ? Double(min(max(seconds, Self.shortest), Self.longest)) * standard / 75 : standard
        self.duration = duration
        self.courseLength = courseLength
        goatCount = result.config.goatCount
        comebackGoat = comebackFinish && result.config.goatCount > 1 ? result.winnerIndex : nil
        furlongs = Double(result.config.furlongs)
        rampTotal = Self.ramp(duration)

        // One knot per advance: (time of that roll, furlongs completed). Rolls after the winner's
        // finish keep the same spacing, so the others are mid-stride when the race ends.
        secondsPerRoll = duration / Double(rollsToFinish)
        rollCount = rollsToFinish
        var knots = Array(repeating: [(time: 0.0, value: 0.0)], count: goatCount)
        var previous = Array(repeating: 0, count: goatCount)
        for (index, roll) in result.rolls.enumerated() {
            for goat in 0..<goatCount where roll.positionsAfter[goat] > previous[goat] {
                knots[goat].append((Double(index + 1) * secondsPerRoll, Double(roll.positionsAfter[goat])))
            }
            previous = roll.positionsAfter
        }
        curves = knots.map(MonotoneCurve.init)
    }

    /// Which roll of the die is being run `time` seconds into the race (an index into the
    /// result's rolls): the one whose goat is covering its furlong just then. Nothing before the
    /// off or once the winner is home.
    func roll(at time: Double) -> Int? {
        guard time >= 0, time < duration, rollCount > 0 else { return nil }
        return min(Int(time / secondsPerRoll), rollCount - 1)
    }

    /// Furlongs each goat has covered, as drawn, at the moment the winner crosses the line.
    func standings() -> [Double] {
        curves.map { $0.value(at: duration) }
    }

    /// How far each goat's nose is from the start line, `time` seconds into the race.
    func distances(at time: Double) -> [Double] {
        (0..<goatCount).map { distance(of: $0, at: time) }
    }

    func distance(of goat: Int, at time: Double) -> Double {
        if time <= 0 { return 0 }
        if time <= duration { return racing(goat, time) }
        // Past the post: everyone eases down from race pace.
        let speed = courseLength * Self.rampSlope(duration) / rampTotal
        let extra = speed * Self.runOut * (1 - exp(-(time - duration) / Self.runOut))
        return racing(goat, duration) + extra
    }

    /// 0 at the start, 1 when the winner crosses.
    func progress(at time: Double) -> Double {
        min(max(pace(time) / furlongs, 0), 1)
    }

    // MARK: Model

    private func racing(_ goat: Int, _ time: Double) -> Double {
        let pace = pace(time)
        let normal = raceDistance(goat, at: time, pace: pace)
        guard goat == comebackGoat, time < duration else { return normal }

        // Ease back through midrace, then release over the final 12% (at most ten seconds).
        // Only hold back a goat that would otherwise be closer than two lengths to the lead.
        let progress = pace / furlongs
        guard progress > 0.25 else { return normal }
        var leader = 0.0
        for rival in 0..<goatCount where rival != goat {
            leader = max(leader, raceDistance(rival, at: time, pace: pace))
        }
        let trailing = max(0, leader - 4)
        guard normal > trailing else { return normal }
        let hold = Self.ease((progress - 0.25) / 0.45)
        let remaining = Self.ease((duration - time) / min(duration * 0.12, 10))
        return normal - (normal - trailing) * hold * remaining
    }

    private static func ease(_ fraction: Double) -> Double {
        let x = min(max(fraction, 0), 1)
        return x * x * (3 - 2 * x)
    }

    private func raceDistance(_ goat: Int, at time: Double, pace: Double) -> Double {
        let gap = curves[goat].value(at: time) - pace   // furlongs ahead of (+) or behind (-) the pace
        let shown = gap >= 0 ? gap : -Self.maxTrail * (1 - exp(gap / Self.maxTrail))
        return courseLength * pace / furlongs + Self.gapScale * shown
    }

    /// The steady pace the pack is drawn around, in furlongs: 0 at the start, `furlongs` at `duration`.
    private func pace(_ time: Double) -> Double {
        furlongs * Self.ramp(min(time, duration)) / rampTotal
    }

    private static func ramp(_ t: Double) -> Double {
        t - startRamp * (1 - exp(-t / startRamp))
    }

    private static func rampSlope(_ t: Double) -> Double {
        1 - exp(-t / startRamp)
    }
}

/// Shape-preserving cubic interpolation (PCHIP) through increasing knots: smooth, and never
/// overshoots or runs backwards between them. Starts and ends at rest; flat outside the knots.
struct MonotoneCurve {
    private let times: [Double]
    private let values: [Double]
    private let slopes: [Double]

    init(_ knots: [(time: Double, value: Double)]) {
        times = knots.map(\.time)
        values = knots.map(\.value)
        var slopes = Array(repeating: 0.0, count: knots.count)
        if knots.count > 2 {
            for k in 1..<(knots.count - 1) {
                let h0 = times[k] - times[k - 1]
                let h1 = times[k + 1] - times[k]
                let d0 = (values[k] - values[k - 1]) / h0
                let d1 = (values[k + 1] - values[k]) / h1
                if d0 * d1 > 0 {
                    let w0 = 2 * h1 + h0
                    let w1 = h1 + 2 * h0
                    slopes[k] = (w0 + w1) / (w0 / d0 + w1 / d1)
                }
            }
        }
        self.slopes = slopes
    }

    func value(at time: Double) -> Double {
        guard let first = times.first, let last = times.last else { return 0 }
        if time <= first { return values[0] }
        if time >= last { return values[values.count - 1] }
        // Binary search for the segment containing `time`.
        var low = 0
        var high = times.count - 1
        while high - low > 1 {
            let mid = (low + high) / 2
            if times[mid] <= time { low = mid } else { high = mid }
        }
        let h = times[high] - times[low]
        let s = (time - times[low]) / h
        let s2 = s * s
        let s3 = s2 * s
        return (2 * s3 - 3 * s2 + 1) * values[low] + (s3 - 2 * s2 + s) * h * slopes[low]
            + (-2 * s3 + 3 * s2) * values[high] + (s3 - s2) * h * slopes[high]
    }
}

extension RaceResult {
    /// The order of finish as the race is shown, and as exactas, trifectas and superfectas are
    /// paid: the winner, then the rest by how far they had got when the winner crossed the line.
    /// (The race ends there on screen, so who the dice would have brought home next is not it.)
    /// Goat indices, 0-based.
    func placings() -> [Int] {
        let covered = RaceTimeline(result: self, courseLength: 240).standings()
        let home = Dictionary(uniqueKeysWithValues: finishOrder.enumerated().map { ($0.element, $0.offset) })
        let rest = covered.indices.filter { $0 != winnerIndex }.sorted {
            covered[$0] != covered[$1] ? covered[$0] > covered[$1] : (home[$0] ?? 0) < (home[$1] ?? 0)
        }
        return [winnerIndex] + rest
    }
}
