import SwiftUI

struct WinnerView: View {
    let result: RaceResult
    /// The goat that ran as the winning number in this race.
    let goat: Goat
    /// How many phones won a coupon; nil when phones can't pick (paper tickets).
    var phoneWinners: Int? = nil
    /// How many phones had picked the winner (more than `phoneWinners` when the prize is drawn).
    var phoneBackers: Int = 0
    let onDismiss: () -> Void

    private let dwellSeconds: Double = 30

    var body: some View {
        ZStack {
            BrandBackdrop()

            VStack(spacing: 24) {
                HStack(spacing: 40) {
                    BrandLogo(size: 170)
                    Text("WINNER")
                        .font(Theme.brand(176))
                        .tracking(12)
                        .foregroundStyle(Theme.accent)
                        .shadow(color: .black.opacity(0.45), radius: 10, y: 6)
                }

                winnerCard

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
                    .font(Theme.brand(66))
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
            .padding(.top, 92)
            .padding(.bottom, 50)
        }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(dwellSeconds * 1_000_000_000))
            onDismiss()
        }
    }

    private var claimText: String {
        guard let phoneWinners else {
            return "If your ticket shows #\(result.winnerNumber), bring it to the bar to claim your \(Theme.prizeHeadline)."
        }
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
        HStack(spacing: 44) {
            ZStack {
                Circle()
                    .fill(goat.color)
                    .frame(width: 250, height: 250)
                Circle()
                    .stroke(.black, lineWidth: 8)
                    .frame(width: 250, height: 250)
                Text("\(result.winnerNumber)")
                    .font(Theme.brand(180))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("GOAT #\(result.winnerNumber)")
                    .font(Theme.brand(54))
                    .tracking(4)
                    .foregroundStyle(.black.opacity(0.6))
                Text(goat.name.uppercased())
                    .font(Theme.brand(128))
                    .tracking(2)
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(.horizontal, 56)
        .padding(.vertical, 34)
        .background(.white)
        .overlay(Rectangle().strokeBorder(.black, lineWidth: 8).padding(10))
        .compositingGroup()
        .shadow(color: .black.opacity(0.6), radius: 24, y: 12)
    }
}
