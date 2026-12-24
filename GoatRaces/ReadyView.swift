import SwiftUI

struct ReadyView: View {
    let onStart: () -> Void
    @State private var pulse = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.canvasTop, Theme.canvasBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 50) {
                header
                prizeBanner
                Spacer(minLength: 0)
                startButton
                Spacer(minLength: 0)
                GoatLineup()
            }
            .padding(.horizontal, 80)
            .padding(.vertical, 60)
        }
        .onAppear { pulse = true }
    }

    private var header: some View {
        VStack(spacing: 14) {
            Text(Theme.venueName.uppercased())
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .tracking(8)
                .foregroundStyle(Theme.accentSoft)

            Text(Theme.eventName)
                .font(.system(size: 180, weight: .black, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .shadow(color: .black.opacity(0.5), radius: 12, y: 8)

            Text(Theme.venueTagline)
                .font(.system(size: 30, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textMuted)
        }
    }

    private var prizeBanner: some View {
        VStack(spacing: 8) {
            Text("Tonight's Prize")
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .tracking(4)
                .foregroundStyle(Theme.textMuted)
            Text(Theme.prizeHeadline)
                .font(.system(size: 64, weight: .black, design: .rounded))
                .foregroundStyle(Theme.accent)
            Text(Theme.subtitle)
                .font(.system(size: 28, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textPrimary.opacity(0.9))
                .padding(.top, 4)
        }
    }

    private var startButton: some View {
        Button(action: onStart) {
            HStack(spacing: 20) {
                Image(systemName: "flag.checkered.2.crossed")
                Text("Start the Race")
            }
            .font(.system(size: 52, weight: .bold, design: .rounded))
            .padding(.horizontal, 60)
            .padding(.vertical, 26)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
        .foregroundStyle(Theme.textPrimary)
        .scaleEffect(pulse ? 1.04 : 1.0)
        .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
    }
}

private struct GoatLineup: View {
    var body: some View {
        HStack(spacing: 20) {
            ForEach(Goat.roster) { goat in
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(goat.color)
                            .frame(width: 76, height: 76)
                        Text("\(goat.number)")
                            .font(.system(size: 38, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Text(goat.name)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                        .frame(width: 170)
                }
            }
        }
    }
}

#Preview {
    ReadyView(onStart: {})
}
