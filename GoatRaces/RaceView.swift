import SwiftUI

/// The 3D race: a SceneKit beach course with a broadcast-style overlay.
///
/// The result is already decided by `RaceEngine`. The scene plays it as continuous running
/// (see `RaceTimeline`); this view follows along and shows who is leading and by how much.
struct RaceView: View {
    let result: RaceResult
    /// This race's lineup: index = lane = number - 1.
    let goats: [Goat]
    let onFinished: () -> Void

    @State private var controller: RaceSceneController?
    @State private var sceneReady = false
    @State private var isRunning = false
    /// Goat indices, first place first.
    @State private var order: [Int]
    /// Lengths behind the leader, per goat index.
    @State private var gaps: [Double]
    @State private var clock = 0
    @State private var progress = 0.0
    @State private var countdown: Int?
    @State private var winnerIndex: Int?
    @State private var quip: Quip?
    /// The roll of the die being run now, when the house shows its dice.
    @State private var rollIndex: Int?

    /// One line of commentary about one goat.
    private struct Quip: Equatable {
        let id: Int
        /// Nil for a line that is not about one goat, such as the welcome before the off.
        let goat: Int?
        let text: String
    }

    /// Roughly one goat, nose to tail, in scene units.
    private static let length = 2.0

    init(result: RaceResult, goats: [Goat], onFinished: @escaping () -> Void) {
        self.result = result
        self.goats = goats
        self.onFinished = onFinished
        let count = result.config.goatCount
        _order = State(initialValue: Array(0..<count))
        _gaps = State(initialValue: Array(repeating: 0, count: count))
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
                        dice
                        Spacer(minLength: 0)
                        commentary
                        standings
                    }
                    .padding(.horizontal, 60)
                    .padding(.top, 30)
                    .padding(.bottom, 34)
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
                BrandLogo(size: 260)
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
                .frame(height: 300)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 22) {
            BrandLogo(size: 92)
            VStack(alignment: .leading, spacing: 2) {
                Text(Theme.eventName.uppercased())
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .tracking(5)
                    .foregroundStyle(Theme.accentSoft)
                Text("\(result.config.furlongs)-Furlong Dash")
                    .font(.system(size: 37, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("First past the post wins a \(Theme.prizeHeadline)")
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary.opacity(0.9))
            }
            .fixedSize()
            .padding(.horizontal, 18)
            .padding(.vertical, 5)
            .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 22))
            Spacer(minLength: 12)
            if isRunning, let leader = order.first {
                LeaderCallout(goat: goats[leader])
                    .id(leader)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            Spacer(minLength: 12)
            raceClock
        }
        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
    }

    /// The die, under the title, for houses that show their rolls.
    private var dice: some View {
        HStack {
            if let rollIndex, result.rolls.indices.contains(rollIndex), goats.indices.contains(result.rolls[rollIndex].face - 1) {
                DicePanel(roll: rollIndex + 1, goat: goats[result.rolls[rollIndex].face - 1],
                          earlier: result.rolls[max(0, rollIndex - 5)..<rollIndex].reversed().compactMap {
                              goats.indices.contains($0.face - 1) ? goats[$0.face - 1] : nil
                          })
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 18)
        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
    }

    private var raceClock: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text("RACE TIME")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .tracking(4)
                .foregroundStyle(Theme.accentSoft)
            Text(String(format: "%d:%02d", clock / 60, clock % 60))
                .font(.system(size: 40, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
            // How far the race has run, start to finish.
            HStack(spacing: 8) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.25))
                        Capsule().fill(Theme.accentSoft)
                            .frame(width: max(8, geo.size.width * progress))
                    }
                }
                .frame(width: 150, height: 8)
                Image(systemName: "flag.checkered")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 22))
    }

    /// The heckling, just above the running order. Keeps its height so nothing jumps when it changes.
    private var commentary: some View {
        ZStack {
            if let quip {
                QuipBanner(goat: quip.goat.map { goats[$0] }, text: quip.text)
                    .id(quip.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(height: 62)
        .padding(.bottom, 12)
        .animation(.spring(duration: 0.45), value: quip)
    }

    /// The running order, read left to right, top row first.
    private var standings: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: goats.count > 8 ? 7 : 10) {
            ForEach(Array(order.enumerated()), id: \.element) { place, index in
                StandingChip(
                    place: place + 1,
                    goat: goats[index],
                    gap: isRunning ? gaps[index] : nil,
                    compact: goats.count > 8
                )
            }
        }
        .animation(.spring(duration: 0.5), value: order)
    }

    @ViewBuilder
    private var centerCallout: some View {
        if let winnerIndex {
            let goat = goats[winnerIndex]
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
            .offset(y: 205)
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
        let scene = RaceSceneController(result: result, goats: goats)
        controller = scene
        // The whole race is known, so the call is written now and its lines fetched while the goats walk up.
        let show = SettingsStore.shared.settings
        let audio = RaceAudio.shared
        let call = show.call.hasCaller
            ? RaceCallScript.plan(timeline: scene.timeline, goats: goats, winner: result.winnerIndex, heckling: show.heckling, seed: result.seed,
                                  pace: show.call.energy.pace)
            : []
        let winnersLine = show.call.hasCaller && show.heckling ? RaceCommentary.winLine(for: goats[result.winnerIndex], seed: result.seed) : ""
        // In the gate the caller picks out one to watch and says the field is set.
        let intro = show.call.hasCaller
            ? RaceCallScript.intro(goats: goats, heckling: show.heckling, seed: result.seed)
            : []
        // And short lines for wherever the call would leave a silence, so the stretch is called nonstop.
        let spares = show.call.hasCaller ? RaceCallScript.spares(timeline: scene.timeline, goats: goats, pace: show.call.energy.pace) : []
        audio.prepare(call: call, spares: spares, intro: intro, afterwards: winnersLine.isEmpty ? [] : [winnersLine], settings: show.call)
        #if DEBUG
        // `-printCall` writes the caller's script to the console, to read a race's call without listening to it.
        if ProcessInfo.processInfo.arguments.contains("-printCall") {
            for line in intro { print("CALL  intro", line.goat.map { "#\(goats[$0].number)" } ?? "  ", line.text) }
            for line in call {
                print(String(format: "CALL %5.1fs %-9@ heat %.2f  speed x%.2f  volume %3.0f%%  #%d  %@", line.time, line.kind.rawValue as NSString, line.excitement,
                             show.call.energy.playback(line.kind == .finish ? RaceCallLine.finishPace : line.excitement),
                             100 * show.call.energy.loudness(line.excitement), goats[line.goat].number, line.text as NSString))
            }
            for spare in spares {
                print(String(format: "CALL spare %5.1f-%5.1fs heat %.2f  #%d  %@", spare.line.time, spare.until, spare.line.excitement,
                             goats[spare.line.goat].number, spare.line.text as NSString))
            }
            let talking = call.dropLast().reduce(0) { $0 + $1.seconds }
            print(String(format: "CALL race lasts %.1fs, %d lines, talking for %.0f%% of it, %d characters; winner's line: %@", scene.timeline.duration,
                         call.count, 100 * talking / max(scene.timeline.duration, 1), call.reduce(0) { $0 + $1.text.count }, winnersLine as NSString))
        }
        #endif
        // Hold the cover until SceneKit has a frame on screen, so the countdown never runs over black.
        var waited = 0
        while !scene.hasRenderedFirstFrame, waited < 120 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            if Task.isCancelled { return }
            waited += 1
        }
        withAnimation(.easeOut(duration: 0.5)) { sceneReady = true }
        audio.gather()   // the crowd is in before the bell
        // The call to the post was sounded on the start screen. Picking is over now, and a second,
        // different bugle call says so and turns the room back to the TV.
        let bugle = audio.assembly()
        if bugle > 0 {
            try? await Task.sleep(nanoseconds: UInt64((bugle + 0.1) * 1_000_000_000))
            if Task.isCancelled { return }
        }
        // Then the field is in the gate: the caller picks one out and says they are set, then
        // the count, the bell, and they are off.
        if intro.isEmpty {
            try? await Task.sleep(nanoseconds: 900_000_000)
            if Task.isCancelled { return }
        } else {
            try? await Task.sleep(nanoseconds: 600_000_000)
            if Task.isCancelled { return }
            for (index, line) in intro.enumerated() {
                let seconds = await audio.introduce(line.text)
                if Task.isCancelled { return }
                guard seconds > 0 else { continue }
                quip = Quip(id: -1 - index, goat: line.goat, text: line.text)
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                if Task.isCancelled { return }
            }
            quip = nil
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
        }

        for count in stride(from: 3, through: 1, by: -1) {
            withAnimation(.spring(duration: 0.35)) { countdown = count }
            try? await Task.sleep(nanoseconds: 850_000_000)
            if Task.isCancelled { return }
        }
        withAnimation(.spring(duration: 0.35)) { countdown = 0 }
        scene.beginRace()
        audio.off()

        // Follow the race the scene is running.
        var finished = false
        var commentator = RaceCommentator()
        let heckling = SettingsStore.shared.settings.heckling
        var random = SystemRandomNumberGenerator()
        var spokeAt = -3.0   // first line a few seconds in, then one every seven
        var lines = 0
        var captionFor = 0.0   // how long the caller's current line stays on screen
        while !finished {
            try? await Task.sleep(nanoseconds: 200_000_000)
            if Task.isCancelled { return }
            let now = scene.snapshot()
            finished = now.finished
            let newOrder = finished ? finishingOrder(now.distances) : reorder(order, by: now.distances)
            let front = now.distances[newOrder[0]]
            withAnimation(.spring(duration: 0.4)) {
                if now.elapsed > 1.4 { countdown = nil }
                isRunning = now.elapsed > 1.4
                order = newOrder
                // Half-length steps, so the figures are steady enough to read.
                gaps = now.distances.map { ((front - $0) / Self.length * 2).rounded() / 2 }
                progress = now.progress
                if show.showDice {
                    // The winner's roll stays up once it is home.
                    rollIndex = finished ? result.firstPlaceRollIndex : scene.timeline.roll(at: now.elapsed)
                }
            }
            clock = Int(now.elapsed)

            if !call.isEmpty {
                // The caller has a script: the caption is whatever is being said.
                if finished {
                    quip = nil
                    _ = audio.finish()
                } else if let line = audio.tick(elapsed: now.elapsed, progress: now.progress) {
                    lines += 1
                    quip = Quip(id: lines, goat: line.goat, text: line.text)
                    spokeAt = now.elapsed
                    captionFor = line.seconds + 0.8
                } else if now.elapsed - spokeAt > captionFor {
                    quip = nil
                }
                continue
            }
            if finished { _ = audio.finish() } else { _ = audio.tick(elapsed: now.elapsed, progress: now.progress) }

            if finished || now.progress > 0.95 {
                quip = nil   // leave the finish to the finish
            } else if heckling, isRunning, now.elapsed - spokeAt >= 7 {
                let line = commentator.next(order: newOrder, goats: goats, using: &random)
                lines += 1
                quip = Quip(id: lines, goat: line.goat, text: line.text)
                spokeAt = now.elapsed
            } else if now.elapsed - spokeAt > 5.6 {
                quip = nil
            }
        }

        try? await Task.sleep(nanoseconds: 500_000_000)
        if Task.isCancelled { return }
        withAnimation(.spring(duration: 0.5, bounce: 0.35)) {
            countdown = nil
            winnerIndex = result.winnerIndex
        }
        try? await Task.sleep(nanoseconds: 4_200_000_000)
        if Task.isCancelled { return }
        onFinished()
    }

    /// Keeps the previous order unless a goat is clearly past the one in front, so two goats
    /// running level do not swap places on every update.
    private func reorder(_ current: [Int], by distances: [Double]) -> [Int] {
        var order = current
        for index in 1..<order.count {
            var slot = index
            while slot > 0, distances[order[slot]] > distances[order[slot - 1]] + 0.15 {
                order.swapAt(slot, slot - 1)
                slot -= 1
            }
        }
        return order
    }

    /// At the line the winner is whoever the dice say; the rest by distance run.
    private func finishingOrder(_ distances: [Double]) -> [Int] {
        let rest = distances.indices.filter { $0 != result.winnerIndex }.sorted { distances[$0] > distances[$1] }
        return [result.winnerIndex] + rest
    }
}

/// Who is in front right now.
private struct LeaderCallout: View {
    let goat: Goat

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(goat.color)
                RoundedRectangle(cornerRadius: 18).stroke(.white, lineWidth: 4)
                Text("\(goat.number)")
                    .font(.system(size: 54, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 84, height: 84)
            VStack(alignment: .leading, spacing: 0) {
                Text("IN THE LEAD")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Theme.accentSoft)
                Text(goat.name)
                    .font(.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
            }
        }
        .padding(.trailing, 26)
        .padding(6)
        .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 26))
    }
}

/// A line of commentary, tagged with the goat it is about.
/// The roll being run right now. Every race is decided by a die with a side for each goat: each
/// roll moves that number's goat one furlong.
private struct DicePanel: View {
    /// Which roll of the race this is, counting from 1.
    let roll: Int
    let goat: Goat
    /// The goats rolled just before, newest first.
    let earlier: [Goat]

    var body: some View {
        HStack(spacing: 18) {
            Die(goat: goat)
                .frame(width: 88, height: 98)
                .id(roll)
                .transition(.asymmetric(insertion: .scale(scale: 0.3).combined(with: .opacity), removal: .opacity))
            VStack(alignment: .leading, spacing: 5) {
                Text("ROLL \(roll)")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Theme.accentSoft)
                    .monospacedDigit()
                Text(goat.name)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 7) {
                    ForEach(Array(earlier.enumerated()), id: \.offset) { offset, goat in
                        Text("\(goat.number)")
                            .font(.system(size: goat.number > 9 ? 14 : 17, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(goat.color, in: Circle())
                            .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1.5))
                            .opacity(1 - 0.16 * Double(offset))
                    }
                }
                .frame(height: 30, alignment: .leading)
            }
            .frame(width: 300, alignment: .leading)
        }
        .padding(.leading, 16)
        .padding(.trailing, 20)
        .padding(.vertical, 10)
        .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 22))
        .animation(.spring(duration: 0.35, bounce: 0.45), value: roll)
    }
}

/// The die, drawn as an eight-sided one seen face-on: six edges round the outside, one triangular face to the
/// front, in the colour of the goat whose number came up.
private struct Die: View {
    let goat: Goat

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let top = CGPoint(x: w / 2, y: 0), bottom = CGPoint(x: w / 2, y: h)
            let upperLeft = CGPoint(x: 0, y: h * 0.25), upperRight = CGPoint(x: w, y: h * 0.25)
            let lowerLeft = CGPoint(x: 0, y: h * 0.75), lowerRight = CGPoint(x: w, y: h * 0.75)
            let outline = Path { $0.addLines([top, upperRight, lowerRight, bottom, lowerLeft, upperLeft]); $0.closeSubpath() }
            let face = Path { $0.addLines([top, lowerRight, lowerLeft]); $0.closeSubpath() }
            ZStack {
                outline.fill(goat.color)
                outline.fill(.black.opacity(0.3))
                face.fill(goat.color)
                outline.stroke(.white, style: StrokeStyle(lineWidth: 3.5, lineJoin: .round))
                face.stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                Text("\(goat.number)")
                    .font(.system(size: h * (goat.number > 9 ? 0.32 : 0.4), weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .position(x: w / 2, y: h * 0.53)
            }
        }
    }
}

private struct QuipBanner: View {
    let goat: Goat?
    let text: String

    var body: some View {
        HStack(spacing: 16) {
            if let goat {
                ZStack {
                    Circle().fill(goat.color)
                    Circle().stroke(.white, lineWidth: 3)
                    Text("\(goat.number)")
                        .font(.system(size: goat.number > 9 ? 25 : 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }
                .frame(width: 48, height: 48)
            }
            Text(text)
                .font(.system(size: 33, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.leading, goat == nil ? 28 : 8)
        .padding(.trailing, 28)
        .padding(.vertical, 7)
        .frame(minHeight: 48 + 14)
        .background(.black.opacity(0.78), in: Capsule())
        .overlay(Capsule().stroke(goat?.color ?? Theme.accentSoft, lineWidth: 3))
        .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
    }
}

private struct StandingChip: View {
    let place: Int
    let goat: Goat
    /// Lengths behind the leader; nil before the off.
    let gap: Double?
    /// A field of more than eight takes a third row, so each row is a little shorter.
    var compact = false

    var body: some View {
        HStack(spacing: 12) {
            Text(ordinal)
                .font(.system(size: compact ? 23 : 26, weight: .black, design: .rounded))
                .foregroundStyle(isLeader ? Theme.accentSoft : Theme.textPrimary.opacity(0.8))
                .frame(width: 58, alignment: .leading)
            ZStack {
                Circle().fill(goat.color)
                Circle().stroke(.white.opacity(isLeader ? 1 : 0.4), lineWidth: isLeader ? 4 : 2)
                Text("\(goat.number)")
                    .font(.system(size: compact ? (goat.number > 9 ? 22 : 26) : 30, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: compact ? 44 : 52, height: compact ? 44 : 52)

            VStack(alignment: .leading, spacing: compact ? 0 : 1) {
                Text(goat.name)
                    .font(.system(size: compact ? 23 : 25, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(gapText)
                    .font(.system(size: compact ? 17 : 19, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isLeader ? Theme.accentSoft : Theme.textPrimary.opacity(0.75))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, compact ? 3 : 6)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(isLeader ? 0.66 : 0.5), in: RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(isLeader ? Theme.accentSoft : .white.opacity(0.12), lineWidth: isLeader ? 3 : 1)
        )
    }

    private var isLeader: Bool { place == 1 && gap != nil }

    private var ordinal: String {
        switch place {
        case 1: return "1st"
        case 2: return "2nd"
        case 3: return "3rd"
        default: return "\(place)th"
        }
    }

    /// Margin behind the leader in goat lengths, as a racecourse would give it.
    private var gapText: String {
        guard let gap else { return "Goat #\(goat.number)" }
        if place == 1 { return "Leading" }
        if gap < 0.5 { return "by a nose" }
        let whole = Int(gap)
        let half = gap - Double(whole) >= 0.5
        return (whole > 0 ? "\(whole)" : "") + (half ? "½" : "") + (gap <= 1 ? " length back" : " lengths back")
    }
}
