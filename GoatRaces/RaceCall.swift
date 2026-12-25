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
        /// Whether the off, the stretch and the finish are shouted.
        var shouts: Bool { self == .flatOut }
        /// The Apple TV's own voice: 0.5 is its ordinary rate.
        var speechRate: Float { [.lively: 0.54, .hyped: 0.58, .flatOut: 0.62][self] ?? 0.56 }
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

    /// The lines the race builds to: called loudest.
    var isPeak: Bool { kind == .off || kind == .stretch || kind == .late || kind == .finish }

    init(id: Int, time: Double, kind: Kind, goat: Int, text: String, seconds: Double? = nil) {
        self.id = id
        self.time = time
        self.kind = kind
        self.goat = goat
        self.text = text
        self.seconds = seconds ?? RaceCallScript.seconds(toSay: text)
    }
}

/// Writes the call for one race.
///
/// The race is already decided and `RaceTimeline` knows where every goat is at every moment, so
/// the whole call can be written before the off: the break, each change of leader, anyone making
/// a move, the half, the stretch and the finish, and between them the running order and the
/// cast's roast lines, so the caller talks from the off to the line. Writing
/// it up front is what lets a voice service record the lines in time.
enum RaceCallScript {
    /// Seconds between samples of the running order.
    private static let step = 0.25
    /// Silence left between two lines.
    private static let breath = 0.3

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

    static func plan(timeline: RaceTimeline, goats: [Goat], winner: Int, heckling: Bool, seed: UInt64, pace: Double = 1) -> [RaceCallLine] {
        guard goats.count == timeline.goatCount, goats.indices.contains(winner), timeline.duration > 6 else { return [] }
        // A quicker caller says each line sooner, so more of them fit.
        func spoken(_ text: String) -> Double { seconds(toSay: text, pace: pace) }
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
                    wishes.append(Wish(time: time, latest: time + 1.6, rank: 6, kind: .lead, goat: front, text: fresh([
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
                        wishes.append(Wish(time: time, latest: time + 2.0, rank: 5, kind: .mover, goat: goat, text: fresh([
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

        // The half and the stretch, by how much of the course is run, not by the clock.
        func time(atProgress wanted: Double) -> Double {
            var low = 0.0, high = duration
            for _ in 0..<24 {
                let mid = (low + high) / 2
                if timeline.progress(at: mid) < wanted { low = mid } else { high = mid }
            }
            return high
        }
        let half = time(atProgress: 0.5)
        let halfOrder = order(at: half)
        wishes.append(Wish(time: half, latest: half + 2.0, rank: 7, kind: .halfway, goat: halfOrder[0], text: fresh([
            "Halfway home, it's \(name(halfOrder[0])) in front, \(name(halfOrder[1])) second!",
            "At the half, \(name(halfOrder[0])) leads, \(name(halfOrder[1])) right there!",
        ])))
        let stretch = min(time(atProgress: 0.76), duration - 9)
        if stretch > half + 4 {
            let now = order(at: stretch)
            wishes.append(Wish(time: stretch, latest: stretch + 1.5, rank: 9, kind: .stretch, goat: now[0], text: fresh([
                "Down the stretch they come! \(name(now[0])) leads, \(name(now[1])) is chasing!",
                "Into the stretch! It's \(name(now[0])), with \(name(now[1])) closing!",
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
        let lateAt = max(duration - 0.5 - spoken(lateText), duration - 7)
        wishes.append(Wish(time: lateAt, latest: lateAt, rank: 10, kind: .late, goat: winner, text: lateText))

        // Place the lines that matter most first; a line that cannot fit near its moment is dropped.
        var placed: [(start: Double, end: Double, wish: Wish)] = []
        let offText = fresh(["And they're off!", "They're off and running!", "And away they go!"])
        placed.append((0, spoken(offText) + breath, Wish(time: 0, latest: 0, rank: 11, kind: .off, goat: early, text: offText)))
        let lastWord = duration - 0.4   // everything before the finish is said by here
        for wish in wishes.sorted(by: { ($0.rank, -$0.time) > ($1.rank, -$1.time) }) {
            let length = spoken(wish.text) + breath
            var start = wish.time
            var fits = false
            while start <= wish.latest {
                if start + length - breath <= lastWord, !placed.contains(where: { start < $0.end && $0.start < start + length }) {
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
        var role = rng.nextFace(sides: 6) - 1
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
            switch role {
            case 0 where holds(0):
                var lines = ["\(name(first)) shows the way!", "\(name(first)) still in front!", "It's \(name(first)) out in front!",
                             "\(name(first)) leads them along!", "\(name(first)) is setting the pace!", "Still \(name(first)) on the lead!",
                             "\(name(first)) is the one to catch!", "\(name(first)) won't give it up!"]
                if let by = margin(gap(0, 1)) { lines += ["\(name(first)) by \(by)!", "\(name(first)) leads by \(by)!"] }
                else { lines += ["\(name(first)) has gone clear!", "\(name(first)) is out on its own!"] }
                return lines.map { (first, $0) }
            case 1 where holds(1):
                var lines = ["\(name(second)) sits second!", "\(name(second)) is right there in second!", "\(name(second)) is chasing hard!",
                             "\(name(second)) is tracking the leader!", "\(name(second)) holds second!", "Then it's \(name(second))!"]
                if let by = margin(gap(0, 1)) { lines += ["\(name(second)) is \(by) off the lead!"] }
                if gap(0, 1) < 1 { lines += ["\(name(second)) is breathing down the leader's neck!"] }
                return lines.map { (second, $0) }
            case 2 where count >= 4 && holds(2):
                let third = now[2]
                return ["\(name(third)) is third!", "\(name(third)) is running third on the outside!", "\(name(third)) is in the hunt in third!",
                        "Then comes \(name(third)) in third!", "\(name(third)) is third and travelling!"].map { (third, $0) }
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
                return ["\(name(goat)) is midfield!", "\(name(goat)) is tucked in midpack!", "\(name(goat)) needs to get going!",
                        "\(name(goat)) is waiting for a gap!", "\(name(goat)) is stuck in traffic!", "\(name(goat)) has work to do!",
                        "\(name(goat)) is biding its time!"].map { (goat, $0) }
            case 5 where holds(count - 1):
                var lines = ["\(name(last)) trails the field!", "\(name(last)) is bringing up the rear!", "\(name(last)) has it all to do at the back!",
                             "\(name(last)) is dead last!", "Back to \(name(last)), last of all!", "\(name(last)) is giving them all a start!"]
                if count >= 4 { lines += ["\(name(now[count - 2])) and \(name(last)) are at the back!"] }
                return lines.map { (last, $0) }
            default:
                return []
            }
        }
        func gapFiller(at time: Double, room: Double, after previous: Int?) -> Wish? {
            func usable(_ options: [(goat: Int, text: String)], sameGoat: Bool, repeats: Bool = false) -> [(goat: Int, text: String)] {
                options.filter {
                    (sameGoat || $0.goat != previous) && !said.contains($0.text) && spoken($0.text) + breath <= room
                        && (repeats ? time - (lastSaid[$0.text] ?? -again) >= again : !used.contains($0.text))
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
            // Every third line is one of the cast's, if there is one that fits.
            if heckling, turn % 3 == 0 {
                options = usable(roast(), sameGoat: true)
                if !options.isEmpty { kind = .roast }
            }
            // Otherwise work through the field: the leader, second, third, the pack, the back.
            for sameGoat in [false, true] where options.isEmpty {
                for _ in 0..<6 where options.isEmpty {
                    options = usable(running(role, at: time), sameGoat: sameGoat)
                    role = (role + 1) % 6
                }
            }
            if options.isEmpty, heckling {
                options = usable(roast(), sameGoat: true)
                if !options.isEmpty { kind = .roast }
            }
            // Everything new has been said: the running order again, rather than silence.
            for _ in 0..<6 where options.isEmpty {
                options = usable(running(role, at: time), sameGoat: true, repeats: true)
                role = (role + 1) % 6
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
                let length = spoken(wish.text) + breath
                filled.append((at, at + length, wish))
                previous = wish.goat
                at += length
            }
            cursor = max(cursor, next.end)
            previous = next.wish.goat
        }
        filled.sort { $0.start < $1.start }

        // The finish is called the moment the winner hits the line, whatever else is going on.
        let number = goats[winner].number
        let finish = fresh([
            "\(name(winner)) wins it! Number \(number), \(name(winner))!",
            "And it's \(name(winner))! Number \(number) takes it!",
            "\(name(winner)) gets there! Number \(number), \(name(winner)), wins it!",
        ])
        var lines = filled.enumerated().map { offset, entry in
            RaceCallLine(id: offset, time: entry.start, kind: entry.wish.kind, goat: entry.wish.goat, text: entry.wish.text, seconds: spoken(entry.wish.text))
        }
        lines.append(RaceCallLine(id: lines.count, time: duration, kind: .finish, goat: winner, text: finish, seconds: spoken(finish)))
        return lines
    }
}
