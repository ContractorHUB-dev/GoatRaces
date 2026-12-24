import SwiftUI

struct ContentView: View {
    @State private var coordinator = AppCoordinator()

    var body: some View {
        Group {
            switch coordinator.phase {
            case .ready:
                ReadyView(onStart: coordinator.startRace)
            case .racing(let result):
                switch coordinator.raceStyle {
                case .scene3D:
                    RaceView(result: result) {
                        coordinator.raceFinishedAnimating(result: result)
                    }
                case .flat:
                    FlatRaceView(result: result) {
                        coordinator.raceFinishedAnimating(result: result)
                    }
                }
            case .winner(let result):
                WinnerView(result: result, onDismiss: coordinator.returnToReady)
            }
        }
        .transition(.opacity)
        .task {
            RaceAssets.preload()
            #if DEBUG
            // `-autoStartRace` skips the Ready screen so the race can be checked from the command line.
            if ProcessInfo.processInfo.arguments.contains("-autoStartRace"), coordinator.phase == .ready {
                coordinator.startRace()
            }
            #endif
        }
    }
}

#Preview {
    ContentView()
}
