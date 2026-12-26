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
/// The names are racehorse names: the kind a caller can shout down the stretch. Each character's
/// pool leans its way (the one in pearls runs as "Grand Dame"), but none of them is a joke that
/// has to land. Keep names to about 20 characters so they fit the standings strip.
enum GoatNames {
    /// One pool per member of the seed cast, in the order of `GoatCharacter.seedCast`.
    static let team: [[String]] = [
        // Rookie: first time out
        ["Maiden Voyage", "First Time Out", "Beginner's Luck", "Green As Grass", "Fresh Legs", "Learning Curve",
         "New Kid In Town", "Rookie Of The Year", "Training Wheels", "Day One", "Baby Steps", "Early Days"],
        // Big Boss: runs the place
        ["Corner Office", "Executive Decision", "Top Brass", "Head Honcho", "King Of The Hill", "Boss Level",
         "The Final Say", "Chairman's Choice", "Heavy Is The Crown", "Royal Flush", "Big Kahuna", "Command Decision"],
        // Surfer Dude: in no hurry at all
        ["Dawn Patrol", "High Tide", "Offshore Breeze", "Hang Ten", "Swell Rider", "Summer Swell",
         "Salt Water Cowboy", "Low Tide Glide", "Catch A Wave", "Board Meeting", "Shore Break", "Easy Rider"],
        // Her Ladyship: the regular with notes
        ["Grand Dame", "String Of Pearls", "Royal Decree", "High Society", "Silver Spoon", "Lady Luck",
         "Her Grace", "Duchess Of Dunes", "First Class", "Champagne Taste", "Fine China", "Proper Lady"],
        // Brainiac: the brains, and she knows it
        ["Smart Money", "Quick Study", "Calculated Risk", "Bright Idea", "Sharp Pencil", "Checkmate",
         "Second Opinion", "Fine Print", "Game Theory", "Right Answer", "Class Act", "Honor Roll"],
        // Cat Lady: outnumbered by her cats
        ["Nine Lives", "Cat's Pajamas", "Cat's Meow", "Cool Cat", "Alley Cat", "Catnap",
         "Curiosity", "Whisker Away", "Top Cat", "Feline Fine", "Purr Factor", "Cat Burglar"],
    ]

    /// Shown under the name on the Ready screen: a line from the form guide. One is drawn per race.
    /// Keyed by seed character id.
    static let taglines: [String: [String]] = [
        "rookie": ["First time out", "Green but game", "Maiden. Eager.", "Still learning the track", "Fresh off the farm"],
        "boss": ["Morning-line favorite", "Runs the barn", "Expects to win", "Likes the lead"],
        "surfer": ["Loves a wet track", "Relaxed early", "Never in a hurry", "Rides the rail"],
        "ladyship": ["Blue-blood breeding", "Stakes class", "Fussy about the footing", "Prefers the outside"],
        "brainiac": ["The smart money", "Knows where the wire is", "Picks her spots", "Sharp in the mornings"],
        "catlady": ["Light on her feet", "Stalks the pace", "Pounces late", "Lands on her feet"],
        "randoms": ["Longshot", "Closer. Loves the stretch.", "Won last time out", "Second off the layoff",
                    "Likes the distance", "Speed to burn", "Late bloomer", "Dangerous on the lead",
                    "Barn favorite", "Overdue for a win"],
    ]

    /// The randoms: they fill the lanes the cast leaves empty.
    static let wildcards: [String] = [
        "Point Judith Light", "Scarborough Tide", "Galilee Breeze", "Ocean Road Express", "Towers Tempest",
        "Boon Street Bolt", "Narrow River", "Seawall Sprinter", "Coffee Milk Kid", "Stuffie Stampede",
        "Rhody Runner", "Block Island Bound", "Quahog Thunder",
        "Midnight Thunder", "Harbor Lights", "Lucky Seven", "Photo Finish", "Long Shot", "Storm Warning",
        "Northern Lights", "Thunder Road", "Morning Glory", "Wild Card", "Even Money", "Daily Double",
        "Wire To Wire", "Down The Stretch", "Fog Horn", "Sea Legs", "Salt Air", "Gale Force", "Rip Tide",
        "Ace In The Hole", "Easy Money", "Double Or Nothing", "Pier Pressure",
        "Last Call", "Whiskey Business", "Top Shelf", "On The House", "Closing Time", "House Special",
        "Happy Hour Hero", "Night Cap", "One For The Road", "Tip Jar",
    ]

    /// Wildcards only locals get. A new venue's randoms leave these out.
    static let localOnly: Set<String> = [
        "Point Judith Light", "Scarborough Tide", "Galilee Breeze", "Ocean Road Express", "Towers Tempest",
        "Boon Street Bolt", "Narrow River", "Seawall Sprinter", "Coffee Milk Kid", "Stuffie Stampede",
        "Rhody Runner", "Block Island Bound", "Quahog Thunder",
    ]

    /// More randoms that work in any town (and in a room with children in it).
    static let anywhere: [String] = [
        "Lucky Penny", "Blue Ribbon", "Front Runner", "Home Stretch", "Winner's Circle", "Gold Rush",
        "Silver Lining", "Full Gallop", "Fast Company", "Second Wind", "Go Time", "Crown Jewel",
        "Rocket Fuel", "Shooting Star", "Big Sky", "True Grit", "Good Karma", "High Hopes",
    ]

    /// Taglines for randoms that work anywhere.
    static let anywhereTaglines: [String] = [
        "Crowd favorite", "Quick out of the gate", "Finishes strong", "Loves a crowd", "Fresh and ready",
        "Steady as they come", "Never out of it", "Big heart", "Always tries", "Trains at dawn",
        "Hard to pass", "Picked by the kitchen",
    ]

    static let classics = ["Midnight Thunder", "Harbor Lights", "Lucky Seven", "Photo Finish",
                           "Storm Warning", "Northern Lights", "Thunder Road", "Morning Glory"]

    /// The joke names and taglines the app used to seed. A TV that still has them is given the
    /// racehorse ones in their place, once (see `SettingsStore`); anything staff typed is kept.
    static let retiredNames: Set<String> = [
        "Blame The Rookie", "Rookie Lost The Keys", "Rookie Mis-Steak", "Rookie Forgot Again", "Where's The Rookie?",
        "Rookie Tried", "Don't Ask Rookie", "Rookie's Wrong Order", "Rookie Meant Well", "Dammit Rookie",
        "Rookie Mistake", "Rookie's Dumb Luck", "Rookie Did What Now?", "Boss Man", "Big Boss Said So",
        "Boss's Big Idea", "The Bossfather", "Boss Has A Plan", "Ask The Boss", "Boss's Meeting", "Boss Approved It",
        "Boss's Hot Air", "Big Shot Boss", "Surf's Up Dude", "Hang Ten Dude", "Dawn Patrol Dude", "Wipeout Dude",
        "Gnarly Dude", "Where's My Board?", "Shaka Brah", "Beach Bum Dude", "Totally Tubular", "Sent It Back",
        "Ladyship Has Notes", "Wants A Manager", "Picky Ladyship", "Not Mad, Just Tired", "Her Ladyship Knows",
        "Try Again, Chef", "Her Ladyship Waits", "Royal Pain", "One Star Ladyship", "Told You So",
        "Sarcastic Brainiac", "Well, Actually", "Brainiac Fixed It", "The Spreadsheet", "Brainiac's Comeback",
        "Built An App", "Brainiac Was Right", "Smartass Brainiac", "Fixed Your Crap", "Cat Lady's Orders",
        "Cat Lady's Army", "One More Cat", "Adopted Another", "Cat Lady's Best Cat", "Crazy Cat Lady",
        "Cat Hair Everywhere", "Herding Cats", "Fur Real", "86 The Calamari", "Table 12's Ketchup",
        "Last Call Larry", "Side Of Ranch", "Clam Cake Carl", "Chowda Head", "Low Tide Clyde", "Hold The Onions",
        "Walk-In Wanda", "Double Shift Dave", "Point Judith Pete", "Seawall Sally", "Towers Trotter",
        "Is The Fryer On?", "Comped Appetizer", "Corner Booth Bob", "Split The Check", "Hoof Hearted",
        "Billy The Kid", "Kidd Rock", "Gruff Daddy", "Sir Baa-rington", "Bleaty McBleatface", "Beer Goggles",
        "Last Call Regret", "Walk Of Shame", "Piss Break", "Blackout Betty", "Hair Of The Goat", "Drunk Uncle",
        "Passed Out Pete", "Puke And Rally", "Bar Tab Bandit", "Extra Napkins", "Kids Eat Free", "Party Of Eight",
        "Gluten Free Gary", "Well Done Wendy", "The Specials Board", "Refill Randy", "To-Go Box", "Happy Hour Hank",
        "Bottomless Fries", "Dessert First", "Table For One", "Nanny McPhee", "Capra Maestro", "Vincent Van Goat",
        "Goatzilla", "Hoof It", "The Kid Stays", "Billy the Kid",
    ]

    static let retiredTaglines: Set<String> = [
        "Lovable dumbass", "New here. Obviously.", "Tried his best. Sadly.", "Not the sharpest hoof",
        "Bless his heart", "The boss. Just ask him.", "Loves a damn meeting", "In charge, unfortunately",
        "Full of big ideas. Full of it.", "Here for the waves", "No shoes since June", "Chill to a fault",
        "Calls everyone dude", "Will send it back", "Has notes. So many notes.", "Asked for the manager",
        "Impossible to please", "Smartest ass in the room", "Told you so", "Fixes everyone's crap",
        "The brains. Knows it.", "More cats than sense", "Cat hair on everything", "Will show you photos",
        "Smells faintly of tuna", "Here for the free drinks", "No relation", "Total ringer", "Day drinker",
        "Tips like crap", "Runs on fryer oil", "Still hungover", "Owes the bar money", "Here for the snacks",
        "Eats the menu. Literally.", "Never read the rules", "Faster than the kitchen", "A regular. Very regular.",
        "Asked for the kids' menu", "Stubborn as advertised", "Certified good kid", "Peaked in the paddock",
        "Knows a guy",
    ]

    /// Swaps the retired seed names and taglines in `settings` for the current ones. Characters
    /// staff made, and names they typed, are left alone. Returns whether anything changed.
    static func refresh(_ settings: inout RaceSettings) -> Bool {
        var changed = false
        func renew(_ character: inout GoatCharacter, names fresh: [String], taglines freshTaglines: [String]) {
            let ownNames = character.names.filter { !retiredNames.contains($0) }
            if ownNames.count < character.names.count {
                character.names = Array((fresh + ownNames.filter { !fresh.contains($0) }).prefix(RaceSettings.maxNames))
                changed = true
            }
            let ownTaglines = character.taglines.filter { !retiredTaglines.contains($0) }
            if ownTaglines.count < character.taglines.count {
                character.taglines = Array((freshTaglines + ownTaglines.filter { !freshTaglines.contains($0) }).prefix(RaceSettings.maxTaglines))
                changed = true
            }
        }
        for index in settings.cast.indices {
            let seed = GoatCharacter.seedCast.first { $0.id == settings.cast[index].id }
            renew(&settings.cast[index], names: seed?.names ?? [], taglines: seed?.taglines ?? [])
        }
        // A venue that had the Narragansett randoms keeps the local ones; any other gets the ones for anywhere.
        let local = settings.randoms.names.contains { ["Clam Cake Carl", "Point Judith Pete", "Chowda Head"].contains($0) }
        let randoms = local ? GoatCharacter.seedRandoms : GoatCharacter.genericRandoms
        renew(&settings.randoms, names: randoms.names, taglines: randoms.taglines)
        return changed
    }
}
