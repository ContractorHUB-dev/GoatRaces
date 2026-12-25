//
//  GoatRacesApp.swift
//  GoatRaces
//
//  Created by Matt Parks on 4/19/26.
//

import SwiftUI

@main
struct GoatRacesApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                // The start screen sits untouched between races: keep the Apple TV's screen saver off it.
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        }
    }
}
