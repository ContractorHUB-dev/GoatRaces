import SwiftUI

/// Between races, when the house calls each one by hand: the venue's logo and the name of the
/// night, and nothing to pick yet. A click on the remote (or Start on the staff page) calls the
/// next race to the post.
struct IdleView: View {
    let onStart: () -> Void
    /// Play/Pause on the remote opens the Back Office.
    var onSettings: () -> Void = {}

    var body: some View {
        ZStack {
            BrandBackdrop()

            VStack(spacing: 36) {
                BrandLogo(size: 400)
                Text(Theme.eventName.uppercased())
                    .font(Theme.brand(250))
                    .tracking(6)
                    .foregroundStyle(Theme.textPrimary)
                    .shadow(color: .black.opacity(0.5), radius: 14, y: 10)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(Theme.venueTagline)
                    .font(.system(size: 34, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textMuted)
            }
            .padding(.horizontal, 100)
            .padding(.bottom, 60)

            VStack {
                Spacer()
                // The only thing on the screen that takes the remote's click.
                Button(action: onStart) {
                    Text("Click to call the next race  ·  Play/Pause for the Back Office")
                }
                .buttonStyle(HintButtonStyle())
                .padding(.bottom, 44)
            }
        }
        .onPlayPauseCommand(perform: onSettings)
    }
}

/// A button that looks like a line of small print, so the screen stays a logo.
private struct HintButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 24, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.textMuted.opacity(configuration.isPressed ? 1 : 0.7))
            .padding(.horizontal, 30)
            .padding(.vertical, 12)
    }
}

#Preview {
    IdleView(onStart: {})
}
