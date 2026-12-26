import SwiftUI

/// The venue's logo: the built-in sign, one lettered from the venue's name, or an uploaded image.
struct BrandLogo: View {
    let size: CGFloat

    var body: some View {
        Image(uiImage: VenueLogo.image(for: SettingsStore.shared.settings.venue))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.55), radius: size * 0.08, y: size * 0.04)
            .accessibilityLabel(Theme.venueName)
    }
}

/// Shared backdrop for the Ready and Winner screens: the dark canvas with the market's
/// roofline string lights across the top.
struct BrandBackdrop: View {
    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Theme.canvasTop, Theme.canvasBottom], startPoint: .top, endPoint: .bottom)
            StringLights()
                .frame(height: 80)
        }
        .ignoresSafeArea()
    }
}

/// A sagging wire of warm bulbs that slowly trade brightness.
private struct StringLights: View {
    @State private var twinkle = false

    private let spans = 8
    private let bulbsPerSpan = 5
    private let top: CGFloat = 16
    private let sag: CGFloat = 26

    var body: some View {
        GeometryReader { geo in
            let spanWidth = geo.size.width / CGFloat(spans)
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: top))
                    for span in 0..<spans {
                        let x0 = CGFloat(span) * spanWidth
                        path.addQuadCurve(to: CGPoint(x: x0 + spanWidth, y: top),
                                          control: CGPoint(x: x0 + spanWidth / 2, y: top + sag * 2))
                    }
                }
                .stroke(Color.black.opacity(0.7), lineWidth: 2)

                ForEach(0..<(spans * bulbsPerSpan), id: \.self) { index in
                    let t = (CGFloat(index % bulbsPerSpan) + 0.5) / CGFloat(bulbsPerSpan)
                    let x = (CGFloat(index / bulbsPerSpan) + t) * spanWidth
                    let y = top + sag * 4 * t * (1 - t) + 9
                    Circle()
                        .fill(Theme.bulb)
                        .frame(width: 15, height: 15)
                        .shadow(color: Theme.bulb.opacity(0.9), radius: 10)
                        .opacity(index.isMultiple(of: 2) == twinkle ? 1 : 0.5)
                        .position(x: x, y: y)
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { twinkle = true }
        }
        .accessibilityHidden(true)
    }
}

/// A button drawn like the market's sign: when focused it is a white board with a black
/// border and black lettering; unfocused it dims to an outline.
struct BrandButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        Board(configuration: configuration, compact: compact)
    }

    private struct Board: View {
        let configuration: Configuration
        let compact: Bool
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .foregroundStyle(isFocused ? Color.black : Theme.textPrimary)
                .padding(.horizontal, compact ? 34 : 64)
                .padding(.vertical, compact ? 14 : 24)
                // Its own size only: a colour as a background otherwise runs on into the screen's
                // margin when the button sits at the edge of it.
                .background(isFocused ? Color.white : Color.white.opacity(0.08), ignoresSafeAreaEdges: [])
                .overlay(
                    Rectangle()
                        .strokeBorder(isFocused ? Color.black : Theme.textPrimary.opacity(0.55), lineWidth: compact ? 4 : 6)
                        .padding(compact ? 5 : 8)
                )
                .compositingGroup()
                .shadow(color: .black.opacity(isFocused ? 0.6 : 0), radius: 18, y: 10)
                .scaleEffect(configuration.isPressed ? 0.96 : (isFocused ? 1.03 : 1))
                .animation(.easeOut(duration: 0.18), value: isFocused)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}
