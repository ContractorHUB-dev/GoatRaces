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
- [ ] Confirm goat names with Boon Street (the seed is now racehorse names; see "Seed names").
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
- [x] Proper app icon + top-shelf image (see "App icon and TestFlight").
- [x] Bundle ID is `app.restauranthub.goatraces`, signed automatically by the project's team.
- [ ] App Store "Supports Controllers" / remote metadata if going through
  the store.

**Polish**
- [ ] Audio: crowd ambiance on Ready, dice-roll SFX per roll, horn/cheer on
  winner. Works visually today; sound would carry well in a bar.
- [ ] Tune race pacing on the actual TV in the room. The 3D race runs 60–90 s
  (1.5 s per roll to the winner, clamped) — see `RaceTimeline`. The flat
  fallback still uses `RaceConfig.rollIntervalSeconds`.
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
  Goat.swift           — a goat, how a lineup is drawn from the cast, and the seed names (`GoatNames`)
  Cast.swift           — `GoatCharacter`: one member of the cast (names, taglines, lines, costume,
                         running style, odds), and the seed cast a fresh install starts with
  RaceCommentary.swift — the roast: the seed lines for the seed cast, and what gets said when
  RaceSettings.swift   — what staff can change (`RaceSettings`), where it is saved (`SettingsStore`),
                         and the rig (`Rigging`)
  SettingsView.swift   — the Back Office screen on the TV (Play/Pause on the Ready screen)
  SettingsServer.swift — the web server in the app (local network): the guests' pick-a-goat page,
                         the staff page, and the JSON API behind both
  SettingsWebPage.swift — the staff page (/office): settings and coupons to redeem
  PlayerWebPage.swift  — the guests' page (/): pick a goat, collect the coupon
  PickRoom.swift       — who picked which number this race, and the coupons won (`Coupon`)
  RaceCall.swift       — the caller's script for one race, written from the timeline before the off
  RaceAudio.swift      — plays the sounds and says the call
  VoiceService.swift   — ElevenLabs client, the key in the keychain, the cache of spoken lines
  GuestList.swift      — guests who signed up on their phone (`Contact`): what they gave, what they
                         agreed to and when; cleaning what is typed; the spreadsheet for staff
  Venue.swift          — whose place this is (`Venue`: name, look, tone, signs, buildings), how it
                         runs the game (`HouseRules`), and its logo as an image (`VenueLogo`)
  Scenery.swift        — the eight spots on the course, the kinds of building that can stand on
                         them, and what each sign says
  Race.swift           — RaceConfig, RollEvent, RaceResult (all Codable)
  RaceRNG.swift        — SeededRNG (SplitMix64) behind a protocol
  RaceEngine.swift     — pure simulation, full finish order
  RaceHistory.swift    — append-only JSON log in Application Support
  Theme.swift          — colors + brand strings (one-file rebrand)
  AppCoordinator.swift — @Observable phase machine
  ContentView.swift    — root phase switch
  BrandViews.swift     — logo, string-light backdrop, sign-style button (Ready + Winner)
  ReadyView.swift      — idle + Start button + goat lineup
  RaceTimeline.swift   — turns the rolls into continuous running (smooth curves, 60–90 s, or
                         about as long as the house rules ask for)
  RaceView.swift       — 3D race: SceneKit scene + broadcast overlay (leader, clock, running order)
  FlatRaceView.swift   — original 2D lanes; fallback via AppCoordinator.raceStyle = .flat
  Race3D/
    RaceSceneController.swift — builds the 240-unit course; goats, camera, confetti per frame;
                                stands a building on each spot (`Scenery`) and hangs the signs
    RaceSceneView.swift       — SCNView wrapper
    GoatNode.swift            — one goat: coat/blanket colours, gallop, celebration, and each
                                persona's costume and running style
    RaceAssets.swift          — loads + caches the USDZ models
    SceneTextures.swift       — drawn textures: signs, numbers, sand, sky, logo
    Models/Goat.usdz, Narragansett.usdz — generated, do not hand-edit
  WinnerView.swift     — big winner card + claim copy
GoatRacesTests/
  GoatRacesTests.swift — engine, timeline, lineup, commentary, settings, rigging and settings-API tests
```

### 3D race assets

The goat, the shore (beach, seawall, street, point) and one model of each kind of building are
built by a Blender script and exported to USDZ:

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b \
  --python Tools/blender/build_race_assets.py -- \
  --out GoatRaces/Race3D/Models [--preview <dir for PNG renders>]
```

Reference photos of the market are in `Tools/blender/reference/`. The race scene uses
SceneKit so the tvOS 18.5 deployment target is unchanged.

Each building is its own object, `Kind<id>`, modelled at the scene's origin with the middle of
its front at ground level and its sign anchor (`<id>Sign`) parented to it. The app moves a copy
onto each spot. To add a kind of building: model it in the script (add it to `KINDS`, and to
`SIGN_W` if it has a sign), rebuild, then add it to `Scenery.kinds` and, for a sign, a style in
`SceneTextures.placeSigns`. A spot's position is in two places that must agree: `SLOTS` in the
script (used for the preview renders) and `Scenery.spots`. `SceneryTests` checks that every kind
has its model and sign anchor.

Debug builds accept `-autoStartRace` to skip the Ready screen (add `-raceSkip <seconds>` to start
the race that far in):
`xcrun simctl launch <device> app.restauranthub.goatraces -autoStartRace`
and `-showWinner` to jump straight to the Winner screen.

## Back Office (settings)

On the TV: press Play/Pause on the Ready screen. From a phone: open "Change settings from a phone"
there, then scan the code or type the address and the six-digit access code.

What can be changed: the cast itself, each character's odds (fair, favourite, long shot, can't
win, always wins), what stands on each spot of the course, heckling on or off, and the prize.
Saved on the Apple TV; changes apply from the next race.

The prize is picked from a saved list (`prizes`, up to 12; four starters) or typed, and a typed
one can be kept on the list. Leaving `prize` blank gives the standing prize. A race keeps the
prize it started with (`PickRoom.prize`): changing it mid-race changes the next race, so the
screen, the phones and the coupons of one race always agree.

The cast is data, not code. Rookie, Big Boss, Surfer Dude, Her Ladyship, Brainiac and Cat Lady (and "the randoms" who
fill the other lanes) are only the seed a fresh install starts with (`GoatCharacter.seedCast`).
Characters can be renamed, added (up to 16) and deleted, and each has its own goat names, taglines,
lines for each moment of the race, costume, running style and how much it gets picked on. In a
line, `{who}` is the character's name and `{name}` is the name their goat is running under; a
character with no lines for a moment borrows the randoms' lines, and one with no goat names runs
under their own name. Every character gets a goat in each race; with more than eight, eight are
drawn per race. "Reset" (or `PUT {}`) goes back to the seed. Once anything has been changed, the
saved cast is what the app uses, so later edits to the seed in code only reach a reset install.

The rig follows the character, never the ticket number. While any character is not Fair, numbers
are dealt to the goats as the race starts (the Ready screen shows "?" until then), so every ticket
number still wins one race in eight. A rigged race is a real dice race re-rolled until the chosen
goat wins; it replays from its seed like any other and is marked `rigNote` in the history file.

The web side is served by the app itself on port 4628, plain HTTP, local network only:

    GET   /office               the form
    GET   /api/settings         { "settings": {...}, "catalog": {...} }
    PUT   /api/settings         replace all settings with the JSON body ({} resets everything)
    PATCH /api/settings         change only the top-level keys sent
    GET   /api/coupons          coupons not yet redeemed
    POST  /api/coupons/redeem   { "code": "K7WQ2M" }
    GET   /api/race             the race on the TV: phase, field, picks in, a fix if there is one
    POST  /api/race             { "action": "start" | "ready" } or { "action": "fix", "goat": "Name" | null }
    PUT   /api/logo             the body is a PNG or JPEG (under 480 KB); becomes the venue's logo
    POST  /api/venue/new        { "name": "Salty Dog Saloon" }  a clean slate under that name
    GET   /api/contacts         guest sign-ups: how many, and the latest forty
    GET   /api/contacts.csv     every sign-up as a spreadsheet
    POST  /api/contacts/remove  { "id": "…" }  take one guest off the list
    POST  /api/contacts/clear   delete the whole list

    curl -H "X-Access-Code: 123456" http://<apple-tv-address>:4628/api/settings
    curl -X PATCH -H "X-Access-Code: 123456" -d '{"odds":{"jake":"cantWin"}}' http://<apple-tv-address>:4628/api/settings

Every /api call needs the access code shown on the TV. Five wrong codes from one device lock it
out for a minute. "New access code" on the TV signs every staff phone out; "Phones can connect"
off closes the port (guests' page included). Whatever is posted is cleaned before it is kept (`RaceSettings.sanitized`).

Debug launch arguments: `-showSettings` opens the Back Office, `-settingsPhone` its phone page,
`-settingsPrize` the prize page, `-settingsPlace <spot id>` one spot of the course (e.g. `Iggys`),
`-settingsCharacter <id>` one character's page (e.g. `jake`).

## Picking goats on a phone, and coupons

The Ready screen shows a QR code for `http://<apple-tv-address>:4628/`. A guest on the same Wi-Fi
scans it, picks a goat (they can change their mind until the race starts), and watches the TV. When
the Winner screen comes up, every phone on the winning number gets a coupon for the prize: a
six-character code on that same page. Staff redeem it in the Back Office (TV: Picking goats →
Coupons to redeem; phone: top of /office); the guest's page then shows it as Redeemed, so a
screenshot is worth nothing. If phones can't connect (switch off, or no network) the Ready and
Winner screens fall back to the paper-ticket wording.

How it works (`PickRoom`, driven by `AppCoordinator`):
- A phone is a random id its browser keeps in localStorage, sent as `X-Player`. No names, no
  accounts. Clearing the browser's data loses the phone's coupons.
- `GET /api/game` is the race as that phone should see it; `POST /api/pick` `{round, number}`.
  No access code. The page asks again every two seconds.
- Picks are on numbers. Picks close before the race is simulated, and the winner is not sent to
  phones until the Winner screen is up, although the result exists from the start.
- With a rig on, phones see numbers only ("goats are dealt when the race starts"), the same as
  the TV's "?", so a pick is still one chance in eight whatever the rig says.
- "One pick per phone" (on by default) allows one phone id per network address per race, so one
  person can't back all eight from private tabs. If the bar's Wi-Fi puts every guest behind one
  address, only the first could pick: turn it off in that case.
- Everyone on the winner gets a coupon. Ten phones on the winner means ten prizes: set the prize
  text with that in mind.
- Coupons are kept in Application Support/coupons.json; unclaimed ones are dropped after 30 days.
- "Wi-Fi name to show by the QR code" is only a label on the Ready screen.

Limits worth knowing: it is plain HTTP on the local network, so a guest on cellular gets nothing,
and some guest networks stop devices talking to each other (client isolation), which would block
it entirely. Reaching phones off the Wi-Fi needs a relay: see "A public address" at the end.

Debug: `-autoStartAfter <seconds>` holds the Ready screen that long and then starts the race;
`-raceWinner <number>` decides which number wins (debug builds only, for demos and recordings;
the race is marked `demo: -raceWinner` in the history file).

## Race call and sound

`RaceCall.swift` writes the call, `RaceAudio.swift` plays it, `VoiceService.swift` talks to the
voice service and keeps its key.

The race is decided before it is shown, so `RaceCallScript.plan` writes the whole call up front
from `RaceTimeline`: the off, the break, each change of leader that sticks, anyone gaining or
losing three places, the half, the stretch, a last line about the winner, and the finish by name
and number. Between those the caller never stops: every gap is filled with the running order
(the leader and by how far, second, third, the pack, the back), and with heckling on every third
of those lines is one of the cast's roasts. About 85% of a race is talk; the rest is the breath
between lines. Lines never overlap and the finish is always called on the line. Every line is
also the caption on screen.

**Before the off** (`RaceCallScript.intro`): the bugle plays out, then the caller says where we
are and what they are running for, picks out one of the field by number, name and tagline, and
says they are at the post; then the countdown. The first and last of those lines have no goat's
name in them, so a voice service records them once per venue and prize. The goat picked out is
drawn without looking at who wins. With no caller the countdown ends with the bugle as before.

**Which voice.** A venue that has not chosen one starts with "Racecaller" if its ElevenLabs
account has a voice of that name (`ElevenLabs.ownCaller`): that is the voice designed for these
races, and since it is not in the public library it exists only on accounts that made it. A
venue still on the old default moves to it once. Otherwise the start is the house voice, "David
- Sports Arena Announcer", from ElevenLabs' public library; the app adds it to the account
(`ElevenLabs.startingVoice`). Library voices need a paid ElevenLabs plan. On a free account the
service refuses them (402), and then the most caller-like of its stock voices calls instead and
the Back Office says so; the chosen voice stays chosen for when the plan allows it. With no key,
no credit or no usable voice at all, the Apple TV's own voice calls the race: a race is never
called by nobody.

The call is an arc, the way a big race is called (`RaceCallLine.Drama`):

- **Settled**, to halfway: brisk and exact. The front of the field is run through in one breath,
  with margins ("A leads by a length, B is second, C third, then D and E").
- **Building**, from halfway: who is closing, whose lead is shrinking, who is launching a bid.
- **Driving**, from the top of the stretch: short urgent lines, names said twice, a furlong
  call, only the goats that can still win. No roasts and nothing about the back of the field.
  A line may be said again after seven seconds, as a caller does.
- **Climax**, the finish: the winner by name and number, and how it was won (in a thriller,
  wire to wire, from the back of the pack, on the line, in a runaway).

The delivery is one long climb on top of the Energy setting. Every line carries an `excitement`
from 0 at the off to 1 on the line (gentle to halfway, steeper to the top of the stretch, steepest
from there home), and everything follows it: the TV plays each recording faster (about a third
faster by the end than at the start, at the same pitch) and louder (from 55% of the set volume to
all of it), the script allows less time per line and less breath between lines, so more of them
come, and the crowd swells through the stretch. For ElevenLabs the build is asked for in five
steps (lower stability, more style at each), the stretch and the finish are sent as `[shouting]`
(at Lively only the finish), and the last step is sent in capitals. A recording is kept per step,
so recurring lines are still paid for once. The finish is the loudest line but not the quickest:
the winner's name is given room. The Apple TV's own voice rises in rate and pitch the same way.
`-printCall` lists each line with its excitement, speed and volume. From halfway on the caller also
carries **spares** (`RaceCallScript.spares`): short lines that are true for a stretch of the race
(who is in front, who is with them, or just the roar of it), with a hotter set for the last half
of the stretch. Whenever nothing is due and nobody is talking, `RaceAudio.tick` says one that
fits before the next line; the silence it waits for first shrinks from most of a second at
halfway to nothing on the line (`RaceAudio.quiet`), so the stretch is called nonstop. A recording comes back with about a
quarter of a second of silence after its last word; that is measured (`VoiceTrim`) and not waited
for, so a line follows the last word of the one before: a short breath apart early in the race
and none at all at the finish (`RaceAudio.breath`). Late in the race a line about the race itself
(a new leader, the stretch) may also be called a little ahead of its moment
(`RaceAudio.anticipation`), so the caller never stands waiting for it. The top of
the build is pushed harder too: capitals from the fourth of the five steps, the loosest and most
worked-up voice settings on the last, volume on a steeper curve, and the crowd at its loudest in
the last furlong. A caller drops on the last word of
a phrase ("...is off with the lead"), so what is sent to be spoken ends each phrase with a full
stop (`RaceCallScript.cadence`) while the caption keeps its exclamation marks; only the finish is
left as a shout. It is written in that tradition; it copies no caller's own
lines, and the voice is whichever announcer voice the venue picks, never an imitation of a real
person.

At run time `RaceAudio.tick` keeps it tight whatever the voice's real speed: running-order and
roast lines start up to two seconds early if the caller is free, and are skipped if they would
run into a line about something happening (a new leader, the stretch, the finish). A two-minute
race is about 40 lines and 1,600 characters; lines with one name in them recur from race to race
and are only voiced once.

House setting `call` (`RaceCallSettings`): who calls (`off`, `builtIn` = the Apple TV's speech,
`service` = ElevenLabs), the sounds on or off, volume, and which of the account's voices.

- **Sounds** are WAV files in `GoatRaces/Sounds`. The bugle call is a real recording of "First
  Call"; the bell, hooves, crowd and roar were generated by ElevenLabs sound effects. Sources and how to
  remake them: `Tools/audio/SOURCES.md`, `Tools/audio/make_sounds.py`. The countdown waits so the
  bugle call ends as the race starts.
- **ElevenLabs**: lines are requested when the race screen opens, the first words and the finish
  first, two at a time (`POST /v1/text-to-speech/{voice}`, model `eleven_v4_turbo`, falling back to
  `eleven_flash_v2_5`). A line that is not back in time is shown but not spoken. Each line is kept
  in the caches folder under a hash of voice and text, so it is paid for once; names and roast
  lines repeat from race to race, so most of a call is already on the TV after a few nights. The
  two-goat lines (half, stretch, a close finish) are the ones that are usually new.
- **Energy** (`call.energy`: lively, hyped, flat out; hyped is the default) is how fast and how
  worked up the call is. ElevenLabs is asked for its top speed (1.2) and an `[excited]` delivery
  (`[shouting]` for the off, stretch and finish at flat out; only the v4 models are sent these
  directions), with low stability and high style. The TV then plays each recording up to 1.2 times
  faster again at the same pitch, and the script is planned for the quicker pace, so more lines
  fit and the pauses are shorter. A recording is kept per voice, energy and line, so changing the
  energy voices the lines afresh.
- **The voice matters most.** ElevenLabs' standard voices are mostly narrators and sound slow
  calling a race whatever the settings. Back Office > Race caller and sound > Find an announcer
  voice searches its public voice library (`GET /v1/shared-voices`, "sports announcer" to begin
  with), plays a voice's own sample, and adds the chosen one to the account
  (`POST /v1/voices/add/{owner}/{voice}`). `ElevenLabs.callerScore` puts announcers first and
  calm narrators last, there and in the account's own list.
- **The key** is typed on the TV (Back Office > The show > Race caller and sound) and kept in the
  keychain. It is not in `RaceSettings`, the profile file or anything the web server sends; the
  staff page only learns whether one is set.
- With no key the race still has its captions and sounds. Goat names and the cast's lines are
  sent to ElevenLabs to be spoken.

Checked against the live service from the simulator: lines are voiced, the hyped delivery is
accepted by `eleven_v4_turbo`, and the library search returns announcer voices. Adding a library
voice to the account has not been tried.
Debug: `-printCall` prints a race's script to the console; `-settingsCaller` opens the page,
`-callSample` says the sample line there and prints how it went, `-settingsVoices` opens the
voice search (`-settingsVoicesDemo` with made-up voices).

## The cast a fresh install starts with

Six characters every bar has, nobody real: Rookie (picked on three times as often), Big Boss,
Surfer Dude, Her Ladyship, Brainiac and Cat Lady, with their goat names, taglines and lines
(`GoatCharacter.seedCast`, `GoatNames`, `RaceCommentary`). The app first shipped with the Boon
Street team as its seed. A TV that still has any of that cast is moved to the new one the first
time this build runs (`SettingsStore`, once, tracked by `settings.seedVersion`); characters the
venue added itself are kept. The Boon Street team's cast and venue are kept as a profile,
`docs/profiles/Boon-Street-Market.goatraces.json`, which the staff page loads with "Load a
profile".

## How many goats

House rule `rules.goats`, 4 to 12, 8 by default (Back Office > House rules, and the staff page).
The die has a side for each goat, so every number has the same chance whatever the field. The
lineup, the course's lanes, the phones' picks and the caller all follow the count. Lanes nine to
twelve have their own colours. Above eight the start screen shows the field in two rows, the
running order takes a third row, and each camera moves towards the near side so the nearest lanes
stay clear of the panels. Changing the count while the start screen is up deals a new field; a
pick on a number that is no longer running is dropped.

## Showing the dice

House setting `showDice` (off by default; Back Office > The show, and the staff page). When on,
the race screen shows the roll being run under the title: a die in the colour of the
goat whose number came up, the roll's count, that goat's name, and the five rolls before it.
`RaceTimeline.roll(at:)` says which roll that is: rolls are spread evenly over the race, and a
roll is up while its goat covers that furlong. The winner's roll stays up at the finish.

## App icon and TestFlight

The icon and Top Shelf images in `Assets.xcassets/App Icon & Top Shelf Image.brandassets` are
generated, not drawn by hand:

    /Applications/Blender.app/Contents/MacOS/Blender -b --python Tools/blender/render_icon_goat.py -- "$PWD/Tools/icons/art"
    python3 Tools/icons/make_icons.py            # add --no-logo to leave the venue's logo off

The first renders the game's goat (four blanket colours, two strides) with a clear background;
the second lays out the three icon layers (back: night and turf, middle: goat, front: title and
logo) and the two Top Shelf banners, and writes each image set's Contents.json. Needs Pillow.

To upload: an explicit App ID matching `PRODUCT_BUNDLE_IDENTIFIER`, no capabilities; a tvOS app
record in App Store Connect; then Product > Archive with a Release build. From the command line,
while the team has no Apple TV registered (so no development profile can be made), archive
unsigned and let the export sign for distribution. Raise `CURRENT_PROJECT_VERSION` for each upload.

    xcodebuild -project GoatRaces.xcodeproj -scheme GoatRaces -configuration Release \
      -destination "generic/platform=tvOS" -archivePath build/GoatRaces.xcarchive \
      CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" archive
    xcodebuild -exportArchive -archivePath build/GoatRaces.xcarchive -exportPath build/export \
      -exportOptionsPlist ExportOptions.plist -allowProvisioningUpdates
    # ExportOptions.plist: method app-store-connect, destination upload, teamID, signingStyle automatic
 The bundle identifier
cannot change after the first upload. `ITSAppUsesNonExemptEncryption` is NO (the app has no
encryption of its own). External testers go through Beta App Review, which will want a privacy
policy link and the App Privacy answers for the names, emails and phone numbers guests give.

## Guest sign-ups

House rule `rules.signup`: `required` (how a fresh install starts: no pick until the phone has
signed up), `optional` (asked, with a way to skip) or `off`. Paper-ticket venues never ask.

The guests' page shows a form before the goats: first name (optional), email, mobile number, and
under each of those an unticked box with the words the guest is agreeing to. A guest gives at
least one way to reach them and must tick the box for each one they give; an email or number
whose box is not ticked is refused, not stored. The wording is the app's own
(`GuestList.emailConsent` / `textConsent`, with the venue's name) and is saved with the record
together with the time, so the list says exactly what each person agreed to. The same email or
number signing up again is one row. A guest can take their details back from the foot of the page
("Remove my details"), which deletes the row.

    POST /api/signup         { "name", "email", "phone", "emailOK", "textOK" }   (X-Player; no access code)
    POST /api/signup/forget

Staff (/office, "Guest sign-ups"): the rule, how many are on the list, the latest forty with a
Remove button, "Download the list" (CSV: name, email, mobile, when each was agreed to, the
wording), "Delete every sign-up", and a link to the venue's privacy policy (`venue.privacyLink`,
http/https only) that is shown under the form. The list is `Application Support/contacts.json` on
the Apple TV. It is not part of the profile file and is not touched by "Set up for a different
venue". Values in the CSV that a spreadsheet would run as a formula are made plain text.

Limits worth knowing before real guests use it:
- The pages are plain HTTP on the bar's Wi-Fi, so what a guest types crosses that network
  unencrypted, and the list is protected only by the six-digit access code. Encrypting it needs
  the hosted service (or a certificate the phones trust), which is not built.
- The app only collects. It sends nothing, and it does not handle STOP replies or unsubscribes:
  that is the job of whatever email and text service the list is loaded into.
- The consent wording is a reasonable starting point, not legal advice. Marketing texts in the US
  fall under the TCPA and carrier registration (10DLC), email under CAN-SPAM; whoever sends the
  messages should check the wording, the privacy policy and whether making sign-up a condition of
  playing suits the promotion. `optional` and `off` are there if it does not.
- Ten-digit numbers are taken as US/Canada; others need the country code typed with a +.
- No age check. Up to 20,000 sign-ups; thirty a minute from one network address.

## Venues and house rules

Everything that makes the app one particular place is data in `RaceSettings`, edited in the Back
Office (TV or /office) and saved with the rest. Boon Street Market is only the default.

`venue` — name, the line under it, what the game is called, two colours (#RRGGBB; six presets, or
any pair from the phone page), the logo, the tone, and what stands on the course.
- Logo: the one shipped in the app (offered to Boon Street Market only), a sign board drawn from
  the venue's name, or an image uploaded from /office (shrunk in the browser, then redrawn as a
  512-pixel PNG in Application Support/venue-logo.png). It is on every screen, on the finish
  building and banners in the 3D scene, and on the guests' page (`GET /logo.png`).
- Tone: "Keep it clean" leaves out names, taglines and lines with swearing or drinking jokes
  (word list in `Venue.Tone`). It only filters what is drawn for a race; nothing staff typed is
  deleted, and there is always a plain line to fall back on (`GoatCharacter.plainSpoken`).
- Scenery (`Scenery.swift`): the course has eight spots (the point by the start, over the
  water, five street lots, the finish) and twelve kinds of building (market hall, tavern, dive
  bar, beach bar on stilts, brewery, clam shack, pizza parlour, ice cream stand, bowling alley,
  stone towers and arch, lighthouse, cottage). `venue.buildings` says which kind stands on a
  spot when it is not the spot's usual one, `hiddenPlaces` which spots are empty, and
  `venue.signs` what each sign says. Nothing is tied to Narragansett: its landmarks are only what
  the spots start with, and the local names are only the lettering Boon Street starts with (each
  spot's `seed`). A different kind on a spot says what it is ("THE BREWERY") until the venue
  types its own. Two limits: the market hall fits only the square at the finish, and the towers
  only a street lot (the arch spans the road). Anything over the water but the beach bar stands
  on a deck on pilings. Any building at the finish other than the market hall carries the venue's
  name on its sign instead of the logo. Spot ids ("Iggys", "CharlieOs", …) are historical and
  stay, so saved settings keep working.

`rules` — who can pick (anyone who scans / scan plus a code staff hand out / paper tickets only),
who gets the prize (everyone on the winner, or N phones drawn from them), how long a coupon lasts
(12 hours to 30 days), how long a race runs (`raceSeconds`: about 30 s, 45 s, 2 min or 3 min; 0 is
the standard 60 to 90 s; the API takes any value from 20 to 300), and whether races start on a
timer (the Ready screen and the guests' page count down; Start still works; a race never starts
while the Back Office is open on the TV). The length only changes how fast the same race is
shown: the dice decide it either way, and it lands within a fifth of the length asked for.

"Set up for a different venue" (`RaceSettings.newVenue(named:)`) gives a clean slate: no cast (the
lanes are filled by generic goats until the venue adds its own people), generic signs, a
lettered logo, clean tone. "Download the profile" on /office saves the whole of `RaceSettings` as
JSON; "Load a profile" (or `PUT /api/settings`) puts one onto another Apple TV. An uploaded logo
is not in that file.

Not built yet: more than one backdrop (every building can be swapped, but the setting is still a
beach with a seawall and a street behind it), several TVs showing the same race, redeeming through a till, a nightly cap on prizes, and the
hosted service that would let guests play off the Wi-Fi and owners manage several places at once.
Whether a fresh install should open on a set-up screen instead of as Boon Street is undecided.

Debug: `-settingsVenue` opens the Back Office on the Venue page.

## Camera

The race cuts between five shots (`Shot` in `RaceSceneController`): wide (the original
three-quarter view), trackside, chase, overhead and a close-up of the leader, on the fixed
rotation in `shotRotation` (51 seconds a cycle, wide in between the others). Changes are cuts, not
moves. The last stretch is always the wide shot, so the finish and the market are framed the same
way every race. All shots stay on the beach side or above the course, the side the scenery was
built to be seen from. Debug: `-raceShot <wide|trackside|chase|overhead|leader>` holds one shot.


## Next race card and remote start

The first card on the staff page (/office) is "Next race": goats, length, time to pick, prize,
jokes on or off, dice on or off (all ordinary settings), how many picks are in and how long is
left, **Fix this race for**, and one button that does the next thing: **Call to the post**, then
**Start the race now**, then (from the Winner screen) **Call the next race to the post**.

- The button's presses are requests left in `PickRoom` (`ask`, `takeAsk`); `AppCoordinator.tick`
  acts on them within a second. The tick does not run while the Back Office is open on the TV, so
  a request older than `PickRoom.askLapses` (6 s) is dropped instead of being sprung later, and the
  page says to close the Back Office.
- A fix (`PickRoom.fixedWinner`) is on a goat by name and lasts one race. Like a standing rig it
  covers the numbers until the off and deals them then, so a pick is never on the fixed goat on
  purpose. The guest API never mentions it; `/api/race` (staff only) does. The race is recorded
  in the history with a rig note.

## A race from the logo to the line

    logo screen          AppCoordinator.idle / PickRoom.idle   nothing to pick; phones say "Next race soon"
      | a click on the remote, or Start on the staff page      (callToPost)
    start screen         .ready / .open                        bugle, the caller's welcome and "two minutes to post",
      |                                                        the code to scan, the clock (room.startsAt)
      | the clock runs out, Start on the TV, or Start again on the staff page   (startRace)
    race screen          .racing                               a second bugle call ("Assembly", `RaceAudio.assembly`), then
      |                                                        in the gate: one to watch, "they're in the gate",
      |                                                        3-2-1, the bell, and they are off
    winner screen        .winner / .finished                   then back to the logo by itself

- The clock is the house rule `rules.pickMinutes` (2 by default; 0 is no clock, staff start it).
  A house with `rules.raceEveryMinutes` set never shows the logo: the next race is called as soon
  as the last one is over, and that gap is the clock (`HouseRules.minutesToPost`).
- The call to the post is sounded by the start screen (`ReadyView.onPost`, once per round):
  `RaceAudio.callToPost` plays the bugle and then says `RaceCallScript.post`, two lines that name
  no goat, so the voice service records them once per venue, prize and clock.
- The race is still decided only at the off, after picks close. The lines said in the gate
  (`RaceCallScript.intro`) cover the moment the race's first recordings are being fetched.
- The bell (`RaceAudio.off`) plays at full volume on the caller's "And they're off".
- The crowd is in before the bell (`RaceAudio.gather`, when the race screen opens), goes up for
  the break and never drops below that gate level again (`RaceAudio.crowd`).
- The logo and start screens show the logo and the event's name only; the venue's tagline
  ("kind of place, town") is for the page guests pick from.

## Admin and bartender

Two six-digit codes, both shown on the TV (Back Office > Change settings from a phone), each
with its own QR code. Which one a phone sends as `X-Access-Code` decides what it may do
(`SettingsAPI.refuse(_:bartender:)`):

- **Admin** (`SettingsStore.accessCode`): every call.
- **Bartender** (`SettingsStore.staffCode`): `/api/race`, `/api/coupons`, `/api/coupons/redeem` and
  `/api/night` only; anything else is 403. `/api/night` is the next race's settings and nothing
  more (goats, length, time to pick, prize, jokes, dice): GET lists the choices, PATCH takes only
  values that are on those lists, so a bartender picks a saved prize and cannot type one.

The staff page (/office) asks `/api/night` who it is talking to and shows a bartender only the
Next race card and the coupons (`body.bartender`); the server enforces it either way. Signing
out reloads the page, so nothing an admin was shown is left in it. The TV's own Back Office is
not locked: the remote is the admin's.

## Winner by the picks

`RaceSettings.byPicks` (`PickFix`: none, fewest, most, middle) decides the winner from the pick
counts at the off (`Rigging.winner(by:picks:using:)`, called in `AppCoordinator.startRace`
after picks close). Only numbers somebody picked are ranked; ties and the two middles of an
even field are split by chance; no picks means dice. Order of precedence: a goat fixed for one
race, then the picks, then the odds on characters, then dice. Unlike a rig on a character this
follows the number, so nothing is covered or redealt for it; instead guests' `backers` counts
are withheld (`/api/game`) while it is on. Staff see counts per goat on `/api/race`. It is one
of the night settings (`/api/night`), so the bartender code can change it.

## The bartender's tabs, and scanning a coupon

With the bartender code the staff page is two tabs (`body.bartender.tab-winners` /
`.tab-settings`): **Winners** (coupons to redeem, the scan button) and **Settings** (the Next
race card). The admin page is not tabbed and has the same scan button.

A winner's coupon on the guest page shows a QR code (`GET /coupon/<code>.png`, made for any code
of the right shape, so it is no oracle for which coupons exist). It says
`HTTP://<HOST>/R/<CODE>`, in capitals so CoreImage packs it as a 25-module code. Two ways to use it:

- **Scan a winner's code** on the staff page: a file input with `capture`, so the phone takes a
  photo; `GoatQR.read` (`QRReaderScript.swift`, put into the page where the template says
  `/*QR-READER*/`) finds the code in it and the page redeems the coupon. This is a photo and
  our own reader because a page on plain HTTP gets neither `getUserMedia` nor `BarcodeDetector`.
  `Tools/qr` checks the reader on made-up photographs; the app's tests run it in JavaScriptCore
  on the codes the app serves. It has not been tried with a real phone camera.
- The phone's own camera app: the link opens `/r/<code>`, which serves the staff page; the page
  shows that coupon with a Redeem button (it does not redeem just by being opened).

## Tight race

`RaceSettings.tightRace` (a night setting). `Rigging.race(tight:)` rolls up to
`Rigging.tightField` real dice races (all won by the chosen goat, if one is chosen) and runs the
one `Rigging.closeness` scores highest: the winner's margin at the wire as `RaceTimeline` draws
it, how level it was late on, and how many others are within a furlong. With no goat chosen the
winner is still uniform, because the score does not care which goat it is. The history note is
"tight race", or the rig's own note with "; tight race" added.

## Who can play, and what they pick

`HouseRules.Entry` has a fourth way in, `.either`: sign up (free) or type the entry code. Sign-up
is then always asked (`signupOnPhones`), and `/api/pick` lets a phone in if it has signed up or
sends the code. The Next race card (`/api/night`: `entry`, `entryCode`, `newEntryCode`) lets a
bartender switch the way in and make a new code.

`RaceSettings.PickKind` (`win`, `exacta`, `trifecta`, `superfecta`) is a night setting
(`pickKind`); `lesserPrizes` is what getting only the winner, the first two or the first three
right wins. `PickRoom.orders` holds each phone's goats in order (`picks` is still the first, so
"winner by the picks" and the pick counts are unchanged); `/api/pick` takes `numbers` and wants
exactly as many as the kind asks. The kind and lesser prizes are fixed at the off
(`PickRoom.close`). `settle(placings:)` pays each phone for as many as it has right counting from
the winner: one coupon, for its best level, with `Coupon.call` ("Trifecta 3-5-1"). "Who gets the
prize" (a draw) applies to each level separately.

The order of finish is `RaceResult.placings()`: the winner, then the rest by how far they had got
when the winner crossed, which is what the screen shows. It is not `finishOrder` (the dice go on
rolling after the race ends on screen). `RaceView` uses the same function for its final order.
Not built: a guest choosing their own kind of bet, boxed bets, the caller naming the exacta.

## Seed names

The seed names and taglines are racehorse names and form-guide notes (`GoatNames`), each
character's pool leaning its way. The old joke names are in `GoatNames.retiredNames` /
`retiredTaglines`; `GoatNames.refresh` swaps them out once on a TV that still has them
(`settings.seedVersion` 3) and keeps anything staff typed. With jokes on, a seed character's goat
is called by the name it runs under (`RaceCommentary.who`); a venue's own character by name.

## A public address, for guests on another network

At the first venue the Apple TVs sit on their own modem and router, so guests' phones can never
reach port 4628. Rather than open that network, the Apple TV connects *out*: `RelayLink` keeps one
WebSocket open to a relay on the internet (`relay/`, a Cloudflare Worker with one Durable Object
per hostname), and the QR code carries the relay's address. A phone's request goes to the relay,
down the socket as a JSON frame (`RelayExchange`), is answered by the same `SettingsAPI` as a
local request, and goes back up. The relay decides nothing and stores nothing but a fingerprint
(SHA-256) of the key of the Apple TV that owns each hostname.

- **One hostname is one venue.** The pages use absolute paths, so a venue is a hostname, not a
  path. On workers.dev that is the Worker's one address; more venues are more hostnames, each a
  custom hostname on the `contractorhub.app` zone that the venue points a CNAME at (`relay/README.md`).
- **Pairing.** The Apple TV makes a random key once (`RelayKey`, keychain). The first key to
  reach a hostname owns it; any other is refused (403). `CLAIM_GENERATION` in `wrangler.jsonc`
  releases every hostname when raised, for a replaced Apple TV.
- **Device setting, not venue profile.** `SettingsStore.relayAddress` and `outsideStaff` live in
  user defaults beside the access codes. Launching with `-relay.address <host>` overrides the
  address for that launch only (the argument domain), which is how the simulator is pointed at
  `node relay/test/standin.mjs`.
- **Outside callers.** `SettingsAPI.respond(…, relayed: true)` marks a request as from outside:
  - *One pick per address* is not applied: the relay sees one address for a whole bar.
  - *Staff codes* get their own, harder limiter (6 per address, 10 in all, per 20 minutes: 30
    guesses an hour at a six-digit code). So that one prankster cannot lock the bartender out, a
    right code typed from outside is answered with an `X-Staff-Pass` header: an HMAC of the role
    and the current code under a key kept on the Apple TV. The staff page sends the pass from
    then on; passes skip the limiter, only work from outside, and die when the code is changed.
  - *How far the staff side opens* is `OutsideStaff`: `.bartender` (default: either code runs the
    night, nothing else answers), `.everything`, `.nobody`.
  - A coupon's QR code says `HTTPS://<public host>/R/<code>`.
- **Keep-alive.** The TV sends "ping" every 20 s; the Durable Object answers "pong" by
  auto-response without waking. No word for 50 s and the TV reconnects (1, 2, 4 … 30 s apart).
- **Relay limits.** Bodies over 512 KB are refused at the relay; 96 requests in the air per venue;
  a phone waits at most 8 s for the TV. Only `x-player`, `x-access-code` and `content-type` go
  down; only the page-security headers, `Content-Disposition`, `Cache-Control`, `Retry-After` and
  `X-Staff-Pass` come back. Logging is off: request logs would hold addresses and codes.
- **Cost shape.** A visible guest page asks every 2 s, so a busy night is a few hundred thousand
  requests: over the Workers free plan's daily allowance, comfortably inside the paid plan's.
- **Checks.** `node relay/test/check.mjs` runs the Worker's source against a stand-in for the
  runtime (no dependencies). `PublicAddressTests` covers the app's side.

Not done: setting the address from the staff web page (it is typed on the TV), a live camera
scanner for coupons now that the page can be HTTPS, and per-venue provisioning.

## Redeeming on the guest's own phone

A bartender does not always have a phone free to scan with. So each live coupon on the guest's
page now carries a **Redeem now** button, for the winner to tap at the bar with the bartender
watching.

- **Two steps, and a warning at each.** Beside the button: "Don't tap Redeem now until your
  bartender asks you to. Once it's redeemed, the coupon is gone." Tapping it opens a box over the
  page (`#redeem`, outside the part that is redrawn every two seconds): the prize, "Only do this
  at the bar, with your bartender watching", that it can't be undone, and two buttons. The safe
  one ("Not yet, keep my coupon") is the filled one; "Redeem now" is outlined and is disabled for
  the first 1.2 seconds, so a double tap on the coupon cannot land on it.
- **Only its own phone.** `POST /api/coupon/redeem` takes the coupon's code and the phone's id
  (`X-Player`); `PickRoom.redeem(code:player:)` treats another phone's code as one that does not
  exist (404). No staff code is involved, so it works the same through the public address.
- **What the bartender sees.** The coupon turns grey and says "Redeemed" with the time
  (`redeemedAt` in the phone's view), and it leaves the staff list. The time is there so that a
  coupon redeemed an hour ago cannot pass for one redeemed just now.
- **No undo, on purpose.** An undo on the guest's phone would let a coupon be shown as redeemed
  and then taken back. A mistaken tap is the manager's call.
- If the box is open when staff scan the coupon, or it runs out, the box closes by itself.

Not built: a house rule to switch the button off for venues that only want staff to redeem.

## QR start screen

When a QR code is available, the headline invites guests to scan now and pick a goat in the
next race. Scanning is step 1 in all entry modes with a QR code. Local links show the network
as an unnumbered note. Public links omit it. Without a QR code the event name stays in place.

## Comeback finish

The admin web page alone offers this option under The show. Older settings default to off.
The 3D scene reads it once at race start. RaceTimeline eases the eventual winner back to at
least two lengths behind the leading rival, then releases it over the last 12% of race time
(up to ten seconds). The caller and leaderboard use the same positions. Rolls, finish
distances, official placings and prizes are unchanged. The guest and bartender responses
omit the preference.
