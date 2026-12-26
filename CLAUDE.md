# Goat Races

A tvOS app (SwiftUI, tvOS 18.5 target, no third-party dependencies) that runs dice-driven goat
races on a TV over a bar. Guests scan a QR code, pick on their phones, and winners get a coupon
that staff redeem. First venue: Boon Street Market; the app is built to be re-skinned per venue.

`PLAN.md` is the design record (one section per feature, newest last). `docs/Bar-Manager-SOP.md`
is the guide a bar manager follows. When behaviour staff can see changes, update both.

## Layout

- `GoatRaces/` — the app. New Swift files are picked up automatically (filesystem-synchronized
  groups); no project-file edit is needed.
- `GoatRacesTests/GoatRacesTests.swift` — the whole suite (Swift Testing).
- `Tools/` — one-off helpers: `audio/SOURCES.md` (where every sound came from and its licence),
  `qr/` (checks for the coupon QR reader), `blender/`, `icons/`.
- `docs/profiles/` — venue profiles that can be loaded in the Back Office.
- `relay/` — the Cloudflare Worker behind a venue's public address (plain JavaScript; Wrangler
  is its only dev dependency). `node relay/test/check.mjs` checks it; `node relay/test/standin.mjs` runs it
  locally for the simulator (launch the app with `-relay.address 127.0.0.1:8787`). Deploy only
  when asked.

## Build and test

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # if xcode-select points at CommandLineTools
xcodebuild -project GoatRaces.xcodeproj -scheme GoatRaces \
  -destination "platform=tvOS Simulator,id=<simulator id from: xcrun simctl list devices>" \
  -only-testing:GoatRacesTests test
```

- `xcodebuild` is the authority. Editor (SourceKit) diagnostics are often stale here.
- Do not edit Swift sources while an `xcodebuild` is running.
- Never run `sudo xcode-select -s`.
- A release is: bump `CURRENT_PROJECT_VERSION` (six occurrences in the project file), archive for
  `generic/platform=tvOS`, export with the App Store Connect options. Upload only when asked.

## How the app fits together

- `AppCoordinator` drives the phases: idle (logo) → ready (called to the post, picks open) →
  racing → winner.
- `RaceEngine` rolls the whole race up front from a seed; `RaceTimeline` turns the rolls into
  smooth motion. `RaceResult.placings()` is the official order of finish (the field as it stands
  on screen when the winner crosses), not `finishOrder`.
- `RaceSettings` (+ `Venue`, `HouseRules`, `RaceCallSettings`) is everything staff can change,
  saved by `SettingsStore`. Decode field by field with defaults so old saves keep loading, and
  add every new field to `sanitized()`.
- `Rigging` decides a race: a goat fixed for one race, then "winner by the picks", then
  character odds, then the dice. "Tight race" picks the closest of a batch of real races and
  never changes who wins.
- `PickRoom` holds picks and coupons. `SettingsServer` serves, on port 4628: the guest page
  (`PlayerWebPage`), the staff page (`SettingsWebPage`, at `/office`) and a JSON API.
- Two staff codes: admin (everything) and bartender (`/api/night`, `/api/race`, `/api/coupons`
  only). New staff routes must be placed on the right side of that line.
- `RelayLink` keeps a WebSocket open to the relay when the Apple TV has a public address, and
  answers its requests through the same `SettingsAPI` with `relayed: true`. Anything that trusts
  the caller's address or the staff codes must say what it does for a relayed caller (see
  "A public address" in `PLAN.md`).
- The web pages are single Swift string literals with inline script (the CSP allows nothing
  else). After editing one, extract the `<script>` and run `node --check` on it.
- `RaceAudio`, `RaceCall`, `VoiceService`: the bugle calls, crowd, bell and the race caller
  (the Apple TV's built-in voice, or ElevenLabs with a key typed into the Back Office).

## Rules for working here

- Secrets: never put an API key, access code or password in code, tests, docs, commits or chat.
  The ElevenLabs key lives only in the device keychain.
- Guest contact details (`GuestList`) are personal data: keep them on the device, never log or
  print them, and keep the consent wording and timestamps with each entry.
- ElevenLabs calls cost credit. For check races nobody will listen to, switch the caller to the
  built-in voice first (and confirm the switch), then restore it.
- Sounds and other downloaded assets need a known source and licence, recorded in
  `Tools/audio/SOURCES.md`.
- Content: no slurs, no f-bombs, no sexual jokes about real named people, no imitation of a real
  race caller's voice or signature lines. Seed goat names are racehorse-style, not jokes.
- TV screens: after changing one, screenshot it on the simulator in the plainest set-up and the
  longest-text one. Nothing may truncate or run into the screen margin.
- Launch flags help reach a screen directly: `-showSettings`, `-settingsPhone`, `-settingsVenue`,
  `-settingsPrize`, `-callToPost`, `-autoStartRace`, `-showWinner`, `-printCall`.
- Git: branch off `main` for each change, commit, push the branch, then fast-forward `main`.
  Commit and push only when asked.
