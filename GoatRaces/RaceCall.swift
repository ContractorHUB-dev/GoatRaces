import Foundation

/// How the race sounds: the crowd, bell and hooves, and the caller's voice.
struct RaceCallSettings: Codable, Equatable {
    /// Who calls the race.
    enum Voice: String, Codable, CaseIterable, Identifiable {
        case off, builtIn, service
        var id: String { rawValue }

        var label: String {
            switch self {
            case .off: return "Nobody (captions only)"
            case .builtIn: return "The Apple TV's own voice"
            case .service: return "A race caller (ElevenLabs)"
            }
        }
    }

    /// How worked up the caller is: how fast the call goes and how hard the voice is pushed.
    enum Energy: String, Codable, CaseIterable, Identifiable {
        case lively, hyped, flatOut
        var id: String { rawValue }

        var label: String {
            switch self {
            case .lively: return "Lively"
            case .hyped: return "Hyped"
            case .flatOut: return "Flat out"
            }
        }

        /// How much quicker than an ordinary speaking voice the call is written for.
        var pace: Double { [.lively: 1.0, .hyped: 1.15, .flatOut: 1.3][self] ?? 1 }
        /// The speed asked of the voice service. 1.2 is the fastest it offers.
        var speed: Double { self == .lively ? 1.1 : 1.2 }
        /// The recording is then played this much faster again on the TV, at the same pitch.
        var playback: Float { [.lively: 1.0, .hyped: 1.1, .flatOut: 1.2][self] ?? 1 }
        /// Lower lets the voice swing further from its ordinary reading.
        var stability: Double { [.lively: 0.35, .hyped: 0.28, .flatOut: 0.2][self] ?? 0.3 }
        var style: Double { [.lively: 0.6, .hyped: 0.75, .flatOut: 0.9][self] ?? 0.7 }
        /// The Apple TV's own voice: 0.5 is its ordinary rate.
        var speechRate: Float { [.lively: 0.54, .hyped: 0.58, .flatOut: 0.62][self] ?? 0.56 }

        // The call builds. `excitement` runs from 0 at the off to 1 on the line, and everything
        // below climbs with it: a caller gets quicker and louder all the way round, and the last
        // furlong is nothing like the first.

        /// How much quicker than its own ordinary pace a caller talks at that point of the race.
        static func quickening(_ excitement: Double) -> Double { 0.9 + 0.3 * min(max(excitement, 0), 1) }
        /// How fast the script is written for at that point.
        func pace(_ excitement: Double) -> Double { pace * Self.quickening(excitement) }
        /// How much faster a recorded line is played than it was recorded, at the same pitch.
        func playback(_ excitement: Double) -> Float { min(Float(Double(playback) * Self.quickening(excitement)), 1.5) }
        /// The caller starts well under full volume, so there is a long way to go.
        func loudness(_ excitement: Double) -> Float { Float(0.5 + 0.5 * pow(min(max(excitement, 0), 1), 1.6)) }
        /// Whether a line is shouted: the stretch and the finish, and at Lively only the finish.
        func shouts(_ drama: RaceCallLine.Drama) -> Bool {
            drama == .climax || (drama == .driving && self != .lively)
        }
        /// The Apple TV's own voice gets quicker and higher the same way.
        func speechRate(_ excitement: Double) -> Float { speechRate - 0.03 + 0.1 * Float(min(max(excitement, 0), 1)) }
        func pitch(_ excitement: Double) -> Float { 1.0 + 0.28 * Float(min(max(excitement, 0), 1)) }
    }

    static let volumes = [20, 40, 60, 80, 100]
    static let maxVoiceIDLength = 64
    static let maxVoiceNameLength = 60

    var voice: Voice = .service
    var energy: Energy = .hyped
    /// The fanfare, bell, hooves and crowd.
    var sounds = true
    /// Percent of full volume, for the voice and the sounds together.
    var volume = 100
    /// Which of the voice service's voices calls the race. Blank until one is chosen.
    var voiceID = ""
    /// That voice's name, for showing in the Back Office.
    var voiceName = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        voice = try c.decodeIfPresent(Voice.self, forKey: .voice) ?? .service
        energy = try c.decodeIfPresent(Energy.self, forKey: .energy) ?? .hyped
        sounds = try c.decodeIfPresent(Bool.self, forKey: .sounds) ?? true
        volume = try c.decodeIfPresent(Int.self, forKey: .volume) ?? 100
        voiceID = try c.decodeIfPresent(String.self, forKey: .voiceID) ?? ""
        voiceName = try c.decodeIfPresent(String.self, forKey: .voiceName) ?? ""
    }

    func sanitized() -> RaceCallSettings {
        var clean = self
        clean.volume = Self.volumes.min { abs($0 - volume) < abs($1 - volume) } ?? 100
        // A voice id is letters and digits; anything else was not copied from the service.
        let id = voiceID.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        clean.voiceID = String(id.prefix(Self.maxVoiceIDLength))
        clean.voiceName = clean.voiceID.isEmpty ? "" : (RaceSettings.clip(voiceName, to: Self.maxVoiceNameLength) ?? "")
        return clean
    }

    /// Whether a caller describes the race at all (out loud or, with no voice to use, in captions).
    var hasCaller: Bool { voice != .off }
}

/// One thing the caller says, and when.
struct RaceCallLine: Equatable, Identifiable {
    enum Kind: String, Equatable {
        case off, breakaway, lead, mover, fader, halfway, stretch, late, finish, roast, filler
    }

    let id: Int
    /// Seconds after the off at which the line should start.
    var time: Double
    let kind: Kind
    /// The goat the caption is tagged with (lane index).
    let goat: Int
    let text: String
    /// About how long the line takes to say, at the pace the call was written for.
    let seconds: Double

    /// How worked up the caller is. A big race call is an arc: brisk and exact while the field
    /// settles, tighter as they turn for home, flat out down the stretch, and one great shout on
    /// the line.
    enum Drama: Int, Comparable, CaseIterable {
        case settled, building, driving, climax
        static func < (a: Drama, b: Drama) -> Bool { a.rawValue < b.rawValue }
    }
    let drama: Drama
    /// How far the race has built when the line is said: 0 at the off, 1 on the line. The caller
    /// talks quicker and louder with every step of it.
    let excitement: Double

    /// The lines the race builds to: called loudest.
    var isPeak: Bool { drama >= .driving }

    init(id: Int, time: Double, kind: Kind, goat: Int, text: String, seconds: Double? = nil, drama: Drama? = nil, excitement: Double? = nil) {
        self.id = id
        self.time = time
        self.kind = kind
        self.goat = goat
        self.text = text
        self.seconds = seconds ?? RaceCallScript.seconds(toSay: text)
        switch kind {
        case .finish: self.drama = .climax
        case .off, .stretch, .late: self.drama = .driving
        default: self.drama = drama ?? .settled
        }
        // "And they're off!" is a burst before the caller settles; the finish is the top of it.
        switch kind {
        case .finish: self.excitement = 1
        case .off: self.excitement = 0.5
        default: self.excitement = min(max(excitement ?? Self.usual(self.drama), 0), 1)
        }
    }

    /// The finish is the loudest line but not the quickest: the winner's name is given room.
    static let finishPace = 0.7

    /// About how far a race has built by each part of the call, when nothing more exact is known.
    static func usual(_ drama: Drama) -> Double { [.settled: 0.2, .building: 0.45, .driving: 0.8, .climax: 1][drama, default: 0.2] }
}

/// Writes the call for one race.
///
/// The race is already decided and `RaceTimeline` knows where every goat is at every moment, so
/// the whole call can be written before the off: the break, each change of leader, anyone making
/// a move, the half, the stretch and the finish, and between them the running order and the
/// cast's roast lines, so the caller talks from the off to the line. Writing
/// it up front is what lets a voice service record the lines in time.
///
/// It is written the way the great track callers call a big race. Early on the whole field is
/// run through, with margins. From halfway the talk turns to who is closing and who is being
/// caught. Down the stretch the lines get short and urgent, names are said twice, and nobody
/// mentions the back of the field or cracks a joke. The finish says how it was won.
enum RaceCallScript {
    /// Seconds between samples of the running order.
    private static let step = 0.25
    /// Silence left between two lines.

    /// About how long a line takes to say. `pace` 1 is an ordinary speaking voice; a caller in
    /// full cry gets through the same words sooner.
    static func seconds(toSay text: String, pace: Double = 1) -> Double {
        (0.5 + Double(text.count) / 15.0) / max(pace, 0.5)
    }

    /// The running order (lane indices, leader first) every `step` seconds, steadied the way the
    /// standings on screen are, so two goats running level do not swap on every sample.
    static func orders(timeline: RaceTimeline) -> [[Int]] {
        var order = Array(0..<timeline.goatCount)
        var all: [[Int]] = []
        var time = 0.0
        while time <= timeline.duration {
            let distances = timeline.distances(at: time)
            for index in 1..<max(1, order.count) {
                var slot = index
                while slot > 0, distances[order[slot]] > distances[order[slot - 1]] + 0.15 {
                    order.swapAt(slot, slot - 1)
                    slot -= 1
                }
            }
            all.append(order)
            time += step
        }
        return all
    }

    /// When a race reaches its half and its stretch, and how far the call has built at any moment.
    struct Build {
        let duration: Double
        let half: Double
        let stretch: Double
        /// From here the caller is flat out.
        let drive: Double

        init(timeline: RaceTimeline) {
            let duration = timeline.duration
            // By how much of the course is run, not by the clock.
            func time(atProgress wanted: Double) -> Double {
                var low = 0.0, high = duration
                for _ in 0..<24 {
                    let mid = (low + high) / 2
                    if timeline.progress(at: mid) < wanted { low = mid } else { high = mid }
                }
                return high
            }
            self.duration = duration
            half = time(atProgress: 0.5)
            stretch = min(time(atProgress: 0.76), duration - 9)
            drive = stretch > half + 4 ? stretch : time(atProgress: 0.76)
        }

        func drama(at time: Double) -> RaceCallLine.Drama {
            time >= drive - 0.01 ? .driving : time >= half - 0.01 ? .building : .settled
        }

        /// One long climb: gentle to halfway, steeper to the top of the stretch, and steepest of
        /// all from there to the line.
        func heat(at time: Double) -> Double {
            if time <= half { return 0.3 * max(time, 0) / max(half, 1) }
            if time <= drive { return 0.3 + 0.3 * (time - half) / max(drive - half, 1) }
            return min(0.6 + 0.4 * (time - drive) / max(duration - drive, 1), 1)
        }
    }

    /// Short lines the caller throws in wherever there would be silence, so that the call never
    /// stops: a few for the early running, more from halfway, and most down the stretch. Each says something that is true for as
    /// long as it is offered: who is in front, who is with them, or just the roar of it.
    /// The last part of the stretch has its own, hotter set.
    static func spares(timeline: RaceTimeline, goats: [Goat], pace: Double = 1) -> [RaceCallSpare] {
        guard goats.count == timeline.goatCount, goats.count >= 2, timeline.duration > 6 else { return [] }
        let build = Build(timeline: timeline)
        let orders = orders(timeline: timeline)
        let duration = timeline.duration
        let goatLength = 2.0
        let wire = build.drive + (duration - build.drive) * 0.5
        func name(_ goat: Int) -> String { goats[goat].name }
        func front(_ time: Double) -> (first: Int, second: Int, gap: Double) {
            let now = orders[min(max(Int(time / step), 0), orders.count - 1)]
            let distances = timeline.distances(at: time)
            return (now[0], now[1], (distances[now[0]] - distances[now[1]]) / goatLength)
        }
        func lines(at time: Double) -> [(goat: Int, text: String)] {
            let (first, second, gap) = front(time)
            let close = gap < 1.0
            if time >= wire {
                var all = [(first, "\(name(first))! \(name(second))!"), (first, "It's \(name(first)) and \(name(second))!"),
                           (first, "Down to the wire!"), (first, "What a finish!"), (first, "To the wire!"), (first, "Here they come!")]
                if close { all += [(second, "\(name(second)) is right there!"), (first, "Neck and neck!"), (first, "Oh, this is tight!")] }
                if gap > 2 { all += [(first, "\(name(first)) is clear!")] }
                return all
            }
            if time >= build.drive {
                var all = [(first, "It's \(name(first))!"), (first, "\(name(first)) and \(name(second))!"),
                           (first, "What a stretch drive!"), (first, "They're all out!"), (first, "Listen to that crowd!")]
                // Only if the second goat really is closing.
                if close, front(min(time + 1.5, duration)).gap < gap - 0.15 { all += [(second, "Here comes \(name(second))!")] }
                return all
            }
            if time >= build.half {
                var all = [(first, "\(name(first)) leads!"), (first, "What a race!"), (first, "They're flying now!"), (first, "Here we go!")]
                if close { all += [(first, "It's wide open!"), (first, "Anybody's race!")] }
                return all
            }
            // Early on there is rarely a silence to fill; when a line has had to be dropped, there is.
            return [(first, "\(name(first)) shows the way!"), (first, "They're rolling now!"), (first, "A long way to go!")]
        }

        // A line is offered for as long as it stays true, sampled twice a second.
        var open: [String: (goat: Int, from: Double, until: Double)] = [:]
        var ranges: [(goat: Int, text: String, from: Double, until: Double)] = []
        var time = min(8.0, build.half)   // once the field has sorted itself out
        let end = duration - 0.6
        while time < end {
            let now = lines(at: time)
            for (text, range) in open where !now.contains(where: { $0.text == text }) {
                ranges.append((range.goat, text, range.from, range.until))
                open[text] = nil
            }
            for line in now {
                open[line.text] = (line.goat, open[line.text]?.from ?? time, min(time + 0.5, end))
            }
            time += 0.5
        }
        for (text, range) in open { ranges.append((range.goat, text, range.from, range.until)) }
        ranges.sort { ($0.from, $0.text) < ($1.from, $1.text) }
        return ranges.enumerated().map { index, range in
            let middle = (range.from + range.until) / 2
            let line = RaceCallLine(id: 10_000 + index, time: range.from, kind: .filler, goat: range.goat, text: range.text,
                                    seconds: seconds(toSay: range.text, pace: pace * RaceCallSettings.Energy.quickening(build.heat(at: middle))),
                                    drama: build.drama(at: middle), excitement: build.heat(at: middle))
            return RaceCallSpare(line: line, until: range.until)
        }
    }

    /// The spare to say at `elapsed`, if one fits: it has to be true now, be recorded (`ready`),
    /// be over by `deadline`, and not have been said in the last few seconds. The one said
    /// longest ago goes first, and of those the one that fills the most of the gap.
    static func spare(among spares: [RaceCallSpare], at elapsed: Double, deadline: Double, lengths: [String: Double] = [:],
                      lastSaid: [String: Double] = [:], ready: (String) -> Bool = { _ in true }) -> RaceCallSpare? {
        func length(_ spare: RaceCallSpare) -> Double { lengths[spare.line.text] ?? spare.line.seconds }
        func said(_ spare: RaceCallSpare) -> Double { lastSaid[spare.line.text] ?? -.infinity }
        return spares
            .filter { $0.line.time <= elapsed && elapsed <= $0.until && elapsed + length($0) <= deadline && elapsed - said($0) >= 6 && ready($0.line.text) }
            .min { (said($0), -length($0)) < (said($1), -length($1)) }
    }

    static func plan(timeline: RaceTimeline, goats: [Goat], winner: Int, heckling: Bool, seed: UInt64, pace: Double = 1) -> [RaceCallLine] {
        guard goats.count == timeline.goatCount, goats.indices.contains(winner), timeline.duration > 6 else { return [] }
        var rng = SeededRNG(seed: seed ^ 0xCA11_0F7E_60A7)
        func pick<T>(_ options: [T]) -> T { options[rng.nextFace(sides: options.count) - 1] }
        /// One of the ways of saying it, preferring one not yet used in this race.
        var said: Set<String> = []
        func fresh(_ options: [String]) -> String {
            let unused = options.filter { !said.contains($0) }
            let choice = pick(unused.isEmpty ? options : unused)
            said.insert(choice)
            return choice
        }
        func name(_ goat: Int) -> String { goats[goat].name }

        let orders = orders(timeline: timeline)
        let duration = timeline.duration
        func sample(_ time: Double) -> Int { min(max(Int(time / step), 0), orders.count - 1) }
        func order(at time: Double) -> [Int] { orders[sample(time)] }

        // The half and the stretch, by how much of the course is run, not by the clock.
        func time(atProgress wanted: Double) -> Double {
            var low = 0.0, high = duration
            for _ in 0..<24 {
                let mid = (low + high) / 2
                if timeline.progress(at: mid) < wanted { low = mid } else { high = mid }
            }
            return high
        }
        let build = Build(timeline: timeline)
        let half = build.half
        let stretch = build.stretch
        let drive = build.drive
        func drama(at time: Double) -> RaceCallLine.Drama { build.drama(at: time) }
        func heat(at time: Double) -> Double { build.heat(at: time) }
        // A quicker caller says each line sooner, so more of them fit: more and more of them as
        // the race goes on, with less and less of a breath between.
        func spoken(_ text: String, at time: Double) -> Double {
            // Less the silence a recording ends with, which is not waited for.
            max(0.6, seconds(toSay: text, pace: pace * RaceCallSettings.Energy.quickening(heat(at: time))) - 0.2)
        }
        func breath(at time: Double) -> Double { 0.32 - 0.27 * heat(at: time) }

        /// A line that would like to start at `time` and is not worth saying after `latest`.
        struct Wish { let time: Double; let latest: Double; let rank: Int; let kind: RaceCallLine.Kind; let goat: Int; let text: String }
        var wishes: [Wish] = []

        // The break: whoever is in front once the field has sorted itself out.
        let early = order(at: 3.0)[0]
        wishes.append(Wish(time: 2.6, latest: 4.0, rank: 8, kind: .breakaway, goat: early, text: fresh([
            "\(name(early)) breaks on top!",
            "\(name(early)) gets out first!",
            "\(name(early)) jumps out to the early lead!",
        ])))

        // Changes of leader that stick for a second or more.
        var leader = early
        var index = sample(4.0)
        while index < orders.count {
            let front = orders[index][0]
            if front != leader {
                let holds = orders[index..<min(index + Int(1.0 / step), orders.count)].allSatisfy { $0[0] == front }
                if holds {
                    leader = front
                    let time = Double(index) * step
                    wishes.append(Wish(time: time, latest: time + 1.6, rank: 6, kind: .lead, goat: front, text: fresh(drama(at: time) == .driving ? [
                        "\(name(front)) hits the front!",
                        "\(name(front)) surges to the lead!",
                        "Now \(name(front)) takes over! \(name(front)) in front!",
                        "\(name(front)) puts a head in front!",
                        "It's \(name(front)) now! \(name(front)) leads!",
                    ] : [
                        "\(name(front)) takes the lead!",
                        "And now it's \(name(front)) in front!",
                        "\(name(front)) grabs the lead!",
                        "Here's \(name(front)), up to take over!",
                    ])))
                }
            }
            index += 1
        }

        // Anyone making up, or giving up, three places in five seconds.
        let window = Int(5.0 / step)
        var busyUntil = Array(repeating: 0, count: goats.count)
        if orders.count > window {
            for now in stride(from: sample(8.0), to: orders.count - Int(4.0 / step), by: Int(1.0 / step)) where now >= window {
                for goat in goats.indices where now >= busyUntil[goat] {
                    guard let before = orders[now - window].firstIndex(of: goat), let after = orders[now].firstIndex(of: goat) else { continue }
                    let time = Double(now) * step
                    if before - after >= 3, after > 0 {
                        busyUntil[goat] = now + window * 2
                        wishes.append(Wish(time: time, latest: time + 2.0, rank: 5, kind: .mover, goat: goat, text: fresh(drama(at: time) == .driving ? [
                            "Here comes \(name(goat))! Here comes \(name(goat))!",
                            "\(name(goat)) is flying down the outside!",
                            "And \(name(goat)) is unleashing a furious run!",
                            "\(name(goat)) is eating up the ground!",
                        ] : drama(at: time) == .building ? [
                            "\(name(goat)) is starting to roll!",
                            "Now \(name(goat)) launches a bid!",
                            "\(name(goat)) is picking them off one by one!",
                            "Watch out for \(name(goat)), moving fast!",
                        ] : [
                            "\(name(goat)) is making a move!",
                            "Here comes \(name(goat))!",
                            "\(name(goat)) is flying down the outside!",
                            "Look at \(name(goat)) go!",
                        ])))
                    } else if after - before >= 3 {
                        busyUntil[goat] = now + window * 2
                        wishes.append(Wish(time: time, latest: time + 2.0, rank: 3, kind: .fader, goat: goat, text: fresh([
                            "\(name(goat)) is fading!",
                            "\(name(goat)) is going backwards!",
                            "\(name(goat)) has hit the wall!",
                        ])))
                    }
                }
            }
        }

        let halfOrder = order(at: half)
        wishes.append(Wish(time: half, latest: half + 2.0, rank: 7, kind: .halfway, goat: halfOrder[0], text: fresh([
            "Halfway home, it's \(name(halfOrder[0])) in front, \(name(halfOrder[1])) second!",
            "At the half, \(name(halfOrder[0])) leads, \(name(halfOrder[1])) right there!",
        ])))
        if stretch > half + 4 {
            let now = order(at: stretch)
            wishes.append(Wish(time: stretch, latest: stretch + 1.5, rank: 9, kind: .stretch, goat: now[0], text: fresh([
                "They're into the stretch! \(name(now[0])) leads, \(name(now[1])) is chasing!",
                "And they turn for home! It's \(name(now[0])), with \(name(now[1])) closing!",
                "Here they come, spinning into the stretch! \(name(now[0])) in front, \(name(now[1])) in pursuit!",
            ])))
        }
        // A furlong out, if there is a moment free for it.
        let furlong = time(atProgress: 0.9)
        if furlong > drive + 3, furlong < duration - 6 {
            let now = order(at: furlong)
            wishes.append(Wish(time: furlong, latest: furlong + 0.75, rank: 4, kind: .stretch, goat: now[0], text: fresh([
                "A furlong to go! \(name(now[0])) and \(name(now[1]))!",
                "Inside the final furlong! \(name(now[0])) leads!",
                "One furlong left! It's \(name(now[0]))!",
            ])))
        }

        // The last few seconds: is the winner clear, in a fight, or coming from behind?
        let lateOrder = order(at: duration - 4.6)
        let lateDistances = timeline.distances(at: duration - 4.6)
        let lateText: String
        if lateOrder[0] != winner {
            lateText = fresh(["Here comes \(name(winner))!", "\(name(winner)) is flying late!", "Watch \(name(winner)) on the outside!"])
        } else if lateDistances[winner] - lateDistances[lateOrder[1]] > 3.0 {
            lateText = fresh(["\(name(winner)) is pulling away!", "It's all \(name(winner)) now!", "\(name(winner)) has kicked clear!"])
        } else {
            lateText = fresh([
                "\(name(winner)) and \(name(lateOrder[1])), neck and neck!",
                "It's \(name(winner)) and \(name(lateOrder[1])) to the line!",
                "\(name(lateOrder[1])) won't go away! \(name(winner)) is hanging on!",
            ])
        }
        // Timed to end just before the line, however long the names are.
        // (Measured at the slowest it could be said in that window, so it always fits.)
        let lateAt = max(duration - 0.45 - spoken(lateText, at: duration - 7), duration - 7)
        wishes.append(Wish(time: lateAt, latest: lateAt, rank: 10, kind: .late, goat: winner, text: lateText))

        // Place the lines that matter most first; a line that cannot fit near its moment is dropped.
        var placed: [(start: Double, end: Double, wish: Wish)] = []
        let offText = fresh(["And they're off!", "They're off and running!", "And away they go!"])
        placed.append((0, spoken(offText, at: 0) + breath(at: 0), Wish(time: 0, latest: 0, rank: 11, kind: .off, goat: early, text: offText)))
        let lastWord = duration - 0.4   // everything before the finish is said by here
        for wish in wishes.sorted(by: { ($0.rank, -$0.time) > ($1.rank, -$1.time) }) {
            let pause = breath(at: wish.time)
            let length = spoken(wish.text, at: wish.time) + pause
            var start = wish.time
            var fits = false
            while start <= wish.latest {
                if start + length - pause <= lastWord, !placed.contains(where: { start < $0.end && $0.start < start + length }) {
                    fits = true
                    break
                }
                start += step
            }
            if fits { placed.append((start, start + length, wish)) }
        }
        placed.sort { $0.start < $1.start }

        // Between those the caller never stops. A track caller fills the air with the running order,
        // so that is what goes in every gap, with the cast's roast lines mixed in when heckling is on.
        var used: Set<String> = []
        /// When each line about the running order was last said. A caller does say "still in front"
        /// more than once in a long race, but not twice in half a minute.
        var lastSaid: [String: Double] = [:]
        let again = 30.0
        var turn = 0
        let roles = 7
        var role = rng.nextFace(sides: roles) - 1
        let goatLength = 2.0   // scene units, as on the standings
        func margin(_ lengths: Double) -> String? {
            switch lengths {
            case ..<0.3: return "a nose"
            case ..<0.75: return "half a length"
            case ..<1.5: return "a length"
            case ..<2.5: return "two lengths"
            case ..<3.5: return "three lengths"
            case ..<5: return "four lengths"
            default: return nil
            }
        }
        /// Ways of saying where one part of the field is at `time`. Nothing is said about a place
        /// that is about to change hands.
        func running(_ role: Int, at time: Double) -> [(goat: Int, text: String)] {
            let now = order(at: time), soon = order(at: min(time + 1.5, duration))
            let count = now.count
            guard count >= 2 else { return [] }
            func holds(_ slot: Int) -> Bool { now[slot] == soon[slot] }
            let distances = timeline.distances(at: time)
            func gap(_ ahead: Int, _ behind: Int) -> Double { (distances[now[ahead]] - distances[now[behind]]) / goatLength }
            let first = now[0], second = now[1], last = now[count - 1]
            let mood = drama(at: time)
            // Whether second is eating into the lead or being left, over the next few seconds.
            let later = timeline.distances(at: min(time + 3, duration))
            let trend = (later[first] - later[second]) / goatLength - gap(0, 1)
            let closing = trend < -0.4, clearing = trend > 0.4

            if mood == .driving {
                // Down the stretch: short, urgent, about the ones who can still win it.
                switch role {
                case 0 where holds(0):
                    var lines = ["\(name(first)) digs in!", "\(name(first)) is all out!", "\(name(first)) won't give in!",
                                 "\(name(first)) kicks again!", "\(name(first)) is giving everything!", "Still \(name(first))! Still \(name(first))!"]
                    if let by = margin(gap(0, 1)) { lines += ["\(name(first)) by \(by)!", "It's \(name(first)) by \(by)!"] }
                    else { lines += ["\(name(first)) has flown!", "\(name(first)) is drawing off!"] }
                    if closing { lines += ["Can \(name(first)) hold on?", "\(name(first)) is getting tired!"] }
                    if clearing { lines += ["\(name(first)) is drawing away!", "\(name(first)) finds more!"] }
                    return lines.map { (first, $0) }
                case 1 where holds(1):
                    var lines = ["\(name(second)) is coming!", "\(name(second)) won't go away!", "Here's \(name(second))! Here's \(name(second))!",
                                 "\(name(second)) is still fighting!", "\(name(second)) keeps on coming!"]
                    if closing { lines += ["\(name(second)) is closing with every stride!", "\(name(second)) is gaining! \(name(second)) is gaining!"] }
                    if gap(0, 1) < 0.75 { lines += ["\(name(second)) is right alongside!", "\(name(second)) is at the leader's throat!"] }
                    return lines.map { (second, $0) }
                case 2 where count >= 4 && holds(2) && gap(0, 2) < 4:
                    let third = now[2]
                    return ["And \(name(third)) is in this too!", "\(name(third)) is charging down the outside!", "\(name(third)) is flying late!",
                            "Don't forget \(name(third))!"].map { (third, $0) }
                case 3 where holds(0) && holds(1):
                    var lines = ["\(name(first)) and \(name(second))! \(name(first)) and \(name(second))!", "\(name(first)) or \(name(second))?",
                                 "It's \(name(first))! It's \(name(second))!"]
                    if gap(0, 1) < 1 { lines += ["\(name(first)) and \(name(second)), stride for stride!", "\(name(first)) and \(name(second)), head to head!",
                                                 "Nothing between \(name(first)) and \(name(second))!"] }
                    if count >= 4, gap(0, 2) < 1.5 { lines += ["Three of them across the track!", "Any one of three!"] }
                    if count >= 4, gap(1, 2) > 3 { lines += ["It's a two-goat race!", "These two have it to themselves!"] }
                    return lines.map { (first, $0) }
                default:
                    return []
                }
            }

            let tense = mood == .building
            switch role {
            case 0 where holds(0):
                var lines = ["\(name(first)) shows the way!", "\(name(first)) still in front!", "It's \(name(first)) out in front!",
                             "\(name(first)) leads them along!", "\(name(first)) is setting the pace!", "Still \(name(first)) on the lead!",
                             "\(name(first)) is the one to catch!", "\(name(first)) won't give it up!"]
                if let by = margin(gap(0, 1)) { lines += ["\(name(first)) by \(by)!", "\(name(first)) leads by \(by)!"] }
                else { lines += ["\(name(first)) has gone clear!", "\(name(first)) is out on its own!"] }
                if tense {
                    lines += ["\(name(first)) is being asked the question!", "\(name(first)) has a target on its back!"]
                    if closing { lines += ["\(name(first))'s lead is shrinking!", "They're coming to get \(name(first))!"] }
                    if clearing { lines += ["\(name(first)) is opening up!", "\(name(first)) is stretching them out!"] }
                }
                return lines.map { (first, $0) }
            case 1 where holds(1):
                var lines = ["\(name(second)) sits second!", "\(name(second)) is right there in second!", "\(name(second)) is chasing hard!",
                             "\(name(second)) is tracking the leader!", "\(name(second)) holds second!", "Then it's \(name(second))!"]
                if let by = margin(gap(0, 1)) { lines += ["\(name(second)) is \(by) off the lead!"] }
                if gap(0, 1) < 1 { lines += ["\(name(second)) is breathing down the leader's neck!"] }
                if tense {
                    lines += ["\(name(second)) is winding up!", "\(name(second)) is poised to pounce!"]
                    if closing { lines += ["\(name(second)) is cutting into the lead!", "\(name(second)) is reeling in \(name(first))!"] }
                    if gap(0, 1) < 0.75 { lines += ["\(name(second)) ranges up alongside!"] }
                }
                return lines.map { (second, $0) }
            case 2 where count >= 4 && holds(2):
                let third = now[2]
                var lines = ["\(name(third)) is third!", "\(name(third)) is running third on the outside!", "\(name(third)) is in the hunt in third!",
                             "Then comes \(name(third)) in third!", "\(name(third)) is third and travelling!"]
                if tense { lines += ["\(name(third)) is full of run in third!", "\(name(third)) is lurking in third!"] }
                return lines.map { (third, $0) }
            case 3 where count >= 4 && holds(0) && holds(1):
                var lines = ["\(name(first)) leads from \(name(second))!", "It's \(name(first)), then \(name(second))!",
                             "\(name(first)) and \(name(second)) have it between them!"]
                if holds(2) {
                    lines += ["\(name(first)) leads from \(name(second)), with \(name(now[2])) third!",
                              "It's \(name(first)), then \(name(second)), then \(name(now[2]))!"]
                }
                if let by = margin(gap(0, 1)) { lines += ["\(name(first)) by \(by) from \(name(second))!"] }
                return lines.map { (first, $0) }
            case 4 where count >= 6:
                // Somebody from the middle of the pack, who would otherwise never get a mention.
                let slot = 3 + (rng.nextFace(sides: count - 4) - 1)
                guard abs((soon.firstIndex(of: now[slot]) ?? slot) - slot) <= 1 else { return [] }
                let goat = now[slot]
                var lines = ["\(name(goat)) is midfield!", "\(name(goat)) is tucked in midpack!", "\(name(goat)) needs to get going!",
                             "\(name(goat)) is waiting for a gap!", "\(name(goat)) is stuck in traffic!", "\(name(goat)) has work to do!",
                             "\(name(goat)) is biding its time!"]
                if tense { lines += ["\(name(goat)) is looking for racing room!", "\(name(goat)) has to go now!", "It's now or never for \(name(goat))!"] }
                return lines.map { (goat, $0) }
            case 5 where holds(count - 1):
                var lines = ["\(name(last)) trails the field!", "\(name(last)) is bringing up the rear!", "\(name(last)) has it all to do at the back!",
                             "\(name(last)) is dead last!", "Back to \(name(last)), last of all!", "\(name(last)) is giving them all a start!"]
                if count >= 4 { lines += ["\(name(now[count - 2])) and \(name(last)) are at the back!"] }
                if tense { lines += ["\(name(last)) will need a miracle from there!"] }
                return lines.map { (last, $0) }
            case 6 where count >= 5 && holds(0) && holds(1) && holds(2):
                // The whole front of the field in one breath, the way a caller runs through it.
                let by = margin(gap(0, 1)).map { " by \($0)" } ?? ", well clear"
                var lines = ["\(name(first)) leads\(by), \(name(second)) is second, \(name(now[2])) third, then \(name(now[3])) and \(name(now[4]))!",
                             "It's \(name(first))\(by), from \(name(second)) and \(name(now[2])), with \(name(now[3])) next!"]
                if gap(2, 3) > 2, let back = margin(gap(2, 3)) {
                    lines += ["\(name(first)), \(name(second)), \(name(now[2])), and then it's \(back) back to \(name(now[3]))!"]
                }
                return lines.map { (first, $0) }
            default:
                return []
            }
        }
        func gapFiller(at time: Double, room: Double, after previous: Int?) -> Wish? {
            let flatOut = drama(at: time) == .driving
            func usable(_ options: [(goat: Int, text: String)], sameGoat: Bool, repeats: Bool = false) -> [(goat: Int, text: String)] {
                // Down the stretch a caller says the same thing again and again; before it, not twice in half a minute.
                let wait = flatOut ? 7.0 : again
                return options.filter {
                    (sameGoat || $0.goat != previous) && !said.contains($0.text) && spoken($0.text, at: time) + breath(at: time) <= room
                        && (repeats ? time - (lastSaid[$0.text] ?? -wait) >= wait : !used.contains($0.text))
                }
            }
            func roast() -> [(goat: Int, text: String)] {
                let now = order(at: time)
                let roll = rng.nextFace(sides: 10)
                let target: (goat: Int, moment: RaceCommentary.Moment)
                switch roll {
                case 1, 2: target = (now[0], .leading)
                case 3, 4: target = (now[now.count - 1], .trailing)
                default:
                    let pool = now.flatMap { Array(repeating: $0, count: max(1, goats[$0].character.heckle)) }.filter { $0 != previous }
                    target = (pool.isEmpty ? now[0] : pick(pool), .idle)
                }
                return RaceCommentary.lines(for: goats[target.goat], target.moment)
                    .map { (target.goat, RaceCommentary.fill($0, goats[target.goat])) }
            }
            turn += 1
            var kind = RaceCallLine.Kind.filler
            var options: [(goat: Int, text: String)] = []
            // Every third line is one of the cast's, if there is one that fits. Not down the stretch:
            // nobody cracks a joke with the line in sight.
            if heckling, !flatOut, turn % 3 == 0 {
                options = usable(roast(), sameGoat: true)
                if !options.isEmpty { kind = .roast }
            }
            // Otherwise work through the field: the leader, second, third, the pack, the back.
            for sameGoat in [false, true] where options.isEmpty {
                for _ in 0..<roles where options.isEmpty {
                    options = usable(running(role, at: time), sameGoat: sameGoat)
                    role = (role + 1) % roles
                }
            }
            if options.isEmpty, heckling, !flatOut {
                options = usable(roast(), sameGoat: true)
                if !options.isEmpty { kind = .roast }
            }
            // Everything new has been said: the running order again, rather than silence.
            for _ in 0..<roles where options.isEmpty {
                options = usable(running(role, at: time), sameGoat: true, repeats: true)
                role = (role + 1) % roles
            }
            // A gap too short for any of that still gets a shout.
            if options.isEmpty {
                let leader = order(at: time)[0]
                let shouts = flatOut
                    ? ["What a finish!", "Here they come!", "They're all out!", "To the wire!", "What a stretch drive!",
                       "Listen to that crowd!", "Oh, this is tight!", "Hang on to your drinks!"]
                    : ["What a race!", "Here we go!", "It's wide open!", "Anybody's race!", "Listen to that crowd!",
                       "They're flying now!", "Oh, this is tight!", "Hang on to your drinks!"]
                options = usable(shouts.map { (leader, $0) }, sameGoat: true, repeats: true)
            }
            guard !options.isEmpty else { return nil }
            let choice = pick(options)
            used.insert(choice.text)
            lastSaid[choice.text] = time
            return Wish(time: time, latest: time, rank: 1, kind: kind, goat: choice.goat, text: choice.text)
        }

        var filled = placed
        var cursor = 0.0
        var previous: Int?
        for next in placed + [(start: lateAt - 0.3, end: lateAt, wish: placed[0].wish)] {
            // Not before the field has sorted itself out; after that, one line straight after another.
            var at = max(cursor, 4.0)
            while next.start - at >= 1.0 {
                // Nothing fits while the field is changing places: look again a moment later.
                guard let wish = gapFiller(at: at, room: next.start - at, after: previous) else { at += 0.5; continue }
                let length = spoken(wish.text, at: at) + breath(at: at)
                filled.append((at, at + length, wish))
                previous = wish.goat
                at += length
            }
            cursor = max(cursor, next.end)
            previous = next.wish.goat
        }
        filled.sort { $0.start < $1.start }

        // The finish is called the moment the winner hits the line, whatever else is going on.
        // And it says how it was won: in a photo, in a runaway, from the front all the way or
        // from the back of the field.
        let number = goats[winner].number
        let atTheLine = timeline.distances(at: duration)
        let runnerUp = goats.indices.filter { $0 != winner }.max { atTheLine[$0] < atTheLine[$1] } ?? winner
        let lengths = (atTheLine[winner] - atTheLine[runnerUp]) / goatLength
        let by = margin(lengths)
        let led = orders[sample(5.0)...].allSatisfy { $0[0] == winner }
        let place = halfOrder.firstIndex(of: winner) ?? 0
        let finish: String
        if lengths < 0.75, let by {
            finish = fresh([
                "\(name(winner)) gets there by \(by)! Number \(number), \(name(winner)), in a thriller!",
                "It's \(name(winner)) by \(by)! Number \(number)! What a finish!",
                "\(name(winner)) holds on by \(by)! Number \(number), \(name(winner)), wins it!",
            ])
        } else if led {
            finish = fresh([
                "\(name(winner)) wins it, wire to wire! Number \(number), never headed!",
                "They never caught \(name(winner))! Number \(number) leads every step of the way!",
            ])
        } else if place >= max(3, goats.count / 2) {
            finish = fresh([
                "\(name(winner)) has done it, from the back of the pack! Number \(number), \(name(winner))!",
                "From out of the clouds, it's \(name(winner))! Number \(number) wins it!",
            ])
        } else if lateOrder[0] != winner {
            finish = fresh([
                "\(name(winner)) gets up in the final strides! Number \(number), \(name(winner)), wins it!",
                "\(name(winner)) snatches it on the line! Number \(number), \(name(winner))!",
            ])
        } else if lengths >= 2.5 {
            finish = fresh([
                "\(name(winner)) wins it in a runaway! Number \(number), \(name(winner)), by \(by ?? "daylight")!",
                "\(name(winner)), all alone at the wire! Number \(number) wins for fun!",
            ])
        } else {
            finish = fresh([
                "\(name(winner)) wins it by \(by ?? "daylight")! Number \(number), \(name(winner))!",
                "And it's \(name(winner))! Number \(number) takes it by \(by ?? "daylight")!",
                "\(name(winner)) gets there! Number \(number), \(name(winner)), wins it!",
            ])
        }
        var lines = filled.enumerated().map { offset, entry in
            RaceCallLine(id: offset, time: entry.start, kind: entry.wish.kind, goat: entry.wish.goat, text: entry.wish.text,
                         seconds: spoken(entry.wish.text, at: entry.start), drama: drama(at: entry.start), excitement: heat(at: entry.start))
        }
        lines.append(RaceCallLine(id: lines.count, time: duration, kind: .finish, goat: winner, text: finish,
                                  seconds: seconds(toSay: finish, pace: pace * RaceCallSettings.Energy.quickening(RaceCallLine.finishPace))))
        return lines
    }
}

extension RaceCallScript {
    /// A line as it is said, as against as it is shown. A track caller carries a line along on
    /// one note and drops on its last word ("...is off with the lead"), where an exclamation mark
    /// makes a voice lift the last word instead. So what is sent to be spoken ends each phrase
    /// with a full stop; the caption keeps its exclamation marks. The finish is the one line that
    /// is left as a shout.
    static func cadence(_ text: String, drama: RaceCallLine.Drama) -> String {
        drama == .climax ? text : text.replacingOccurrences(of: "!", with: ".")
    }
}

/// A short line the caller can throw in when there would otherwise be silence. It is true, and
/// so can be said, from `line.time` until `until`.
struct RaceCallSpare: Equatable {
    let line: RaceCallLine
    let until: Double
}

/// One thing the caller says between the call to the post and the off.
struct RaceIntroLine: Equatable {
    let text: String
    /// The goat it is about, if it is about one (lane index).
    let goat: Int?
    let drama: RaceCallLine.Drama
    /// Before the off the caller is warming up: see `RaceCallLine.excitement`.
    var excitement: Double { drama == .settled ? 0.25 : 0.4 }
}

extension RaceCallScript {
    /// The call to the post, said on the start screen after the bugle: where we are and what they
    /// are running for, then how to get in and how long there is. No goat is named, so a voice
    /// service records these once per venue, prize and clock, not once per race.
    static func post(goats: Int, venue: String, prize: String, furlongs: Int, minutes: Int, phones: Bool, seed: UInt64) -> [RaceIntroLine] {
        guard goats >= 2 else { return [] }
        var rng = SeededRNG(seed: seed ^ 0x9057_0CA1_1000)
        func pick<T>(_ options: [T]) -> T { options[rng.nextFace(sides: options.count) - 1] }
        let words = [1: "One", 2: "Two", 3: "Three", 4: "Four", 5: "Five", 6: "Six", 7: "Seven", 8: "Eight", 9: "Nine", 10: "Ten", 11: "Eleven", 12: "Twelve",
                     15: "Fifteen", 20: "Twenty", 30: "Thirty"]
        let field = words[goats] ?? "\(goats)"
        let place = venue.trimmingCharacters(in: .whitespacesAndNewlines)
        let stake = prize.trimmingCharacters(in: .whitespacesAndNewlines)
        let race = "the \(furlongs)-Furlong Dash"
        let welcome: [String]
        switch (place.isEmpty, stake.isEmpty) {
        case (false, false):
            welcome = ["Welcome to \(place) for \(race)! \(field) goats, one winner, and a \(stake) on the line!",
                       "Good evening from \(place)! The goats are coming to the post, and they're running for a \(stake)!",
                       "It's race time at \(place)! \(field) goats go to post, and a \(stake) goes to the winner!"]
        case (false, true):
            welcome = ["Welcome to \(place) for \(race)! \(field) goats, and only one winner!",
                       "It's race time at \(place)! \(field) goats go to post for \(race)!"]
        case (true, false):
            welcome = ["The goats are coming to the post for \(race)! \(field) goats, one winner, and a \(stake) on the line!"]
        case (true, true):
            welcome = ["The goats are coming to the post for \(race)! \(field) goats, and only one winner!"]
        }
        let clock = minutes <= 0 ? "" : "\(words[minutes] ?? "\(minutes)") minute\(minutes == 1 ? "" : "s") to post!"
        let way = phones
            ? pick(["Scan the code and pick your goat!", "Get your phones out, scan the code and pick your goat!"])
            : pick(["Get your tickets in!", "Pick your goat and get your ticket in!"])
        return [RaceIntroLine(text: pick(welcome), goat: nil, drama: .settled),
                RaceIntroLine(text: clock.isEmpty ? way : way + " " + clock, goat: nil, drama: .building)]
    }

    /// In the gate, just before the off: one of the field to keep an eye on, and the field at the
    /// post. Nothing in it gives the result away: the goat picked out is drawn without looking
    /// at who wins. (The welcome and the prize were said at the call to the post: `post`.)
    static func intro(goats: [Goat], heckling: Bool, seed: UInt64) -> [RaceIntroLine] {
        guard goats.count >= 2 else { return [] }
        var rng = SeededRNG(seed: seed ^ 0x1470_0DCE_0057)
        func pick<T>(_ options: [T]) -> T { options[rng.nextFace(sides: options.count) - 1] }
        var lines: [RaceIntroLine] = []

        let index = rng.nextFace(sides: goats.count) - 1
        let goat = goats[index]
        let tagline = goat.tagline.trimmingCharacters(in: .whitespacesAndNewlines)
        var watch = pick(["Keep an eye on number \(goat.number), \(goat.name)", "One to watch: number \(goat.number), \(goat.name)",
                          "Out of lane \(goat.number), \(goat.name)"])
        if heckling, !tagline.isEmpty {
            watch += ". " + tagline + (tagline.last.map { ".!?".contains($0) } == true ? "" : ".")
        } else {
            watch += "!"
        }
        lines.append(RaceIntroLine(text: watch, goat: index, drama: .settled))

        lines.append(RaceIntroLine(text: pick(["They're in the gate!", "The goats are in the gate!", "They're all in. The field is set!"]),
                                   goat: nil, drama: .building))
        return lines
    }
}
