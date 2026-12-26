# Goat Races

A tvOS app (SwiftUI, tvOS 18.5 target, no third-party dependencies) that runs dice-driven goat
races on a TV over a bar. Guests scan a QR code, pick on their phones, and winners get a coupon
that staff redeem. First venue: Boon Street Market; the app is built to be re-skinned per venue.

This file is for anyone changing the repo, by hand or with a coding agent (Codex, Cursor,
Copilot, Gemini and the like read `AGENTS.md`; Claude Code reads `CLAUDE.md`, which only points
here). Keep the guidance in this one file.

**If you are an agent working for someone who is not a developer** (the product manager uses
ChatGPT Codex from a phone), read "Guardrails" below before anything else. It is short, and it
decides what you may change.

`PLAN.md` is the design record (one section per feature, newest last). `docs/Bar-Manager-SOP.md`
is the guide a bar manager follows. When behaviour staff can see changes, update both.

## Guardrails

The venue runs this app on race nights with nobody technical in the room. The person asking you
for a change may not be able to tell a safe edit from a risky one, so you have to.

**How every change travels**

1. On a branch, as one pull request per request. Never commit to `main`, never merge, never
   force-push.
2. Before you finish, run `node Tools/check.mjs` and fix what it marks FAIL. Put its last line in
   the pull request.
3. Say plainly in the pull request that the app was **not built** where you worked, unless you
   really built it on a Mac with Xcode. A cloud sandbox cannot build a tvOS app, and Swift that
   merely looks right often does not compile. The `app` check on the pull request builds it and
   runs the tests; it must be green, and a developer must approve, before anything merges.
4. Fill in the pull request template in plain words: what changes for guests or staff, how to see
   it, and every file the checker marked with `!`.

**Fine to change when asked**

- Words on the TV screens, the guest page and the staff page; colours and layout of those.
- Seed goat names and personalities (`Cast.swift`, `Goat.swift`), starter prizes, race
  call lines (`RaceCall.swift`, `RaceCommentary.swift`), within the content rules below.
- `docs/` (the bar manager's guide, venue profiles), `PLAN.md`.
- A new setting or option, done the way the existing ones are (see "How the app fits together"),
  with a test.

**Stop and say so first** (the checker marks these with `!`). Change them only when the request
is plainly about them, keep the change as small as it can be, and put a line at the top of the
pull request saying which of these you touched and why:

- `SettingsServer.swift`, `RelayLink.swift`: who may do what. Staff codes, the line between
  admin and bartender, what a guest's phone may do, what is allowed from outside the building.
- `GuestList.swift`: guests' contact details, the consent wording and its timestamps.
- `PickRoom.swift`, `RaceEngine.swift`, `RaceRNG.swift`, `Race.swift`, the `Rigging` code: picks,
  coupons and how a race is decided. A mistake here hands out prizes wrongly.
- `VoiceService.swift`: it spends the venue's money on every call.
- `relay/`: it is live on the internet and guests' phones go through it.

**Never, whoever asks.** If a request needs one of these, stop and explain that a developer has
to do it:

- Change the bundle id, signing team, version or build number, or anything else in
  `GoatRaces.xcodeproj` (new Swift files need no project edit).
- Edit `.github/`, `Tools/check.mjs` or this section to get a change through, or delete, skip or
  loosen a test to make it pass. A failing test is information: fix the code, or say what the
  test is protecting and ask.
- Deploy the relay, upload a build, or change anything on GitHub, Cloudflare or App Store Connect.
- Add a dependency, a package, an analytics or tracking service, or any call to a new outside
  service.
- Put a secret, an access code, or anything about a real guest in a file, a test, a commit or a
  pull request.
- Remove or weaken a limit or a check on staff codes, entry codes, sign-up consent or coupons.

**Keep it small.** Do what was asked and nothing else: no reformatting, no renaming, no tidying
of code you were not asked about. If the request is unclear, or the simplest way to do it runs
into a rule above, ask before writing code. A short question is better than a large guess.

## Layout

- `GoatRaces/` — the app. New Swift files are picked up automatically (filesystem-synchronized
  groups); no project-file edit is needed.
- `GoatRacesTests/GoatRacesTests.swift` — the whole suite (Swift Testing).
- `Tools/check.mjs` — the checks that run without a Mac (see "Guardrails").
  `.github/workflows/checks.yml` runs it, and the app's build and tests, on every pull request.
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
- The `app` check on pull requests builds with the Xcode on GitHub's Macs, which is older than
  the one the app is developed with (26.6 against 27.3 when this was written). Code has to
  compile on both: write out initializers for structs with private properties, and break long
  one-line expressions into typed steps.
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
- Guest routes take no code. A phone is known only by the random id its browser keeps
  (`X-Player`); anything a guest may do to a coupon must check it is that phone's coupon.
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
- Git, for developers: branch off `main` for each change, commit, push the branch, then
  fast-forward `main` (or merge the pull request, once `main` is protected). Commit, push, deploy
  the relay and upload a build only when asked. Everyone else: see "Guardrails".
- Before handing work back: run `node Tools/check.mjs` (it includes the relay's checks), and
  the test suite if you have a Mac with Xcode. Say plainly what was and was not checked.
