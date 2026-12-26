import SwiftUI

struct ContentView: View {
    @State private var coordinator = AppCoordinator()
    @State private var showSettings = false
    @Environment(\.scenePhase) private var scenePhase
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// Where phones go to pick a goat; nil if they can't (no network, switched off, or a venue on paper tickets).
    private var joinURL: String? {
        coordinator.settings.settings.rules.entry == .tickets ? nil : SettingsServer.shared.url
    }

    /// The call to the post: the bugle, then the caller welcomes the room and says how long
    /// there is to pick. Sounded when a race comes up on the start screen.
    @MainActor
    private func soundThePost() async {
        let show = coordinator.settings.settings
        let lines = show.call.hasCaller
            ? RaceCallScript.post(goats: coordinator.lineup.count, venue: show.venue.name, prize: show.prizeHeadline,
                                  furlongs: coordinator.config.furlongs, minutes: show.rules.minutesToPost, phones: joinURL != nil,
                                  seed: UInt64.random(in: 0...UInt64.max))
            : []
        await RaceAudio.shared.callToPost(lines, settings: show.call)
    }

    var body: some View {
        Group {
            switch coordinator.phase {
            case .idle:
                IdleView(onStart: { coordinator.callToPost() }, onSettings: { showSettings = true })
            case .ready:
                ReadyView(goats: coordinator.lineup, numbersHidden: coordinator.numbersHidden,
                          joinURL: joinURL, wifiName: coordinator.settings.settings.wifiName,
                          needsWifi: SettingsServer.shared.publicURL == nil,
                          room: coordinator.room, rules: coordinator.settings.settings.rules,
                          onStart: coordinator.startRace, onSettings: { showSettings = true },
                          onPost: { await soundThePost() })
            case .racing(let result):
                switch coordinator.raceStyle {
                case .scene3D:
                    RaceView(result: result, goats: coordinator.lineup) {
                        coordinator.raceFinishedAnimating(result: result)
                    }
                case .flat:
                    FlatRaceView(result: result, goats: coordinator.lineup) {
                        coordinator.raceFinishedAnimating(result: result)
                    }
                }
            case .winner(let result):
                WinnerView(result: result, goat: coordinator.lineup[result.winnerIndex],
                           phoneWinners: joinURL == nil ? nil : coordinator.room.lastWinners,
                           phoneBackers: coordinator.room.lastBackers,
                           kind: coordinator.room.kind,
                           placed: coordinator.room.lastPlacings.dropFirst().compactMap { number in coordinator.lineup.first { $0.number == number } },
                           payouts: coordinator.room.lastPayouts,
                           onDismiss: coordinator.returnToReady)
            }
        }
        .transition(.opacity)
        .fullScreenCover(isPresented: $showSettings) {
            SettingsView(store: coordinator.settings)
        }
        .onChange(of: coordinator.settings.settings) { old, new in
            coordinator.settingsChanged(from: old, to: new)
        }
        .onReceive(clock) { now in
            // Races on a schedule start themselves, but never while someone is in the Back Office.
            if !showSettings { coordinator.tick(now: now) }
        }
        .onChange(of: coordinator.phase) { _, phase in
            // The crowd does not follow you back to the logo. (The start screen sounds its own call to the post.)
            if phase == .idle { RaceAudio.shared.stop() }
        }
        .onChange(of: coordinator.settings.webEnabled) { _, _ in
            SettingsServer.shared.sync()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { SettingsServer.shared.sync() }
        }
        .task {
            RaceAssets.preload()
            SettingsServer.shared.sync()
            #if DEBUG
            // `-showSettings` opens the Back Office (add `-settingsPhone` for its phone-control page).
            if ProcessInfo.processInfo.arguments.contains("-showSettings") || ProcessInfo.processInfo.arguments.contains("-settingsVenue")
                || ProcessInfo.processInfo.arguments.contains("-settingsPrize")
                || UserDefaults.standard.string(forKey: "settingsPlace") != nil
                || UserDefaults.standard.string(forKey: "settingsCharacter") != nil {
                showSettings = true
            }
            // `-autoStartRace` skips the Ready screen so the race can be checked from the command line.
            if ProcessInfo.processInfo.arguments.contains("-autoStartRace") {
                coordinator.callToPost()
                if coordinator.phase == .ready { coordinator.startRace() }
            }
            // `-callToPost` calls the race at launch, as a click on the logo screen would.
            if ProcessInfo.processInfo.arguments.contains("-callToPost") { coordinator.callToPost() }
            // `-autoStartAfter <seconds>` leaves the Ready screen up that long first, so picks can be made.
            let delay = UserDefaults.standard.double(forKey: "autoStartAfter")
            if delay > 0 {
                coordinator.callToPost()
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                if coordinator.phase == .ready { coordinator.startRace() }
            }
            // `-showWinner` jumps straight to the Winner screen of a freshly simulated race.
            if ProcessInfo.processInfo.arguments.contains("-showWinner") {
                coordinator.callToPost()
                coordinator.startRace()
                if case .racing(let result) = coordinator.phase {
                    coordinator.raceFinishedAnimating(result: result)
                }
            }
            #endif
        }
    }
}

#Preview {
    ContentView()
}
