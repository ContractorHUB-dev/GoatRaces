import SwiftUI

/// The original flat 2D lane view. Kept as a fallback for `RaceStyle.flat`.
struct FlatRaceView: View {
    let result: RaceResult
    let goats: [Goat]
    let onFinished: () -> Void

    @State private var positions: [Int]
    @State private var currentFace: Int = 0
    @State private var rollIndex: Int = -1

    init(result: RaceResult, goats: [Goat], onFinished: @escaping () -> Void) {
        self.result = result
        self.goats = goats
        self.onFinished = onFinished
        _positions = State(initialValue: Array(repeating: 0, count: result.config.goatCount))
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.turfDeep, Theme.turf],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 28) {
                header
                track
                footer
            }
            .padding(60)
        }
        .task { await runRace() }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Theme.venueName.uppercased())
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .tracking(5)
                    .foregroundStyle(Theme.accentSoft)
                Text("\(result.config.furlongs)-Furlong Dash")
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            DieFace(face: currentFace)
            Spacer()
            Text("Roll \(max(rollIndex + 1, 0))")
                .font(.system(size: 36, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    private var track: some View {
        GeometryReader { geo in
            let laneCount = CGFloat(goats.count)
            let laneHeight = max(40, (geo.size.height - 70) / laneCount)
            VStack(spacing: 10) {
                ForEach(Array(goats.enumerated()), id: \.offset) { pair in
                    LaneView(
                        goat: pair.element,
                        position: positions[pair.offset],
                        furlongs: result.config.furlongs,
                        laneHeight: laneHeight
                    )
                }
            }
        }
    }

    private var footer: some View {
        Text("First to \(result.config.furlongs) wins a \(Theme.prizeHeadline)")
            .font(.system(size: 28, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.textPrimary.opacity(0.75))
    }

    private func runRace() async {
        let lastIndex = result.firstPlaceRollIndex
        for i in 0...lastIndex {
            let event = result.rolls[i]
            let interval = pacing(for: event)

            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))

            await MainActor.run {
                withAnimation(.easeOut(duration: interval * 0.8)) {
                    rollIndex = i
                    currentFace = event.face
                    positions = event.positionsAfter
                }
            }

            if event.finisherThisRoll != nil {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                break
            }
        }
        onFinished()
    }

    /// Speed up the opening rolls, normal in the middle, slow when a goat is within 2 of winning.
    private func pacing(for event: RollEvent) -> Double {
        let base = result.config.rollIntervalSeconds
        let leader = event.positionsAfter.max() ?? 0
        let toFinish = result.config.furlongs - leader
        if toFinish <= 2 { return base * 1.4 }
        if event.rollIndex < 8 { return base * 0.7 }
        return base
    }
}

private struct LaneView: View {
    let goat: Goat
    let position: Int
    let furlongs: Int
    let laneHeight: CGFloat

    var body: some View {
        HStack(spacing: 16) {
            numberBadge
            track
        }
        .frame(height: laneHeight)
    }

    private var numberBadge: some View {
        ZStack {
            Circle().fill(goat.color)
            Text("\(goat.number)")
                .font(.system(size: 32, weight: .black, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: laneHeight * 0.85, height: laneHeight * 0.85)
    }

    private var track: some View {
        GeometryReader { geo in
            let furlongWidth = geo.size.width / CGFloat(furlongs)
            let clamped = min(position, furlongs)
            let offsetX = furlongWidth * CGFloat(clamped) - furlongWidth * 0.5
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.35))
                furlongTicks(width: geo.size.width)
                finishLine(width: geo.size.width)
                GoatToken(goat: goat, size: laneHeight * 0.75)
                    .offset(x: max(0, offsetX))
            }
        }
    }

    private func furlongTicks(width: CGFloat) -> some View {
        let spacing = width / CGFloat(furlongs)
        return ZStack(alignment: .leading) {
            ForEach(1..<furlongs, id: \.self) { i in
                Rectangle()
                    .fill(Theme.laneStripe)
                    .frame(width: 2)
                    .offset(x: spacing * CGFloat(i))
            }
        }
    }

    private func finishLine(width: CGFloat) -> some View {
        Rectangle()
            .fill(Theme.finishLine)
            .frame(width: 4)
            .offset(x: width - 4)
    }
}

private struct GoatToken: View {
    let goat: Goat
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(goat.color)
                .shadow(color: .black.opacity(0.4), radius: 6, x: 0, y: 4)
            Text("🐐")
                .font(.system(size: size * 0.7))
        }
        .frame(width: size, height: size)
    }
}

private struct DieFace: View {
    let face: Int

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(.white)
                .frame(width: 110, height: 110)
                .shadow(color: .black.opacity(0.4), radius: 8, y: 6)
            Text(face == 0 ? "–" : "\(face)")
                .font(.system(size: 64, weight: .black, design: .rounded))
                .foregroundStyle(.black)
        }
    }
}
