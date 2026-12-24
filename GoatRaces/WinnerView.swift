import SwiftUI

struct WinnerView: View {
    let result: RaceResult
    let onDismiss: () -> Void

    private let dwellSeconds: Double = 30

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.canvasTop, Theme.canvasBottom],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 36) {
                Text(Theme.venueName.uppercased())
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .tracking(8)
                    .foregroundStyle(Theme.accentSoft)

                Text("WINNER")
                    .font(.system(size: 96, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.accent)
                    .tracking(14)
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 6)

                winnerCard

                Text(Theme.claimInstruction)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)

                Text("If your ticket shows #\(result.winnerNumber), bring it to the bar to claim your \(Theme.prizeHeadline).")
                    .font(.system(size: 32, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 1200)

                Button("Back to Ready", action: onDismiss)
                    .buttonStyle(.bordered)
                    .tint(Theme.textPrimary)
                    .padding(.top, 16)
            }
            .padding(80)
        }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(dwellSeconds * 1_000_000_000))
            onDismiss()
        }
    }

    private var winnerCard: some View {
        HStack(spacing: 40) {
            ZStack {
                Circle()
                    .fill(result.winnerGoat.color)
                    .frame(width: 260, height: 260)
                    .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                Text("\(result.winnerNumber)")
                    .font(.system(size: 160, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Goat #\(result.winnerNumber)")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textMuted)
                Text(result.winnerGoat.name)
                    .font(.system(size: 92, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
        }
        .padding(40)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 36))
        .overlay(
            RoundedRectangle(cornerRadius: 36)
                .stroke(Theme.accent.opacity(0.4), lineWidth: 2)
        )
    }
}
