import SwiftUI

struct Goat: Identifiable, Equatable {
    let number: Int
    let name: String
    let color: Color
    /// Who the goat is a send-up of: its lines, running style and costume. A copy taken when the
    /// lineup was drawn, so a race in progress is not changed by someone editing the cast.
    var character: GoatCharacter = .seedRandoms
    /// One line under the name on the Ready screen.
    var tagline: String = ""
    var id: Int { number }
}

extension Goat {
    /// A fixed lineup with the original names. Used by previews and as a fallback.
    static let roster: [Goat] = zip(GoatNames.classics, Theme.goatColors).enumerated().map { index, pair in
        Goat(number: index + 1, name: pair.0, color: pair.1)
    }

    /// A fresh lineup for one race, as many goats as the house runs: a goat for every member of the
    /// cast (drawn at random if there are more of them than lanes), the remaining lanes filled with
    /// randoms, dealt onto the numbers
    /// at random. Names in `previous` are skipped where there are alternatives, so back-to-back
    /// races do not repeat themselves.
    static func lineup<R: RandomNumberGenerator>(avoiding previous: [Goat] = [], settings: RaceSettings = RaceSettings(),
                                                 using rng: inout R) -> [Goat] {
        let used = Set(previous.map(\.name))
        var taken: Set<String> = []
        func pick(from pool: [String], orElse fallback: String) -> String {
            let free = pool.filter { !taken.contains($0) }
            let fresh = free.filter { !used.contains($0) }
            var name = (fresh.isEmpty ? free : fresh).randomElement(using: &rng) ?? fallback
            var copy = 2
            while taken.contains(name) {
                name = "\(fallback) \(copy)"
                copy += 1
            }
            taken.insert(name)
            return name
        }

        let lanes = min(max(settings.rules.goats, HouseRules.goatChoices[0]), Theme.goatColors.count)
        // Only what the venue's tone allows is drawn from; nothing staff typed is thrown away.
        let tone = settings.venue.tone
        var randoms = settings.randoms.toned(tone).filled(from: GoatCharacter.seedRandoms.toned(tone)).filled(from: .plainSpoken)
        // The randoms can fill every lane, so they need a tagline apiece.
        if randoms.taglines.count < lanes {
            randoms.taglines += GoatNames.anywhereTaglines.filter { tone.allows($0) && !randoms.taglines.contains($0) }
        }
        var entries = settings.cast.shuffled(using: &rng).prefix(lanes).map { cast in
            let character = cast.toned(tone)
            // A character nobody has named a goat for runs under their own name.
            return (name: pick(from: character.names, orElse: character.name), character: character.filled(from: randoms))
        }
        let needed = lanes - entries.count
        let spare = randoms.names.count >= needed ? randoms.names : randoms.names + (GoatNames.wildcards + GoatNames.anywhere).filter(tone.allows)
        while entries.count < lanes {
            entries.append((pick(from: spare, orElse: "Goat"), randoms))
        }
        entries.shuffle(using: &rng)
        var usedTaglines: Set<String> = []
        return entries.enumerated().map { index, entry in
            let options = entry.character.taglines
            let tagline = options.filter { !usedTaglines.contains($0) }.randomElement(using: &rng) ?? options.first ?? ""
            usedTaglines.insert(tagline)
            return Goat(number: index + 1, name: entry.name, color: Theme.goatColors[index],
                        character: entry.character, tagline: tagline)
        }
    }

    /// A lineup from the cast as staff have it set up in the Back Office.
    static func lineup(avoiding previous: [Goat] = [], settings: RaceSettings? = nil) -> [Goat] {
        var rng = SystemRandomNumberGenerator()
        return lineup(avoiding: previous, settings: settings ?? SettingsStore.shared.settings, using: &rng)
    }
}

/// Seed data: the names and taglines a fresh install starts with (see `GoatCharacter.seedCast`).
/// Once staff change anything in the Back Office, their version is what the app uses.
/// Keep names to about 20 characters so they fit the standings strip.
enum GoatNames {
    /// One pool per member of the seed cast, in the order of `GoatCharacter.seedCast`.
    static let team: [[String]] = [
        // Rookie: new here; it is always, somehow, his fault
        ["Blame The Rookie", "Rookie Lost The Keys", "Rookie Mis-Steak", "Rookie Forgot Again", "Where's The Rookie?",
         "Rookie Tried", "Don't Ask Rookie", "Rookie's Wrong Order", "Rookie Meant Well",
         "Dammit Rookie", "Rookie Mistake", "Rookie's Dumb Luck", "Rookie Did What Now?"],
        // Big Boss: runs the place
        ["Boss Man", "Big Boss Said So", "Boss's Big Idea", "The Bossfather", "Boss Has A Plan",
         "Ask The Boss", "Boss's Meeting", "Boss Approved It", "Boss's Hot Air", "Big Shot Boss"],
        // Surfer Dude: in no hurry at all
        ["Surf's Up Dude", "Hang Ten Dude", "Dawn Patrol Dude", "Wipeout Dude", "Gnarly Dude",
         "Where's My Board?", "Shaka Brah", "Beach Bum Dude", "Totally Tubular"],
        // Her Ladyship: the regular with notes
        ["Sent It Back", "Ladyship Has Notes", "Wants A Manager", "Picky Ladyship", "Not Mad, Just Tired",
         "Her Ladyship Knows", "Try Again, Chef", "Her Ladyship Waits", "Royal Pain", "One Star Ladyship"],
        // Brainiac: the brains, and she knows it
        ["Told You So", "Sarcastic Brainiac", "Well, Actually", "Brainiac Fixed It", "The Spreadsheet",
         "Brainiac's Comeback", "Built An App", "Brainiac Was Right", "Smartass Brainiac", "Fixed Your Crap"],
        // Cat Lady: outnumbered by her cats
        ["Cat Lady's Orders", "Cat Lady's Army", "One More Cat", "Adopted Another", "Cat Lady's Best Cat",
         "Crazy Cat Lady", "Cat Hair Everywhere", "Herding Cats", "Nine Lives", "Fur Real"],
    ]

    /// Shown under the name on the Ready screen. One is drawn per race.
    /// Keyed by seed character id.
    static let taglines: [String: [String]] = [
        "rookie": ["Lovable dumbass", "New here. Obviously.", "Tried his best. Sadly.", "Not the sharpest hoof", "Bless his heart"],
        "boss": ["The boss. Just ask him.", "Loves a damn meeting", "In charge, unfortunately", "Full of big ideas. Full of it."],
        "surfer": ["Here for the waves", "No shoes since June", "Chill to a fault", "Calls everyone dude"],
        "ladyship": ["Will send it back", "Has notes. So many notes.", "Asked for the manager", "Impossible to please"],
        "brainiac": ["Smartest ass in the room", "Told you so", "Fixes everyone's crap", "The brains. Knows it."],
        "catlady": ["More cats than sense", "Cat hair on everything", "Will show you photos", "Smells faintly of tuna"],
        "randoms": ["Here for the free drinks", "No relation", "Total ringer", "Day drinker", "Tips like crap",
                    "Runs on fryer oil", "Still hungover", "Owes the bar money"],
    ]

    /// The randoms: they fill the lanes the cast leaves empty.
    static let wildcards: [String] = [
        "86 The Calamari", "Table 12's Ketchup", "Last Call Larry", "Side Of Ranch", "Clam Cake Carl",
        "Stuffie Stampede", "Chowda Head", "Low Tide Clyde", "Hold The Onions", "Walk-In Wanda",
        "Double Shift Dave", "Coffee Milk Kid", "Point Judith Pete", "Seawall Sally", "Boon Street Bolt",
        "Towers Trotter", "Is The Fryer On?", "Comped Appetizer", "Corner Booth Bob", "Split The Check",
        "Hoof Hearted", "Billy The Kid", "Kidd Rock", "Gruff Daddy", "Sir Baa-rington", "Bleaty McBleatface",
        "Beer Goggles", "Whiskey Business", "Last Call Regret", "Walk Of Shame", "Piss Break", "Blackout Betty",
        "Hair Of The Goat", "Drunk Uncle", "Passed Out Pete", "Puke And Rally", "Bar Tab Bandit",
    ]

    /// Wildcards only locals get. A new venue's randoms leave these out.
    static let localOnly: Set<String> = [
        "Clam Cake Carl", "Stuffie Stampede", "Chowda Head", "Coffee Milk Kid", "Point Judith Pete", "Seawall Sally",
        "Boon Street Bolt", "Towers Trotter",
    ]

    /// More randoms that work in any town (and in a room with children in it).
    static let anywhere: [String] = [
        "Extra Napkins", "Kids Eat Free", "Party Of Eight", "Gluten Free Gary", "Well Done Wendy", "The Specials Board",
        "Refill Randy", "To-Go Box", "Happy Hour Hank", "Bottomless Fries", "Dessert First", "Table For One",
        "Nanny McPhee", "Capra Maestro", "Vincent Van Goat", "Goatzilla", "Hoof It", "The Kid Stays",
    ]

    /// Taglines for randoms that work anywhere.
    static let anywhereTaglines: [String] = [
        "Total ringer", "No relation", "Here for the snacks", "Eats the menu. Literally.", "Never read the rules",
        "Faster than the kitchen", "A regular. Very regular.", "Asked for the kids' menu", "Stubborn as advertised",
        "Certified good kid", "Peaked in the paddock", "Knows a guy",
    ]

    static let classics = ["Billy the Kid", "Nanny McPhee", "Hoof Hearted", "Capra Maestro",
                           "Gruff Daddy", "Bleaty McBleatface", "Kidd Rock", "Sir Baa-rington"]
}
