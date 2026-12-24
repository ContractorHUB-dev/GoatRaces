import SwiftUI

enum Theme {
    // MARK: Branding copy
    static let venueName        = "Boon Street Market"
    static let venueTagline     = "Food Hall & Bar  ·  Narragansett, RI"
    static let eventName        = "Goat Races"
    static let subtitle         = "Ask your server for a goat ticket with any purchase"
    static let prizeHeadline    = "$25 Boon Street Gift Card"
    static let claimInstruction = "Claim your ticket at the bar"

    // MARK: Canvas (Ready / Winner screens — food-hall palette)
    static let canvasTop    = Color(red: 0.12, green: 0.11, blue: 0.13)
    static let canvasBottom = Color(red: 0.05, green: 0.05, blue: 0.06)
    static let textPrimary  = Color(red: 0.96, green: 0.93, blue: 0.86) // cream
    static let textMuted    = Color(red: 0.96, green: 0.93, blue: 0.86).opacity(0.72)
    static let accent       = Color(red: 0.91, green: 0.38, blue: 0.14) // burnt orange
    static let accentSoft   = Color(red: 1.00, green: 0.72, blue: 0.28) // warm gold

    // MARK: Track (RaceView)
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
    ]
}
