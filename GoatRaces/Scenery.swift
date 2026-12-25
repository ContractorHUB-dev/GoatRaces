import Foundation

/// What stands along the course.
///
/// The course has eight spots, from the point by the start to the square at the finish. Each holds
/// one building, chosen from the kinds below, or nothing; a building with a sign carries whatever
/// lettering the venue gives it. Narragansett is only how the spots are filled to begin with.
///
/// The models are in Narragansett.usdz, one object per kind ("Kind" + id), built by
/// Tools/blender/build_race_assets.py with its origin in the middle of its front at ground level.
/// `RaceSceneController` stands a copy on each spot. What is where is kept in `RaceSettings`:
/// `venue.buildings` (spot → kind, when it is not the spot's own), `hiddenPlaces` (spots left
/// empty) and `venue.signs` (lettering, by spot).
enum Scenery {
    struct Kind: Equatable, Identifiable {
        /// Also the model's name after "Kind", and its sign anchor's name before "Sign".
        let id: String
        let label: String
        /// What its sign says when nobody has typed anything.
        var title = ""
        var subtitle = ""
        /// Width of its sign board in scene units (SIGN_W in the Blender script). 0: it has no sign.
        var signWidth = 0.0

        var hasSign: Bool { signWidth > 0 }
    }

    enum Ground {
        case point    // the rocky point out in the water by the start
        case water    // out over the surf: anything but the beach bar gets a deck to stand on
        case street   // a lot on the road behind the seawall
        case finish   // the square at the finish line
    }

    struct Spot: Equatable, Identifiable {
        let id: String
        let label: String
        /// The kind that stands here to begin with.
        let home: String
        let ground: Ground
        /// Where a building's origin goes, in the model's own space: x down the course, y away
        /// from the beach, z up. Must match SLOTS in the Blender script.
        let x: Double
        let y: Double
        let z: Double
        /// What the sign says here to begin with, while the spot's own kind stands on it.
        var seed: Venue.Sign? = nil
    }

    /// The venue's own building at the finish: it carries the logo and the name, not a lettered sign.
    static let market = "Market"
    /// Not a building: the platform put under anything (but the beach bar) that stands over the water.
    static let deck = "Deck"

    static let kinds: [Kind] = [
        Kind(id: market, label: "Market hall"),
        Kind(id: "Tavern", label: "Tavern", title: "THE TAVERN", subtitle: "COLD BEER  •  HOT WINGS", signWidth: 7.4),
        Kind(id: "Dive", label: "Dive bar", title: "Karaoke Bar", subtitle: "KARAOKE TONITE", signWidth: 6.6),
        Kind(id: "BeachBar", label: "Beach bar on stilts", title: "THE BEACH BAR", subtitle: "LIVE MUSIC", signWidth: 8.2),
        Kind(id: "Brewery", label: "Brewery", title: "THE BREWERY", subtitle: "TAPROOM  •  TOURS", signWidth: 7.4),
        Kind(id: "ClamShack", label: "Clam shack", title: "THE CLAM SHACK", subtitle: "CHOWDER & DOUGHBOYS", signWidth: 7.4),
        Kind(id: "Pizzeria", label: "Pizza parlour", title: "PIZZA", subtitle: "BY THE SLICE", signWidth: 7.0),
        Kind(id: "IceCream", label: "Ice cream stand", title: "ICE CREAM", subtitle: "CONES  •  SUNDAES", signWidth: 5.6),
        Kind(id: "Bowling", label: "Bowling alley", title: "BOWLING LANES", subtitle: "BOWLING  •  ARCADE", signWidth: 8.6),
        Kind(id: "Towers", label: "Stone towers and arch"),
        Kind(id: "Lighthouse", label: "Lighthouse"),
        Kind(id: "Cottage", label: "Cottage"),
    ]

    /// In the order the goats pass them.
    static let spots: [Spot] = [
        Spot(id: "Lighthouse", label: "The point by the start", home: "Lighthouse", ground: .point, x: -40, y: 47.25, z: 2.2),
        Spot(id: "OceanMist", label: "Over the water", home: "BeachBar", ground: .water, x: 68, y: 15.8, z: 1.8,
             seed: Venue.Sign(title: "OCEAN MIST", subtitle: "BEACH BAR  •  LIVE MUSIC")),
        Spot(id: "Iggys", label: "Street, first lot", home: "ClamShack", ground: .street, x: 103, y: 23.4, z: 1.8,
             seed: Venue.Sign(title: "IGGY'S", subtitle: "DOUGHBOYS & CHOWDER HOUSE")),
        Spot(id: "CharlieOs", label: "Street, second lot", home: "Tavern", ground: .street, x: 129, y: 23.4, z: 1.8,
             seed: Venue.Sign(title: "CHARLIE O'S", subtitle: "TAVERN ON THE POINT")),
        Spot(id: "Towers", label: "Street, middle lot", home: "Towers", ground: .street, x: 158, y: 23.4, z: 1.8),
        Spot(id: "OldMountainLanes", label: "Street, fourth lot", home: "Bowling", ground: .street, x: 187, y: 23.4, z: 1.8,
             seed: Venue.Sign(title: "OLD MOUNTAIN LANES", subtitle: "BOWLING  •  ARCADE  •  COLD BEER")),
        Spot(id: "BobbyGs", label: "Street, last lot", home: "Dive", ground: .street, x: 215, y: 23.4, z: 1.8,
             seed: Venue.Sign(title: "Bobby G's", subtitle: "KARAOKE TONITE")),
        Spot(id: "Market", label: "At the finish line", home: market, ground: .finish, x: 247.8, y: 11.6, z: 0),
    ]

    static func kind(_ id: String) -> Kind? { kinds.first { $0.id == id } }
    static func spot(_ id: String) -> Spot? { spots.first { $0.id == id } }

    /// Whether a kind fits a spot. The market hall is built for the square at the finish, and the
    /// towers are too wide for anywhere but the street; everything else can stand anywhere.
    static func allowed(_ kind: Kind, at spot: Spot) -> Bool {
        switch kind.id {
        case market: return spot.ground == .finish
        case "Towers": return spot.ground == .street
        default: return true
        }
    }

    /// What can stand on a spot, its own kind first.
    static func choices(for spot: Spot) -> [Kind] {
        let fits = kinds.filter { allowed($0, at: spot) }
        return fits.filter { $0.id == spot.home } + fits.filter { $0.id != spot.home }
    }

    /// The kind standing on a spot, or nil when the spot has been left empty.
    static func kind(at spot: Spot, in settings: RaceSettings) -> Kind? {
        guard !settings.hiddenPlaces.contains(spot.id) else { return nil }
        if let chosen = settings.venue.buildings[spot.id].flatMap(kind), allowed(chosen, at: spot) { return chosen }
        return kind(spot.home)
    }

    /// What the sign on a spot says before the venue's own lettering goes over it: the spot's
    /// original sign while its own kind stands there, the venue's name at the finish, otherwise
    /// what that kind of place is.
    static func standingLettering(for kind: Kind, at spot: Spot, in settings: RaceSettings) -> Venue.Sign {
        if kind.id == spot.home, let seed = spot.seed { return seed }
        if spot.ground == .finish { return Venue.Sign(title: settings.venue.name.uppercased(), subtitle: kind.subtitle) }
        return Venue.Sign(title: kind.title, subtitle: kind.subtitle)
    }

    /// What the sign on a spot says, or nil when what stands there has no sign (or nothing does).
    static func lettering(at spot: Spot, in settings: RaceSettings) -> Venue.Sign? {
        guard let kind = kind(at: spot, in: settings), kind.hasSign else { return nil }
        var sign = standingLettering(for: kind, at: spot, in: settings)
        if let mine = settings.venue.signs[spot.id] {
            if !mine.title.isEmpty {
                sign = Venue.Sign(title: mine.title, subtitle: mine.subtitle.uppercased())
            } else if !mine.subtitle.isEmpty {
                sign.subtitle = mine.subtitle.uppercased()
            }
        }
        return sign
    }

    /// One line for the Back Office: what is on a spot now.
    static func summary(of spot: Spot, in settings: RaceSettings) -> String {
        guard let kind = kind(at: spot, in: settings) else { return "Nothing" }
        guard let sign = lettering(at: spot, in: settings) else { return kind.label }
        return "\(kind.label) · \(sign.title)"
    }

    /// Puts a kind on a spot; nil leaves the spot empty. A kind that does not fit there changes nothing.
    static func stand(_ kindID: String?, on spot: Spot, in settings: inout RaceSettings) {
        guard let kindID else {
            settings.hiddenPlaces.insert(spot.id)
            return
        }
        guard let kind = kind(kindID), allowed(kind, at: spot) else { return }
        settings.hiddenPlaces.remove(spot.id)
        settings.venue.buildings[spot.id] = kind.id == spot.home ? nil : kind.id
    }
}
