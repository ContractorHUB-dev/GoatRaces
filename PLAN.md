# Goat Races — Plan

Apple TV app for **Boon Street Market** (Food Hall & Bar, Narragansett RI). A
d8-based goat race: 8 numbered goats, first to 10 furlongs wins a $25 gift card.
Runs on a TV mounted over the bar; manager hits "Start" on the Siri remote.

---

## v1 status — shipped (2026-04-19)

- tvOS 18.5 target, SwiftUI, `@Observable` coordinator, no third-party deps.
- Deterministic `RaceEngine` (SplitMix64-seeded) simulates the full race up-front:
  every roll, positions, and full finish order (1st–8th).
- Three screens: **Ready → Race → Winner**, auto-loops back to Ready after 30s.
- Audit log: every race appended as JSON in Application Support
  (`race-history.json`) — seed + rolls replay identically for dispute resolution.
- Branded (Theme.swift): charcoal + cream + burnt-orange canvas, turf-green
  race track, food-hall goat palette (tomato, pepper, mustard, basil, …).
- Engine test suite (10 tests) passes: determinism, every-goat-finishes,
  winner/finish-order alignment, no position overflow, etc.

---

## Before the first real restaurant run

**Product / ops**
- [ ] Confirm goat names with Boon Street (current ones are placeholders:
  Billy the Kid, Nanny McPhee, Hoof Hearted, Capra Maestro, Gruff Daddy,
  Bleaty McBleatface, Kidd Rock, Sir Baa-rington).
- [ ] Confirm ticket-printing plan — who prints numbered slips, what stock,
  how many per shift? (App is Model A: anonymous paper slips.)
- [ ] **Legal:** a purchase-gated chance-to-win is a sweepstakes in most US
  states and typically needs a no-purchase-necessary alternate entry to
  avoid being an illegal lottery. Confirm with Boon Street's counsel before
  first promotion. Not something the app enforces, but the operator needs it.
- [ ] Decide empty-goat policy (winning goat with no claimant): house keeps,
  rolls to next race, or staff discretion. Current app: just declares the
  winner; claim handling is out of scope.

**Tech / deployment**
- [ ] Hardware decision: use an existing Apple TV at the venue, or buy one?
- [ ] Distribution: TestFlight (simplest), ad-hoc with a dev-signed build,
  or App Store? TestFlight good enough for a single venue.
- [ ] Proper app icon + top-shelf image (currently default placeholders).
- [ ] Swap bundle ID away from `FAKETEAMID.RestaurantHUB.GoatRaces` and set
  a real dev team signing identity.
- [ ] App Store "Supports Controllers" / remote metadata if going through
  the store.

**Polish**
- [ ] Audio: crowd ambiance on Ready, dice-roll SFX per roll, horn/cheer on
  winner. Works visually today; sound would carry well in a bar.
- [ ] Tune race pacing on the actual TV in the room — 0.5s/roll may feel
  fast or slow depending on ambient attention. Tunable via
  `RaceConfig.rollIntervalSeconds`.
- [ ] Test the attract loop on a TV mounted high — text readable at 15ft?

---

## Open decisions (deferred)

- **Trigger mode.** Manual-only in v1. If Boon Street wants a scheduled
  nightly race (e.g. 9pm Fri/Sat) or a "race every N hours" loop, add to
  `AppCoordinator`.
- **History display.** We log races; we don't show them anywhere. A
  password-gated "Past Races" screen with seed + winner list would make the
  audit log useful without exposing it to customers.
- **Brand customization.** All in `Theme.swift`. If the app ever serves a
  second venue, lift the theme struct out of the enum and let the coordinator
  pick one per launch.

---

## v2 candidates (roughly prioritized)

1. **Exacta / trifecta** — engine already records full finish order. Add a
   second winner-screen variant that reveals 2nd and 3rd after a dwell, and
   updates copy ("exacta: #3 & #7 — $50 bonus"). Low lift.
2. **Audio pack** — horn, crowd, dice clack, cheer. Single `SoundPlayer`
   class using `AVAudioPlayer`.
3. **Past Races screen** — hidden behind a long-press or a 4-digit PIN entry
   (tvOS). Shows date, winner, seed, optionally exports history JSON.
4. **Scheduled auto-start** — `Timer.publish` + optional cron-ish config in
   `RaceConfig` (e.g. "auto-run Fri/Sat at 21:00").
5. **Spectator drama** — per-roll commentary ribbons ("Mustard pulls ahead!",
   "Basil is one away!"), photo-finish slow-mo when 2+ goats are at furlong 9.
6. **Odds board / multiple venues** — only if expanding.

---

## Build & test (CLI)

`xcode-select` is set to Command Line Tools on this machine; always prefix
with `DEVELOPER_DIR`:

```sh
# Build
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project GoatRaces.xcodeproj -scheme GoatRaces \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (4th generation)' \
  build

# Test
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project GoatRaces.xcodeproj -scheme GoatRaces \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (4th generation)' \
  test
```

In Xcode: open `GoatRaces.xcodeproj`, pick the Apple TV 4K sim destination,
Cmd-R to run, Cmd-Shift-R to show the Siri remote.

---

## File map (quick orientation)

```
GoatRaces/GoatRaces/
  Goat.swift           — 8-goat roster (name + color)
  Race.swift           — RaceConfig, RollEvent, RaceResult (all Codable)
  RaceRNG.swift        — SeededRNG (SplitMix64) behind a protocol
  RaceEngine.swift     — pure simulation, full finish order
  RaceHistory.swift    — append-only JSON log in Application Support
  Theme.swift          — colors + brand strings (one-file rebrand)
  AppCoordinator.swift — @Observable phase machine
  ContentView.swift    — root phase switch
  ReadyView.swift      — idle + Start button + goat lineup
  RaceView.swift       — 3D race: SceneKit scene + broadcast overlay, dynamic pacing
  FlatRaceView.swift   — original 2D lanes; fallback via AppCoordinator.raceStyle = .flat
  Race3D/
    RaceSceneController.swift — builds the scene; goats, camera, confetti per frame
    RaceSceneView.swift       — SCNView wrapper
    GoatNode.swift            — one goat: coat/blanket colours, gallop, celebration
    RaceAssets.swift          — loads + caches the USDZ models
    SceneTextures.swift       — drawn textures: signs, numbers, sand, sky, logo
    Models/Goat.usdz, Narragansett.usdz — generated, do not hand-edit
  WinnerView.swift     — big winner card + claim copy
GoatRacesTests/
  GoatRacesTests.swift — 10 engine tests
```

### 3D race assets

The goat and the Narragansett backdrop (Point Judith Light, The Towers, seawall,
Boon Street Market at the finish) are built by a Blender script and exported to USDZ:

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b \
  --python Tools/blender/build_race_assets.py -- \
  --out GoatRaces/Race3D/Models [--preview <dir for PNG renders>]
```

Reference photos of the market are in `Tools/blender/reference/`. The race scene uses
SceneKit so the tvOS 18.5 deployment target is unchanged.

Debug builds accept `-autoStartRace` to skip the Ready screen:
`xcrun simctl launch <device> RestaurantHUB.GoatRaces -autoStartRace`
