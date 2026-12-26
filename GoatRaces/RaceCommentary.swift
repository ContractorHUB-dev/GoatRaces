import Foundation

/// The running commentary: a roast of whoever each goat is a send-up of.
///
/// The lines themselves belong to the cast (`GoatCharacter.lines`) and are edited in the Back
/// Office. `script` below is seed data: what a fresh install starts with. In a line, `{who}` is the
/// character's name and `{name}` is the name their goat is running under. Keep lines to about 60
/// characters.
enum RaceCommentary {
    enum Moment: String, CaseIterable, Codable {
        case leading, trailing, surging, fading, idle, won

        var label: String {
            switch self {
            case .leading: return "In the lead"
            case .trailing: return "In last place"
            case .surging: return "Moving up"
            case .fading: return "Dropping back"
            case .idle: return "Any time (heckling)"
            case .won: return "Won (Winner screen)"
            }
        }
    }

    static func lines(for goat: Goat, _ moment: Moment) -> [String] {
        let own = goat.character.lines[moment.rawValue] ?? []
        return own.isEmpty ? (GoatCharacter.seedRandoms.lines[moment.rawValue] ?? []) : own
    }

    /// The seed lines for one seed character, with their own name swapped for `{who}` so the lines
    /// follow them if staff rename them.
    static func seedLines(for id: String, about name: String? = nil) -> [String: [String]] {
        var lines: [String: [String]] = [:]
        for (moment, options) in script[id] ?? [:] {
            lines[moment.rawValue] = options.map { line in
                name.map { line.replacingOccurrences(of: $0, with: "{who}") } ?? line
            }
        }
        return lines
    }

    /// The winner's line on the Winner screen. The same race always gets the same line.
    static func winLine(for goat: Goat, seed: UInt64) -> String {
        let options = lines(for: goat, .won)
        guard !options.isEmpty else { return "" }
        return fill(options[Int(seed % UInt64(options.count))], goat)
    }

    static func fill(_ line: String, _ goat: Goat) -> String {
        line.replacingOccurrences(of: "{name}", with: goat.name)
            .replacingOccurrences(of: "{who}", with: who(goat))
    }

    /// Who a line is about. A venue's own character is called by name ("Mike"), whatever their
    /// goat is running as. The seed cast's names ("Rookie", "Big Boss") are not on any screen now
    /// that their goats run under racehorse names, so those goats are called what they run as.
    static func who(_ goat: Goat) -> String {
        let character = goat.character
        if character.isRandoms { return goat.name }
        let seedName = GoatCharacter.seedCast.first { $0.id == character.id }?.name
        if seedName == character.name, !goat.name.localizedCaseInsensitiveContains(character.name) { return goat.name }
        return character.name
    }

    private static let script: [String: [Moment: [String]]] = [
        "rookie": [
            .leading: [
                "{who}'s in the lead. Nobody tell him, he'll screw it up.",
                "{who} leads! Even a blind goat finds the trough sometimes.",
                "{who}'s out front. He thinks he's being chased.",
                "{who} is winning. Check the track for a gas leak.",
            ],
            .trailing: [
                "{who}'s dead last and couldn't be prouder.",
                "{who} stopped to ask a seagull for directions.",
                "{who}'s in last. Nobody showed him where the finish is.",
                "{who}'s bringing up the rear. Somebody has to, and it's always him.",
            ],
            .surging: [
                "{who}'s moving up! Complete accident.",
                "{who} just passed somebody. Check him for a head injury.",
                "{who} is gaining. He thinks the bar's closing.",
            ],
            .fading: [
                "{who} forgot which way the finish line is.",
                "{who} tripped over his own ass. Again.",
                "{who}'s falling back. He saw something shiny.",
            ],
            .idle: [
                "{who} locked his keys in the starting gate.",
                "{who} just comped the whole track a round. By mistake.",
                "{who} is running with his fly down.",
                "{who} thinks this is the warm-up.",
                "{who} couldn't find his ass with both hooves and a map.",
                "Somebody taped a sign to {who}. He hasn't noticed.",
                "{who}'s wearing a traffic cone. It's the smartest thing on him.",
                "{who} wrote the schedule. That's why nobody's here.",
                "{who} would like you to know he's trying his best.",
                "Dammit, {who}.",
            ],
            .won: [
                "{who} won. We checked twice. Then a third time.",
                "{who} won. Nobody is more confused than {who}.",
                "{who} won. Enjoy it, pal. It's not happening again.",
            ],
        ],
        "boss": [
            .leading: [
                "{who} leads. He'll be insufferable for a week.",
                "{who}'s in front, per the memo he sent himself.",
                "{who} leads. Yes, he saw. Yes, he'll bring it up.",
            ],
            .trailing: [
                "{who}'s last. He's calling it 'leading from behind.'",
                "{who}'s in the back, micromanaging everyone's ass.",
                "{who}'s in last. This will be the rookie's fault by morning.",
            ],
            .surging: [
                "{who} just scheduled a meeting with the lead pack.",
                "{who}'s charging. Somebody mentioned labor cost.",
                "{who}'s moving up. He smelled money.",
            ],
            .fading: [
                "{who} stepped out to take a call. It was his accountant.",
                "{who}'s fading. Blame will be assigned at the next meeting.",
                "{who} slowed down to tell someone how busy he is.",
            ],
            .idle: [
                "{who} is delegating his running.",
                "{who} would like everyone to circle back.",
                "{who}'s crown is a business expense.",
                "{who} says this could've been an email.",
                "{who} has a big idea. God help us all.",
                "{who} signs the checks. Laugh at his jokes.",
            ],
            .won: [
                "{who} won. He will not shut up about it.",
                "{who} won. The meeting about it is at 9.",
                "{who} won. Of course the boss's goat won.",
            ],
        ],
        "surfer": [
            .leading: [
                "{who} leads. Says the swell is just right.",
                "{who}'s out front. Totally stoked.",
                "{who} leads. First time he's been early for anything.",
            ],
            .trailing: [
                "{who}'s in last. No worries, he says. None at all.",
                "{who}'s hanging back, waiting for a better set.",
                "{who}'s last. He stopped to wax the board.",
            ],
            .surging: [
                "{who} caught a wave.",
                "{who}'s flying. Somebody said the surf's up.",
                "{who}'s moving up. Hang ten, you beautiful idiot.",
            ],
            .fading: [
                "{who} wiped out. Again.",
                "{who} pulled over to check the tide chart.",
                "{who}'s fading. There's sand in everything he owns.",
            ],
            .idle: [
                "{who} brought a surfboard to a goat race.",
                "{who} hasn't worn shoes since June.",
                "{who} calls everybody dude. Even the goats.",
                "{who} lives in a van. By choice, he says.",
                "{who} is paying his tab in sand dollars.",
                "{who} will get a real job after summer. Which summer, he won't say.",
            ],
            .won: [
                "{who} wins! Gnarly.",
                "{who} won. He'd celebrate, but the surf's up.",
            ],
        ],
        "ladyship": [
            .leading: [
                "{who} leads. She'd still like to speak to someone.",
                "{who}'s in front. It's fine. She's had better.",
                "{who} leads, and has several suggestions for the others.",
            ],
            .trailing: [
                "{who}'s in last and the manager is going to hear about it.",
                "{who}'s last. She's sending the whole damn race back.",
                "{who}'s in the back. This is not what she ordered.",
            ],
            .surging: [
                "{who}'s moving up. The goat ahead was in her way.",
                "{who} sent third place back. She ordered first.",
                "{who}'s charging. Somebody told her she couldn't.",
            ],
            .fading: [
                "{who} stopped to complain about the sand. Too sandy.",
                "{who}'s fading. Her lane was cold when it arrived.",
                "{who} slowed down to correct a stranger.",
            ],
            .idle: [
                "{who} has notes.",
                "{who} asked for the finish line on the side.",
                "{who} wants to know who's in charge. She's been told. She's still asking.",
                "{who} says the ocean is too loud.",
                "{who}'s not mad. She's disappointed. And mad.",
                "{who} tips ten percent. On a good day.",
                "{who} would like a different lane. Not that one either.",
            ],
            .won: [
                "{who} won. Two stars. The service was slow.",
                "{who} won. She'd like the trophy remade.",
            ],
        ],
        "brainiac": [
            .leading: [
                "{who} leads. She told you so. She'll tell you again.",
                "{who}'s in front. Shocking no one, least of all {who}.",
                "{who} leads. She'd explain how, but you wouldn't get it.",
            ],
            .trailing: [
                "{who}'s in last. She says it's a strategy. It's not.",
                "{who}'s last. Somebody else's crap broke again.",
                "{who}'s in the back, judging everyone's form.",
            ],
            .surging: [
                "{who} found a bug in the goat ahead and exploited it.",
                "{who}'s moving up. She automated her legs.",
                "{who}'s gaining. Out of pure spite.",
            ],
            .fading: [
                "{who} stopped to fix the rookie's mess. Again.",
                "{who}'s fading. She's answering emails mid-gallop.",
                "{who} slowed down to roll her eyes properly.",
            ],
            .idle: [
                "{who}'s running this race off a laptop.",
                "{who} has a spreadsheet that says you're an idiot.",
                "{who} built an app for this. You're welcome.",
                "{who}'s smartass remark is still loading.",
                "{who} is the brains here. It's not a high bar.",
                "{who} could do your job. She has. It was easy.",
            ],
            .won: [
                "{who} won. There's already a dashboard about it.",
                "{who} won. She called it. She always calls it.",
            ],
        ],
        "catlady": [
            .leading: [
                "{who} leads. Her cats could not give less of a crap.",
                "{who}'s in front. The cats are navigating.",
                "{who} leads. She's fast for someone carrying three cats.",
            ],
            .trailing: [
                "{who}'s last. She stopped to adopt another cat.",
                "{who}'s in the back. One of the cats is steering.",
                "{who}'s in last. The cat on her head can't see either.",
            ],
            .surging: [
                "{who}'s flying. It's somebody's dinner time.",
                "{who}'s moving up. The cats smell tuna.",
                "{who}'s gaining. Something rattled a treat bag.",
            ],
            .fading: [
                "{who} pulled over to pet a stray.",
                "{who}'s fading. A cat fell off. It's fine. It's used to it.",
                "{who} slowed down. One cat's walking in circles again.",
            ],
            .idle: [
                "{who} has cats. Plural. So very plural.",
                "{who}'s cats have more issues than the bar tab.",
                "{who} will show you photos. All nine hundred.",
                "One of {who}'s cats only walks in circles. It's still beating the rookie.",
                "{who} named every cat after a cocktail.",
                "{who} is covered in cat hair and at peace with it.",
            ],
            .won: [
                "{who} won. The cats peed on the trophy.",
                "{who} won. The cats remain unimpressed.",
            ],
        ],
        "randoms": [
            .leading: [
                "{name} leads! Drinks are still full price.",
                "{name} is out front and getting cocky.",
                "{name} leads. Somebody check that goat's ID.",
            ],
            .trailing: [
                "{name} is saving it for last call.",
                "{name} is in last. Hungover. Classic.",
                "{name} is dead last and blaming the bartender.",
            ],
            .surging: [
                "{name} just smelled the fryer.",
                "{name} is charging like the kitchen closes in five.",
                "{name} is moving up. Somebody yelled 'free shots.'",
            ],
            .fading: [
                "{name} stopped for a smoke break.",
                "{name} is fading. Shouldn't have had the chowder.",
                "{name} hit the wall. And then the bar.",
            ],
            .idle: [
                "{name} would like to split the check eight ways.",
                "{name} is only here for the free bread.",
                "{name} is running a tab.",
                "{name} tips like crap.",
                "{name} has been cut off twice tonight.",
                "{name} swears this is the last one.",
            ],
            .won: [
                "{name} wins! Tip your bartenders.",
                "{name} wins. Next round's on nobody.",
            ],
        ],
    ]
}

/// Picks what to say next: reacts when the order changes, otherwise heckles someone at random.
struct RaceCommentator {
    private var used: Set<String> = []
    private var previousPlaces: [Int]?
    private var previousGoat: Int?

    /// `order` is goat indices, first place first.
    mutating func next<R: RandomNumberGenerator>(order: [Int], goats: [Goat], using rng: inout R) -> (goat: Int, text: String) {
        var places = Array(repeating: 0, count: order.count)
        for (place, goat) in order.enumerated() { places[goat] = place }
        defer { previousPlaces = places }

        var pick: (goat: Int, moment: RaceCommentary.Moment)?
        if let before = previousPlaces, before.count == places.count {
            let moves = order.map { (goat: $0, gained: before[$0] - places[$0]) }
            if let leader = order.first, before[leader] != 0 {
                pick = (leader, .leading)
            } else if let mover = moves.max(by: { $0.gained < $1.gained }), mover.gained >= 2 {
                pick = (mover.goat, .surging)
            } else if let mover = moves.min(by: { $0.gained < $1.gained }), mover.gained <= -2 {
                pick = (mover.goat, .fading)
            }
            // Don't narrate every shuffle; leave room for heckling.
            if pick != nil, Int.random(in: 0..<4, using: &rng) == 0 { pick = nil }
        }
        if pick == nil {
            switch Int.random(in: 0..<10, using: &rng) {
            case 0, 1: pick = (order[0], .leading)
            case 2, 3: pick = (order[order.count - 1], .trailing)
            default:
                // Some get picked on more than others (the rookie: three times as often). Them's the rules.
                let pool = order.flatMap { Array(repeating: $0, count: max(1, goats[$0].character.heckle)) }
                let fresh = pool.filter { $0 != previousGoat }
                pick = ((fresh.isEmpty ? pool : fresh).randomElement(using: &rng) ?? order[0], .idle)
            }
        }

        let (goat, moment) = pick ?? (order[0], .idle)
        previousGoat = goat
        let options = RaceCommentary.lines(for: goats[goat], moment)
        let unused = options.filter { !used.contains($0) }
        let line = (unused.isEmpty ? options : unused).randomElement(using: &rng) ?? ""
        used.insert(line)
        return (goat, RaceCommentary.fill(line, goats[goat]))
    }
}
