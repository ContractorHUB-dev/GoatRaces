import SwiftUI

struct Goat: Identifiable, Equatable {
    let number: Int
    let name: String
    let color: Color

    var id: Int { number }
}

extension Goat {
    static let roster: [Goat] = [
        Goat(number: 1, name: "Billy the Kid",      color: Theme.goatColors[0]),
        Goat(number: 2, name: "Nanny McPhee",       color: Theme.goatColors[1]),
        Goat(number: 3, name: "Hoof Hearted",       color: Theme.goatColors[2]),
        Goat(number: 4, name: "Capra Maestro",      color: Theme.goatColors[3]),
        Goat(number: 5, name: "Gruff Daddy",        color: Theme.goatColors[4]),
        Goat(number: 6, name: "Bleaty McBleatface", color: Theme.goatColors[5]),
        Goat(number: 7, name: "Kidd Rock",          color: Theme.goatColors[6]),
        Goat(number: 8, name: "Sir Baa-rington",    color: Theme.goatColors[7]),
    ]
}
