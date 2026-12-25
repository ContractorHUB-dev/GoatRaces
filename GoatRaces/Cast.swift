import Foundation

/// One member of the cast: somebody a goat can be a send-up of.
///
/// None of this is fixed. The cast lives in `RaceSettings` and staff can rename, add and remove
/// characters, and change their names, lines, costume and running style, in the Back Office.
/// `seedCast` and `seedRandoms` below are only what a fresh install starts with.
struct GoatCharacter: Equatable, Identifiable {
    /// What the goat wears (built in `GoatNode`).
    enum Costume: String, Codable, CaseIterable, Identifiable {
        case none, trafficCone, crown, surfboard, pearls, laptop, cats
        var id: String { rawValue }

        var label: String {
            switch self {
            case .none: return "Nothing"
            case .trafficCone: return "Traffic cone and KICK ME sign"
            case .crown: return "Crown"
            case .surfboard: return "Surfboard on a roof rack"
            case .pearls: return "Pearls"
            case .laptop: return "Glasses and a laptop"
            case .cats: return "Three cats"
            }
        }
    }

    /// How the goat carries itself. Body language only; the dice still decide the race.
    enum Gait: String, Codable, CaseIterable, Identifiable {
        case plain, bumbling, prancing, mellow, prissy, efficient, careful
        var id: String { rawValue }

        var label: String {
            switch self {
            case .plain: return "Normal"
            case .bumbling: return "Bumbling (weaves, trips)"
            case .prancing: return "Prancing, chest out"
            case .mellow: return "Loose and easy"
            case .prissy: return "Nose in the air"
            case .efficient: return "No wasted motion"
            case .careful: return "Careful"
            }
        }
    }

    static let randomsID = "randoms"

    var id: String
    /// Who they are, e.g. "Rookie". `{who}` in their lines.
    var name: String
    /// The names their goat can run under. One is drawn per race.
    var names: [String] = []
    /// Shown under the name on the Ready screen. One is drawn per race.
    var taglines: [String] = []
    /// What gets said about them, keyed by `RaceCommentary.Moment.rawValue`. A moment with no lines
    /// borrows the randoms' lines.
    var lines: [String: [String]] = [:]
    var costume: Costume = .none
    var gait: Gait = .plain
    var odds: RaceSettings.Odds = .fair
    /// How often they get picked on: 1 is like anyone else, 3 is three times as often.
    var heckle: Int = 1

    /// The goats that fill the lanes the cast leaves empty.
    var isRandoms: Bool { id == Self.randomsID }

    /// The same character, borrowing `other`'s lines for every moment it has none of its own for.
    func filled(from other: GoatCharacter) -> GoatCharacter {
        var copy = self
        for moment in RaceCommentary.Moment.allCases where (copy.lines[moment.rawValue] ?? []).isEmpty {
            if let borrowed = other.lines[moment.rawValue], !borrowed.isEmpty { copy.lines[moment.rawValue] = borrowed }
        }
        return copy
    }

    /// The same character with only the names, taglines and lines the venue's tone allows.
    func toned(_ tone: Venue.Tone) -> GoatCharacter {
        guard tone != .anything else { return self }
        var copy = self
        copy.names = names.filter(tone.allows)
        copy.taglines = taglines.filter(tone.allows)
        copy.lines = lines.mapValues { $0.filter(tone.allows) }
        return copy
    }
}

extension GoatCharacter: Codable {
    // Field by field, so a character posted with only a name is still a character.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        names = try c.decodeIfPresent([String].self, forKey: .names) ?? []
        taglines = try c.decodeIfPresent([String].self, forKey: .taglines) ?? []
        lines = try c.decodeIfPresent([String: [String]].self, forKey: .lines) ?? [:]
        costume = try c.decodeIfPresent(Costume.self, forKey: .costume) ?? .none
        gait = try c.decodeIfPresent(Gait.self, forKey: .gait) ?? .plain
        odds = try c.decodeIfPresent(RaceSettings.Odds.self, forKey: .odds) ?? .fair
        heckle = try c.decodeIfPresent(Int.self, forKey: .heckle) ?? 1
    }
}

// MARK: The seed

extension GoatCharacter {
    /// The cast a fresh install starts with: six characters every bar has, nobody real. Their
    /// names, taglines and lines are in `GoatNames` and `RaceCommentary`. A venue makes the cast its
    /// own in the Back Office, or loads a profile (the Boon Street team's is in `docs/profiles`).
    static let seedCast: [GoatCharacter] = {
        let people: [(id: String, name: String, costume: Costume, gait: Gait, heckle: Int)] = [
            ("rookie", "Rookie", .trafficCone, .bumbling, 3),        // new here; gets picked on, and loved
            ("boss", "Big Boss", .crown, .prancing, 1),              // runs the place, and says so
            ("surfer", "Surfer Dude", .surfboard, .mellow, 1),       // in no hurry at all
            ("ladyship", "Her Ladyship", .pearls, .prissy, 1),       // the regular with notes
            ("brainiac", "Brainiac", .laptop, .efficient, 1),        // the brains, and she knows it
            ("catlady", "Cat Lady", .cats, .careful, 1),             // outnumbered by her cats
        ]
        return people.enumerated().map { index, person in
            GoatCharacter(id: person.id, name: person.name, names: GoatNames.team[index],
                          taglines: GoatNames.taglines[person.id] ?? [],
                          lines: RaceCommentary.seedLines(for: person.id),
                          costume: person.costume, gait: person.gait, heckle: person.heckle)
        }
    }()

    /// The ids of the cast the app first shipped with (the Boon Street team). A TV that still has
    /// them is moved to the seed cast once: see `SettingsStore`.
    static let firstSeedIDs: Set<String> = ["jake", "brandon", "sydney", "kim", "sarah", "ashley"]

    static let seedRandoms = GoatCharacter(id: randomsID, name: "The randoms", names: GoatNames.wildcards,
                                           taglines: GoatNames.taglines[randomsID] ?? [],
                                           lines: RaceCommentary.seedLines(for: randomsID))

    /// The randoms without the jokes only Narragansett gets: what a new venue starts with.
    static let genericRandoms: GoatCharacter = {
        var randoms = seedRandoms
        randoms.names = GoatNames.wildcards.filter { !GoatNames.localOnly.contains($0) } + GoatNames.anywhere
        randoms.taglines += GoatNames.anywhereTaglines.filter { !randoms.taglines.contains($0) }
        return randoms
    }()

    /// Lines that suit any room. The last resort when a character, the randoms and the tone
    /// between them leave nothing to say.
    static let plainSpoken = GoatCharacter(id: randomsID, name: "The randoms", lines: [
        RaceCommentary.Moment.leading.rawValue: ["{name} takes the lead!", "{name} is out in front.", "It's {name} by a nose."],
        RaceCommentary.Moment.trailing.rawValue: ["{name} is bringing up the rear.", "{name} is taking the scenic route."],
        RaceCommentary.Moment.surging.rawValue: ["{name} is making a move!", "Here comes {name}!"],
        RaceCommentary.Moment.fading.rawValue: ["{name} is running out of steam.", "{name} is slipping back."],
        RaceCommentary.Moment.idle.rawValue: ["{name} stopped to eat the scenery.", "{name} is thinking about lunch.",
                                             "{name} would like a word with the manager."],
        RaceCommentary.Moment.won.rawValue: ["{name} wins!", "{name} takes it. What a goat."],
    ])
}
