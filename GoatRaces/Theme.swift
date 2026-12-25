import SwiftUI
import UIKit

enum Theme {
    // MARK: Branding copy
    // The venue's own name and look come from its profile (Back Office → Venue).
    private static var venue: Venue { SettingsStore.shared.settings.venue }
    static var venueName: String    { venue.name }
    static var venueTagline: String { venue.tagline }
    static var eventName: String    { venue.event }
    static let subtitle         = "Ask your server for a goat ticket with any purchase"   // shown when phones can't join
    /// Editable in the Back Office. During a race it is what that race started with.
    static var prizeHeadline: String { PickRoom.shared.prize ?? SettingsStore.shared.settings.prizeHeadline }
    static let claimInstruction = "Claim your ticket at the bar"

    // MARK: Canvas (Ready / Winner screens — food-hall palette)
    static let canvasTop    = Color(red: 0.12, green: 0.11, blue: 0.13)
    static let canvasBottom = Color(red: 0.05, green: 0.05, blue: 0.06)
    static let textPrimary  = Color(red: 0.96, green: 0.93, blue: 0.86) // cream
    static let textMuted    = Color(red: 0.96, green: 0.93, blue: 0.86).opacity(0.72)
    static var accent: Color     { Color(uiColor: UIColor(hex: venue.accent) ?? UIColor(red: 0.91, green: 0.38, blue: 0.14, alpha: 1)) }
    static var accentSoft: Color { Color(uiColor: UIColor(hex: venue.accentSoft) ?? UIColor(red: 1.00, green: 0.72, blue: 0.28, alpha: 1)) }

    static let bulb         = Color(red: 1.00, green: 0.90, blue: 0.66) // string-light glow

    // MARK: Brand type — heavy condensed face in the spirit of the logo lettering

    private static let brandFontName: String? =
        ["Impact", "HelveticaNeue-CondensedBlack", "AvenirNextCondensed-Heavy", "DINCondensed-Bold"]
            .first { UIFont(name: $0, size: 12) != nil }

    static func brandUIFont(_ size: CGFloat) -> UIFont {
        brandFontName.flatMap { UIFont(name: $0, size: size) } ?? .systemFont(ofSize: size, weight: .black)
    }

    /// Display type for headlines. Body copy stays in the rounded system face.
    static func brand(_ size: CGFloat) -> Font {
        brandFontName.map { Font.custom($0, fixedSize: size) } ?? .system(size: size, weight: .black)
    }

    /// `goatColors` for the phone page, in the same order.
    static let goatHex = ["#E03838", "#ED8F2E", "#F2CC47", "#61B857", "#3885E0", "#9457D1", "#EB6BA8", "#94613D",
                          "#21A6A1", "#243885", "#8F1F42", "#5C6978"]

    // MARK: Track (FlatRaceView)
    static let turf       = Color(red: 0.10, green: 0.26, blue: 0.18)
    static let turfDeep   = Color(red: 0.05, green: 0.14, blue: 0.10)
    static let rail       = Color.white.opacity(0.32)
    static let laneStripe = Color.white.opacity(0.12)
    static let finishLine = Color.white
    static let paperPlate = Color(red: 0.12, green: 0.12, blue: 0.14)

    // MARK: Goat colors — tuned to feel like a food-hall/market palette on cream + charcoal
    static let goatColors: [Color] = [
        Color(red: 0.88, green: 0.22, blue: 0.22), // tomato
        Color(red: 0.93, green: 0.56, blue: 0.18), // pepper
        Color(red: 0.95, green: 0.80, blue: 0.28), // mustard
        Color(red: 0.38, green: 0.72, blue: 0.34), // basil
        Color(red: 0.22, green: 0.52, blue: 0.88), // cobalt
        Color(red: 0.58, green: 0.34, blue: 0.82), // plum
        Color(red: 0.92, green: 0.42, blue: 0.66), // rhubarb
        Color(red: 0.58, green: 0.38, blue: 0.24), // walnut
        // Lanes nine to twelve, for houses that run a bigger field.
        Color(red: 0.13, green: 0.65, blue: 0.63), // seaglass
        Color(red: 0.14, green: 0.22, blue: 0.52), // navy
        Color(red: 0.56, green: 0.12, blue: 0.26), // beet
        Color(red: 0.36, green: 0.41, blue: 0.47), // slate
    ]
}
