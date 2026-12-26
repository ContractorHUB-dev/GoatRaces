import SwiftUI

struct ReadyView: View {
    let goats: [Goat]
    /// A rig is on: numbers are dealt at the off, so they are covered here.
    var numbersHidden = false
    /// Where the QR code sends phones to pick a goat; nil when phones can't connect.
    var joinURL: String? = nil
    var wifiName = ""
    /// False when the code leads to a public address, which works from any network.
    var needsWifi = true
    /// Phones picking for this race; nil in previews.
    var room: PickRoom? = nil
    var rules = HouseRules()
    let onStart: () -> Void
    /// Play/Pause on the remote opens the Back Office.
    var onSettings: () -> Void = {}
    /// The call to the post, sounded once each time a race comes up on this screen.
    var onPost: (() async -> Void)? = nil
    @State private var pulse = false

    var body: some View {
        ZStack {
            BrandBackdrop()

            VStack(spacing: 26) {
                header
                if let joinURL {
                    HStack(alignment: .center, spacing: 60) {
                        // The prize, the button and the clock are never squeezed: they take the width
                        // they need, and the steps beside the code fit themselves to what is left.
                        joinPanel(joinURL)
                        VStack(spacing: 26) {
                            prizeBanner(compact: true)
                            startButton
                            countdown
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                    }
                    .padding(.top, 6)
                    Spacer(minLength: 0)
                } else {
                    prizeBanner(compact: false)
                    Spacer(minLength: 0)
                    startButton
                    countdown
                    Spacer(minLength: 0)
                }
                GoatLineup(goats: goats, numbersHidden: numbersHidden, room: joinURL == nil ? nil : room)
            }
            .padding(.horizontal, 80)
            .padding(.top, joinURL == nil ? 84 : 70)
            .padding(.bottom, 30)
        }
        .onAppear { pulse = true }
        .onPlayPauseCommand(perform: onSettings)
        .task(id: room?.round) { await onPost?() }
    }

    private var header: some View {
        let big = joinURL == nil
        return HStack(spacing: big ? 48 : 40) {
            BrandLogo(size: big ? 250 : 190)
            Group {
                if big {
                    Text(Theme.eventName.uppercased())
                        .font(Theme.brand(214))
                        .tracking(4)
                } else {
                    VStack(spacing: 0) {
                        Text("SCAN QR CODE NOW")
                            .foregroundStyle(Theme.accent)
                        Text("TO PICK YOUR GOAT IN THE NEXT RACE")
                    }
                    .font(Theme.brand(78))
                    .tracking(2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxHeight: 190)
                }
            }
            .foregroundStyle(Theme.textPrimary)
            .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
        }
    }

    /// The way in: scan, pick a goat, and the coupon lands on your phone if it wins.
    private func joinPanel(_ url: String) -> some View {
        HStack(spacing: 36) {
            if let code = QRCode.image(for: url) {
                Image(uiImage: code)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 280, height: 280)
                    .padding(14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("PICK YOUR GOAT")
                    .font(Theme.brand(72))
                    .tracking(2)
                    .foregroundStyle(Theme.accent)
                    .fixedSize()
                ForEach(Array(steps.enumerated()), id: \.offset) { step($0.offset + 1, $0.element) }
                if needsWifi {
                    Text(wifiName.isEmpty ? "Bar Wi-Fi only" : "Wi-Fi: \(wifiName)")
                        // Read from across a bar, and needed: off this network the code leads nowhere.
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Text(kind != .win ? (rules.prizesPerRace == 0 ? "Get them right and the coupon is on your phone."
                                     : "Get them right and you're in the draw for the prize.")
                     : rules.prizesPerRace == 0 ? "If it wins, the coupon is on your phone."
                     : rules.prizesPerRace == 1 ? "If it wins, one phone on it is drawn for the prize."
                     : "If it wins, \(rules.prizesPerRace) phones on it are drawn for the prize.")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .font(.system(size: 27, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.accentSoft)
                    .padding(.top, 2)
                if let room {
                    Text(room.picks.isEmpty ? "Nobody's in yet" : room.picks.count == 1 ? "1 phone in for this race" : "\(room.picks.count) phones in for this race")
                        .font(.system(size: 24, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textMuted)
                        .contentTransition(.numericText())
                }
            }
        }
    }

    /// What phones pick in the race being called: the winner, or the first few home in order.
    private var kind: RaceSettings.PickKind { SettingsStore.shared.settings.picking }

    private var pickStep: String {
        switch kind {
        case .win: return numbersHidden ? "Pick a number" : "Pick a goat"
        case .exacta: return "Exacta: pick 1st and 2nd, in order"
        case .trifecta: return "Trifecta: pick 1st, 2nd and 3rd, in order"
        case .superfecta: return "Superfecta: pick the first four, in order"
        }
    }

    /// What getting only the front of an exacta, trifecta or superfecta right wins, best first.
    /// Empty for a single pick, and when those levels win nothing.
    private var lesserTiers: [RaceSettings.PrizeTier] {
        let show = SettingsStore.shared.settings
        return RaceSettings.tiers(kind, prize: show.prizeHeadline, lesser: show.lesserPrizes).filter { $0.right < kind.places }
    }

    /// Scanning is always the first numbered step.
    private var steps: [String] {
        var list: [String] = []
        list.append(rules.entry != .either && rules.signupOnPhones == .required ? "Scan the code and sign up" : "Scan the code")
        list.append(rules.entry == .code ? "Enter the code from your server"
                    : rules.entry == .either ? "Sign up free, or use a code from the bar" : pickStep)
        if kind != .win, rules.entry != .phones { list.append(pickStep) }
        return list
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(spacing: 14) {
            Text("\(number)")
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundStyle(.black)
                .frame(width: 40, height: 40)
                .background(Theme.accentSoft, in: Circle())
            Text(text)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func prizeBanner(compact: Bool) -> some View {
        VStack(spacing: 8) {
            Text((compact && !lesserTiers.isEmpty ? "Tonight's Prizes" : "Tonight's Prize").uppercased())
                .font(.system(size: compact ? 24 : 26, weight: .bold, design: .rounded))
                .tracking(8)
                .foregroundStyle(Theme.accentSoft)
                .fixedSize()
            Text(Theme.prizeHeadline.uppercased())
                .font(Theme.brand(compact ? 66 : 84))
                .tracking(2)
                .foregroundStyle(Theme.accent)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            if compact, kind != .win {
                // The headline prize is for the whole pick; under it, a row for each lesser level.
                Text("\(kind.name): all \(kind.places) right, in order")
                    .font(.system(size: 25, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary.opacity(0.9))
                    .fixedSize()
                if !lesserTiers.isEmpty {
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                        ForEach(lesserTiers, id: \.right) { tier in
                            GridRow {
                                Text(tier.name)
                                    .foregroundStyle(Theme.textMuted)
                                    .gridColumnAlignment(.trailing)
                                Text(tier.prize)
                                    .foregroundStyle(Theme.accentSoft)
                            }
                        }
                    }
                    .font(.system(size: 25, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.top, 6)
                }
            }
            if !compact {
                Text(Theme.subtitle)
                    .font(.system(size: 28, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textPrimary.opacity(0.9))
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: compact ? 640 : .infinity)
    }

    /// When the race goes off by the clock: how long guests have left to pick.
    @ViewBuilder private var countdown: some View {
        if let due = room?.startsAt {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = max(0, Int(due.timeIntervalSince(context.date).rounded(.up)))
                Text("Race starts in \(left / 60):\(String(format: "%02d", left % 60))")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .fixedSize()
                    .foregroundStyle(Theme.accentSoft)
            }
        }
    }

    private var startButton: some View {
        Button(action: onStart) {
            HStack(spacing: 20) {
                Image(systemName: "flag.checkered.2.crossed")
                Text("Start the Race".uppercased())
                    .font(Theme.brand(joinURL == nil ? 58 : 50))
                    .tracking(3)
                    .fixedSize()
            }
            .font(.system(size: joinURL == nil ? 46 : 40, weight: .bold, design: .rounded))
        }
        .buttonStyle(BrandButtonStyle())
        .scaleEffect(pulse ? 1.04 : 1.0)
        .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
    }
}

private struct GoatLineup: View {
    let goats: [Goat]
    let numbersHidden: Bool
    /// Shows how many phones are on each number, when phones can pick.
    let room: PickRoom?

    var body: some View {
        if goats.count > 8 {
            // A bigger field goes in two rows, each goat's name beside its number.
            let half = (goats.count + 1) / 2
            VStack(alignment: .leading, spacing: 16) {
                ForEach([Array(goats.prefix(half)), Array(goats.dropFirst(half))], id: \.first?.id) { row in
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(row) { goat in
                            HStack(alignment: .top, spacing: 12) {
                                disc(goat, size: 62)
                                VStack(alignment: .leading, spacing: 2) {
                                    name(goat, size: 22, lines: 2).multilineTextAlignment(.leading)
                                    tagline(goat, size: 16, lines: 1)
                                    picks(goat, size: 16)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(width: 280, alignment: .leading)
                        }
                    }
                }
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                ForEach(goats) { goat in
                    VStack(spacing: 6) {
                        disc(goat, size: 76)
                        name(goat, size: 25, lines: 2)
                            .multilineTextAlignment(.center)
                            .frame(width: 208, height: 62, alignment: .top)
                        tagline(goat, size: 19, lines: 2)
                            .multilineTextAlignment(.center)
                            .frame(width: 208, height: 46, alignment: .top)
                        picks(goat, size: 19)
                    }
                }
            }
        }
    }

    private func disc(_ goat: Goat, size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(numbersHidden ? Color.white.opacity(0.16) : goat.color)
                .frame(width: size, height: size)
            Text(numbersHidden ? "?" : "\(goat.number)")
                .font(.system(size: size * (goat.number > 9 && !numbersHidden ? 0.42 : 0.5), weight: .black, design: .rounded))
                .foregroundStyle(.white)
        }
    }

    private func name(_ goat: Goat, size: CGFloat, lines: Int) -> some View {
        Text(goat.name)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.textPrimary.opacity(0.9))
            .lineLimit(lines)
            .minimumScaleFactor(0.8)
    }

    private func tagline(_ goat: Goat, size: CGFloat, lines: Int) -> some View {
        Text(goat.tagline)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .italic()
            .foregroundStyle(Theme.accentSoft)
            .lineLimit(lines)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder
    private func picks(_ goat: Goat, size: CGFloat) -> some View {
        if let room {
            let backers = room.backers(of: goat.number)
            Text(backers == 0 ? " " : backers == 1 ? "1 pick" : "\(backers) picks")
                .font(.system(size: size, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textMuted)
                .contentTransition(.numericText())
        }
    }
}

#Preview {
    ReadyView(goats: Goat.roster, onStart: {})
}
