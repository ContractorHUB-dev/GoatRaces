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
            .replacingOccurrences(of: "{who}", with: goat.character.isRandoms ? goat.name : goat.character.name)
    }

    private static let script: [String: [Moment: [String]]] = [
        "jake": [
            .leading: [
                "Jake's in the lead. Nobody tell him, he'll screw it up.",
                "Jake leads! Even a blind goat finds the trough sometimes.",
                "Jake's out front. He thinks he's being chased.",
                "Jake is winning. Check the track for a gas leak.",
            ],
            .trailing: [
                "Jake's dead last and couldn't be prouder.",
                "Jake stopped to ask a seagull for directions.",
                "Jake's in last. He's the manager, he's delegating the running.",
                "Jake's bringing up the rear. Somebody has to, and it's always Jake.",
            ],
            .surging: [
                "Jake's moving up! Complete accident.",
                "Jake just passed somebody. Check him for a head injury.",
                "Jake is gaining. He thinks the bar's closing.",
            ],
            .fading: [
                "Jake forgot which way the finish line is.",
                "Jake tripped over his own ass. Again.",
                "Jake's falling back. He saw something shiny.",
            ],
            .idle: [
                "Jake locked his keys in the starting gate.",
                "Jake just comped the whole track a round. By mistake.",
                "Jake is running with his fly down.",
                "Jake thinks this is the warm-up.",
                "Jake couldn't find his ass with both hooves and a map.",
                "Somebody taped a sign to Jake. He hasn't noticed.",
                "Jake's wearing a traffic cone. It's the smartest thing on him.",
                "Jake wrote the schedule. That's why nobody's here.",
                "Jake would like you to know he's trying his best.",
                "Dammit, Jake.",
            ],
            .won: [
                "Jake won. We checked twice. Then a third time.",
                "Jake won. Nobody is more confused than Jake.",
                "Jake won. Enjoy it, pal. It's not happening again.",
            ],
        ],
        "brandon": [
            .leading: [
                "Brandon leads. He'll be insufferable for a week.",
                "Brandon's in front, per the memo he sent himself.",
                "Brandon leads. Yes, he saw. Yes, he'll bring it up.",
            ],
            .trailing: [
                "Brandon's last. He's calling it 'leading from behind.'",
                "Brandon's in the back, micromanaging everyone's ass.",
                "Brandon's in last. This will be Jake's fault by morning.",
            ],
            .surging: [
                "Brandon just scheduled a meeting with the lead pack.",
                "Brandon's charging. Somebody mentioned labor cost.",
                "Brandon's moving up. He smelled money.",
            ],
            .fading: [
                "Brandon stepped out to take a call. It was his mom.",
                "Brandon's fading. Blame will be assigned at the next meeting.",
                "Brandon slowed down to tell someone how busy he is.",
            ],
            .idle: [
                "Brandon is delegating his running.",
                "Brandon would like everyone to circle back.",
                "Brandon's crown is a business expense.",
                "Brandon says this could've been an email.",
                "Brandon has a big idea. God help us all.",
                "Brandon signs the checks. Laugh at his jokes.",
            ],
            .won: [
                "Brandon won. He will not shut up about it.",
                "Brandon won. The meeting about it is at 9.",
                "Brandon won. Of course the boss's goat won.",
            ],
        ],
        "sydney": [
            .leading: [
                "Sydney leads. Five stars, would kick ass again.",
                "Sydney's out front. The Surf Shack runs itself. (It doesn't.)",
                "Sydney leads. Great location, close to the finish.",
            ],
            .trailing: [
                "Sydney's in last. Checkout's not 'til eleven, relax.",
                "Sydney's hanging back. Somebody clogged the Surf Shack toilet.",
                "Sydney's last. She'll make it up on the cleaning fee.",
            ],
            .surging: [
                "Sydney caught a wave.",
                "Sydney's flying. A guest just asked for more towels.",
                "Sydney's moving up. Early check-in approved.",
            ],
            .fading: [
                "Sydney stopped to answer a one-star review.",
                "Sydney pulled over to fluff a pillow.",
                "Sydney's fading. Somebody left sand in the bed.",
            ],
            .idle: [
                "Sydney married the boss. She gets the good parking.",
                "Sydney left a mint on your lane.",
                "Sydney's charging a cleaning fee for this race.",
                "Sydney brought a surfboard to a goat race.",
                "Sydney has seen what you people do to a rental.",
                "Sydney puts up with Brandon. Give her a medal.",
            ],
            .won: [
                "Sydney wins! Cleaning fee still applies.",
                "Sydney won. Superhost. Super goat. Super over it.",
            ],
        ],
        "kim": [
            .leading: [
                "Kim leads. She'd still like to speak to someone.",
                "Kim's in front. It's fine. She's had better.",
                "Kim leads, and has several suggestions for the others.",
            ],
            .trailing: [
                "Kim's in last and Jake is going to hear about it.",
                "Kim's last. She's sending the whole damn race back.",
                "Kim's in the back. This is not what she ordered.",
            ],
            .surging: [
                "Kim's moving up. The goat ahead was in her way.",
                "Kim sent third place back. She ordered first.",
                "Kim's charging. Somebody told her she couldn't.",
            ],
            .fading: [
                "Kim stopped to complain about the sand. Too sandy.",
                "Kim's fading. Her lane was cold when it arrived.",
                "Kim slowed down to correct a stranger.",
            ],
            .idle: [
                "Kim has notes.",
                "Kim asked for the finish line on the side.",
                "Kim wants to know who's in charge. It's her son. She's still asking.",
                "Kim says the ocean is too loud.",
                "Kim's not mad. She's disappointed. And mad.",
                "Kim raised Brandon. So that's her fault.",
                "Kim would like a different lane. Not that one either.",
            ],
            .won: [
                "Kim won. Two stars. The service was slow.",
                "Kim won. She'd like the trophy remade.",
            ],
        ],
        "sarah": [
            .leading: [
                "Sarah leads. She told you so. She'll tell you again.",
                "Sarah's in front. Shocking no one, least of all Sarah.",
                "Sarah leads. She'd explain how, but you wouldn't get it.",
            ],
            .trailing: [
                "Sarah's in last. She says it's a strategy. It's not.",
                "Sarah's last. Somebody else's crap broke again.",
                "Sarah's in the back, judging everyone's form.",
            ],
            .surging: [
                "Sarah found a bug in the goat ahead and exploited it.",
                "Sarah's moving up. She automated her legs.",
                "Sarah's gaining. Out of pure spite.",
            ],
            .fading: [
                "Sarah stopped to fix Jake's mess. Again.",
                "Sarah's fading. She's answering emails mid-gallop.",
                "Sarah slowed down to roll her eyes properly.",
            ],
            .idle: [
                "Sarah's running this race off a laptop.",
                "Sarah has a spreadsheet that says you're an idiot.",
                "Sarah built an app for this. You're welcome.",
                "Sarah's smartass remark is still loading.",
                "Sarah is the brains here. It's not a high bar.",
                "Sarah could do your job. She has. It was easy.",
            ],
            .won: [
                "Sarah won. There's already a dashboard about it.",
                "Sarah won. She called it. She always calls it.",
            ],
        ],
        "ashley": [
            .leading: [
                "Ashley leads. Her cats could not give less of a crap.",
                "Dr. Ashley's in front. Somebody page Dr. Ashley.",
                "Ashley leads. She's fast for someone carrying three cats.",
            ],
            .trailing: [
                "Ashley's last. She stopped to adopt another cat.",
                "Ashley's in the back. One of the cats is steering.",
                "Ashley's in last. The cat on her head can't see either.",
            ],
            .surging: [
                "Ashley's flying. It's somebody's pill time.",
                "Ashley's moving up. The cats smell tuna.",
                "Ashley's gaining. She's got a 4:30 neuter.",
            ],
            .fading: [
                "Ashley pulled over to neuter something.",
                "Ashley's fading. A cat fell off. It's fine. It's used to it.",
                "Ashley slowed down. One cat's walking in circles again.",
            ],
            .idle: [
                "Ashley married Jake. On purpose. She's a doctor.",
                "Ashley's cats have more issues than the bar tab.",
                "Ashley treats dumb animals all day, then goes home to Jake.",
                "One of Ashley's cats only walks in circles. It's still beating Jake.",
                "Ashley has cats. Plural. So very plural.",
                "Ashley can put a goat down. Remember that, Jake.",
            ],
            .won: [
                "Ashley won. The cats peed on the trophy.",
                "Ashley won. Jake gets to hear about it forever.",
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
                // Some get picked on more than others (Jake: three times as often). Them's the rules.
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
