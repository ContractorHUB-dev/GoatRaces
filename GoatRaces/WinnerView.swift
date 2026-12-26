import SwiftUI

struct WinnerView: View {
    let result: RaceResult
    /// The goat that ran as the winning number in this race.
    let goat: Goat
    /// How many phones won a coupon; nil when phones can't pick (paper tickets).
    var phoneWinners: Int? = nil
    /// How many phones had picked the winner (more than `phoneWinners` when the prize is drawn).
    var phoneBackers: Int = 0
    /// What phones picked in this race. Past a single pick, the goats that ran second and on
    /// (as far as was picked) are shown, and `payouts` says what each level paid.
    var kind: RaceSettings.PickKind = .win
    var placed: [Goat] = []
    var payouts: [PickRoom.Payout] = []
    let onDismiss: () -> Void

    private let dwellSeconds: Double = 30
    /// With second, third and fourth to show as well, everything above them is drawn a size down
    /// so the whole screen still fits.
    private var tight: Bool { !placed.isEmpty }

    var body: some View {
        ZStack {
            BrandBackdrop()

            VStack(spacing: tight ? 12 : 24) {
                HStack(spacing: 40) {
                    BrandLogo(size: tight ? 140 : 170)
                    Text("WINNER")
                        .font(Theme.brand(tight ? 140 : 176))
                        .tracking(12)
                        .foregroundStyle(Theme.accent)
                        .shadow(color: .black.opacity(0.45), radius: 10, y: 6)
                }

                winnerCard

                if !placed.isEmpty { placedRow }

                Text(RaceCommentary.winLine(for: goat, seed: result.seed))
                    .task {
                        // The caller reads the winner's line out once the finish call is done.
                        let show = SettingsStore.shared.settings
                        if show.call.hasCaller, show.heckling {
                            RaceAudio.shared.afterwards(RaceCommentary.winLine(for: goat, seed: result.seed))
                        }
                    }
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .italic()
                    .foregroundStyle(Theme.accentSoft)
                    .multilineTextAlignment(.center)
                    .padding(.top, -6)

                Text((phoneWinners == nil ? Theme.claimInstruction : "Check your phone").uppercased())
                    .font(Theme.brand(tight ? 54 : 66))
                    .tracking(3)
                    .foregroundStyle(Theme.textPrimary)

                Text(claimText)
                    .font(.system(size: 32, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 1300)

                Button(action: onDismiss) {
                    Text("Back to Ready".uppercased())
                        .font(Theme.brand(32))
                        .tracking(2)
                }
                .buttonStyle(BrandButtonStyle(compact: true))
                .padding(.top, 8)
            }
            .padding(.horizontal, 80)
            .padding(.top, tight ? 84 : 92)
            .padding(.bottom, tight ? 36 : 50)
        }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(dwellSeconds * 1_000_000_000))
            onDismiss()
        }
    }

    /// Second, third and fourth, for the exacta, trifecta or superfecta.
    private var placedRow: some View {
        HStack(spacing: 44) {
            ForEach(Array(placed.enumerated()), id: \.offset) { place, goat in
                HStack(spacing: 14) {
                    Text(["2ND", "3RD", "4TH"][min(place, 2)])
                        .font(Theme.brand(40))
                        .tracking(2)
                        .foregroundStyle(Theme.accentSoft)
                    Text("\(goat.number)")
                        .font(Theme.brand(40))
                        .foregroundStyle(.white)
                        .frame(width: 62, height: 62)
                        .background(goat.color, in: Circle())
                        .overlay(Circle().stroke(.black, lineWidth: 3))
                    Text(goat.name.uppercased())
                        .font(Theme.brand(40))
                        .tracking(1)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .frame(maxWidth: 1700)
        .padding(.top, -4)
    }

    /// "The trifecta, 3-5-1": what had to be picked, as the numbers that came home.
    private var theCall: String {
        "the \(kind.name.lowercased()), " + ([result.winnerNumber] + placed.map(\.number)).map(String.init).joined(separator: "-")
    }

    /// Who hit what, in an exacta, trifecta or superfecta.
    private var tieredClaim: String {
        let hit = payouts.filter { $0.phones > 0 }
        guard !hit.isEmpty else { return "Nobody hit \(theCall). Scan the code and pick again for the next race." }
        let parts = hit.map { level -> String in
            let who = level.phones == 1 ? "One phone" : "\(level.phones) phones"
            let what = level.right == kind.places ? "hit \(theCall)" : level.right == 1 ? "had the winner" : "had the \(level.name.lowercased())"
            let drawn = level.coupons < level.phones ? (level.coupons == 1 ? " (one drawn)" : " (\(level.coupons) drawn)") : ""
            return "\(who) \(what)\(drawn)."
        }
        return parts.joined(separator: " ") + " Check your phone, then show it at the bar."
    }

    private var claimText: String {
        guard let phoneWinners else {
            return "If your ticket shows #\(result.winnerNumber), bring it to the bar to claim your \(Theme.prizeHeadline)."
        }
        if kind != .win { return tieredClaim }
        if phoneWinners == 0 {
            return "Nobody picked #\(result.winnerNumber) this time. Scan the code and pick a goat for the next race."
        }
        if phoneBackers > phoneWinners {
            let drawn = phoneWinners == 1 ? "One was drawn" : "\(phoneWinners) were drawn"
            return "\(phoneBackers) phones picked #\(result.winnerNumber). \(drawn) for the prize. Check your phone, then show it at the bar."
        }
        let who = phoneWinners == 1 ? "One phone picked #\(result.winnerNumber)." : "\(phoneWinners) phones picked #\(result.winnerNumber)."
        return "\(who) If that's you, the coupon is on your phone. Show it at the bar."
    }

    /// Styled after the market's sign: white board, black border, heavy black lettering.
    private var winnerCard: some View {
        let disc: CGFloat = tight ? 196 : 250
        return HStack(spacing: 44) {
            ZStack {
                Circle()
                    .fill(goat.color)
                    .frame(width: disc, height: disc)
                Circle()
                    .stroke(.black, lineWidth: 8)
                    .frame(width: disc, height: disc)
                Text("\(result.winnerNumber)")
                    .font(Theme.brand(tight ? 140 : 180))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("GOAT #\(result.winnerNumber)")
                    .font(Theme.brand(tight ? 44 : 54))
                    .tracking(4)
                    .foregroundStyle(.black.opacity(0.6))
                Text(goat.name.uppercased())
                    .font(Theme.brand(tight ? 104 : 128))
                    .tracking(2)
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(.horizontal, 56)
        .padding(.vertical, tight ? 24 : 34)
        .background(.white)
        .overlay(Rectangle().strokeBorder(.black, lineWidth: 8).padding(10))
        .compositingGroup()
        .shadow(color: .black.opacity(0.6), radius: 24, y: 12)
    }
}
