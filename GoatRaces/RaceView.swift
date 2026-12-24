import SwiftUI

/// The 3D race: a SceneKit beach course with a broadcast-style overlay.
///
/// This view replays the pre-simulated `RaceResult` roll by roll, exactly as the flat view did;
/// the scene controller just renders each roll's positions.
struct RaceView: View {
    let result: RaceResult
    let onFinished: () -> Void

    @State private var controller: RaceSceneController?
    @State private var sceneReady = false
    @State private var positions: [Int]
    @State private var currentFace = 0
    @State private var rollIndex = -1
    @State private var countdown: Int?
    @State private var winnerIndex: Int?

    init(result: RaceResult, onFinished: @escaping () -> Void) {
        self.result = result
        self.onFinished = onFinished
        _positions = State(initialValue: Array(repeating: 0, count: result.config.goatCount))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let controller {
                RaceSceneView(controller: controller)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
            if sceneReady {
                Group {
                    scrims
                    VStack(spacing: 0) {
                        header
                        Spacer(minLength: 0)
                        standings
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 44)
                    centerCallout
                }
                .transition(.opacity)
            } else {
                loadingCover
                    .transition(.opacity)
            }
        }
        .task { await runRace() }
    }

    // MARK: Overlay

    /// Shown while the scene loads and renders its first frame.
    private var loadingCover: some View {
        ZStack {
            LinearGradient(colors: [Theme.canvasTop, Theme.canvasBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 34) {
                Image("BoonStreetLogo")
                    .resizable()
                    .frame(width: 260, height: 260)
                Text("Goats to the start line…")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
        }
    }

    private var scrims: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 210)
            Spacer(minLength: 0)
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                .frame(height: 220)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        ZStack(alignment: .top) {
            HStack(alignment: .top, spacing: 22) {
                Image("BoonStreetLogo")
                    .resizable()
                    .frame(width: 112, height: 112)
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Theme.eventName.uppercased())
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .tracking(5)
                        .foregroundStyle(Theme.accentSoft)
                    Text("\(result.config.furlongs)-Furlong Dash")
                        .font(.system(size: 46, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text("First to \(result.config.furlongs) wins a \(Theme.prizeHeadline)")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary.opacity(0.9))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 22))
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("ROLL")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .tracking(5)
                        .foregroundStyle(Theme.accentSoft)
                    Text("\(max(rollIndex + 1, 0))")
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 6)
                .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 22))
            }
            DieCallout(goat: rolledGoat, face: currentFace)
                .id(rollIndex)
                .transition(.scale(scale: 0.72).combined(with: .opacity))
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
    }

    private var rolledGoat: Goat? {
        guard currentFace >= 1, currentFace <= Goat.roster.count else { return nil }
        return Goat.roster[currentFace - 1]
    }

    /// Goat indices ordered by distance run; ties keep lane order.
    private var ranking: [Int] {
        positions.indices.sorted { a, b in
            positions[a] != positions[b] ? positions[a] > positions[b] : a < b
        }
    }

    private var standings: some View {
        HStack(spacing: 12) {
            ForEach(Array(ranking.enumerated()), id: \.element) { place, index in
                StandingChip(
                    place: place + 1,
                    goat: Goat.roster[index],
                    position: positions[index],
                    furlongs: result.config.furlongs,
                    isLeader: place == 0 && positions[index] > 0,
                    isRolled: index == currentFace - 1
                )
            }
        }
        .animation(.spring(duration: 0.45), value: ranking)
    }

    @ViewBuilder
    private var centerCallout: some View {
        if let winnerIndex {
            let goat = Goat.roster[winnerIndex]
            HStack(spacing: 24) {
                Image(systemName: "flag.checkered")
                Text("#\(goat.number) \(goat.name) wins!")
            }
            .font(.system(size: 70, weight: .black, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 54)
            .padding(.vertical, 24)
            .background(goat.color, in: Capsule())
            .overlay(Capsule().stroke(.white, lineWidth: 5))
            .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
            .offset(y: 250)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
        } else if let countdown {
            Text(countdown > 0 ? "\(countdown)" : "They're off!")
                .font(.system(size: countdown > 0 ? 300 : 150, weight: .black, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .shadow(color: .black.opacity(0.6), radius: 20, y: 10)
                .id(countdown)
                .transition(.scale(scale: 1.5).combined(with: .opacity))
        }
    }

    // MARK: Playback

    @MainActor
    private func runRace() async {
        // Let the loading cover draw before the (synchronous) scene build.
        try? await Task.sleep(nanoseconds: 80_000_000)
        let scene = RaceSceneController(config: result.config)
        controller = scene
        // Hold the cover until SceneKit has a frame on screen, so the countdown never runs over black.
        var waited = 0
        while !scene.hasRenderedFirstFrame, waited < 120 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            if Task.isCancelled { return }
            waited += 1
        }
        withAnimation(.easeOut(duration: 0.5)) { sceneReady = true }
        try? await Task.sleep(nanoseconds: 900_000_000)
        if Task.isCancelled { return }

        for count in stride(from: 3, through: 1, by: -1) {
            withAnimation(.spring(duration: 0.35)) { countdown = count }
            try? await Task.sleep(nanoseconds: 850_000_000)
            if Task.isCancelled { return }
        }
        withAnimation(.spring(duration: 0.35)) { countdown = 0 }
        scene.beginRace()

        let lastIndex = result.firstPlaceRollIndex
        for i in 0...lastIndex {
            let event = result.rolls[i]
            let interval = pacing(for: event)

            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            if Task.isCancelled { return }

            withAnimation(.spring(duration: 0.3)) {
                if i >= 2 { countdown = nil }
                rollIndex = i
                currentFace = event.face
                positions = event.positionsAfter
            }
            scene.setPositions(event.positionsAfter)

            if let finisher = event.finisherThisRoll {
                scene.finish(winner: finisher)
                try? await Task.sleep(nanoseconds: 700_000_000)
                withAnimation(.spring(duration: 0.5, bounce: 0.35)) {
                    countdown = nil
                    winnerIndex = finisher
                }
                try? await Task.sleep(nanoseconds: 3_600_000_000)
                break
            }
        }
        if Task.isCancelled { return }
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

/// The die that just landed, tinted with the goat it sends forward.
private struct DieCallout: View {
    let goat: Goat?
    let face: Int

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(goat?.color ?? .white)
                RoundedRectangle(cornerRadius: 20)
                    .stroke(.white, lineWidth: 5)
                Text(face == 0 ? "–" : "\(face)")
                    .font(.system(size: 68, weight: .black, design: .rounded))
                    .foregroundStyle(goat == nil ? .black : .white)
            }
            .frame(width: 108, height: 108)
            if let goat {
                VStack(alignment: .leading, spacing: 0) {
                    Text("ROLLED")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .tracking(4)
                        .foregroundStyle(Theme.accentSoft)
                    Text(goat.name)
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.trailing, goat == nil ? 0 : 26)
        .padding(6)
        .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 26))
    }
}

private struct StandingChip: View {
    let place: Int
    let goat: Goat
    let position: Int
    let furlongs: Int
    let isLeader: Bool
    let isRolled: Bool

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(goat.color)
                Circle().stroke(.white.opacity(isRolled ? 1 : 0.35), lineWidth: isRolled ? 4 : 2)
                Text("\(goat.number)")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 48, height: 48)
            .scaleEffect(isRolled ? 1.12 : 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(goat.name)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                HStack(spacing: 7) {
                    Text(ordinal)
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(isLeader ? Theme.accentSoft : Theme.textMuted)
                        .frame(width: 32, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.2))
                            Capsule().fill(goat.color)
                                .frame(width: geo.size.width * CGFloat(min(position, furlongs)) / CGFloat(furlongs))
                        }
                    }
                    .frame(height: 8)
                    Text("\(min(position, furlongs))")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize()
                        .frame(minWidth: 22, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(isLeader ? 0.62 : 0.46), in: RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(isLeader ? Theme.accentSoft : .white.opacity(0.12), lineWidth: isLeader ? 3 : 1)
        )
    }

    private var ordinal: String {
        switch place {
        case 1: return "1st"
        case 2: return "2nd"
        case 3: return "3rd"
        default: return "\(place)th"
        }
    }
}
