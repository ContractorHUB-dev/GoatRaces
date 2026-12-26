import AVFoundation
import JavaScriptCore
import Foundation
import UIKit
import Testing
@testable import GoatRaces

struct RaceEngineTests {

    @Test func determinismWithSameSeed() {
        var a = SeededRNG(seed: 42)
        var b = SeededRNG(seed: 42)
        let engine = RaceEngine(config: .standard)

        let first = engine.simulate(rng: &a)
        let second = engine.simulate(rng: &b)

        #expect(first.finishOrder == second.finishOrder)
        #expect(first.rolls.map(\.face) == second.rolls.map(\.face))
        #expect(first.rolls.map(\.positionsAfter) == second.rolls.map(\.positionsAfter))
    }

    @Test func differentSeedsProduceDifferentRaces() {
        var a = SeededRNG(seed: 1)
        var b = SeededRNG(seed: 2)
        let engine = RaceEngine(config: .standard)

        let first = engine.simulate(rng: &a).rolls.map(\.face)
        let second = engine.simulate(rng: &b).rolls.map(\.face)

        #expect(first != second)
    }

    @Test func everyGoatFinishes() {
        var rng = SeededRNG(seed: 7)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        #expect(result.finishOrder.count == 8)
        #expect(Set(result.finishOrder).count == 8)
        #expect(Set(result.finishOrder) == Set(0..<8))
    }

    @Test func winnerMatchesFinishOrder() {
        var rng = SeededRNG(seed: 123)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        #expect(result.winnerIndex == result.finishOrder[0])
        #expect(result.winnerNumber == result.finishOrder[0] + 1)
    }

    @Test func positionsNeverExceedFurlongs() {
        var rng = SeededRNG(seed: 99)
        let config = RaceConfig.standard
        let result = RaceEngine(config: config).simulate(rng: &rng)

        for event in result.rolls {
            for pos in event.positionsAfter {
                #expect(pos <= config.furlongs)
            }
        }
    }

    @Test func facesAreWithinRange() {
        var rng = SeededRNG(seed: 5)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        for event in result.rolls {
            #expect((1...8).contains(event.face))
        }
    }

    @Test func finisherMarkersMatchFinishOrder() {
        var rng = SeededRNG(seed: 2026)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        let markedFinishers = result.rolls.compactMap(\.finisherThisRoll)
        #expect(markedFinishers == result.finishOrder)
    }

    @Test func finalPositionsAreFurlongsForAllGoats() {
        var rng = SeededRNG(seed: 314)
        let config = RaceConfig.standard
        let result = RaceEngine(config: config).simulate(rng: &rng)

        let final = result.rolls.last!.positionsAfter
        for pos in final {
            #expect(pos == config.furlongs)
        }
    }

    @Test func firstPlaceRollIndexPointsToFirstFinisher() {
        var rng = SeededRNG(seed: 55)
        let result = RaceEngine(config: .standard).simulate(rng: &rng)

        let firstRoll = result.rolls[result.firstPlaceRollIndex]
        #expect(firstRoll.finisherThisRoll == result.winnerIndex)
    }

    @Test func smallConfigFinishesFast() {
        var rng = SeededRNG(seed: 1)
        let tiny = RaceConfig(goatCount: 3, furlongs: 2, rollIntervalSeconds: 0.1)
        let result = RaceEngine(config: tiny).simulate(rng: &rng)

        #expect(result.finishOrder.count == 3)
        #expect(Set(result.finishOrder) == Set(0..<3))
    }
}

/// The finish must match the dice even when the presentation changes.
struct RaceTimelineTests {

    private func timelines() -> [(RaceResult, RaceTimeline)] {
        (1...40).map { seed in
            var rng = SeededRNG(seed: UInt64(seed) &* 7919)
            let result = RaceEngine(config: .standard).simulate(rng: &rng)
            return (result, RaceTimeline(result: result, courseLength: 240))
        }
    }

    @Test func comebackTrailsLateAndPreservesTheEntireFinish() {
        for count in [4, 8, 12] {
            for seed in 1...12 {
                var rng = SeededRNG(seed: UInt64(seed))
                let config = RaceConfig(goatCount: count)
                let result = RaceEngine(config: config).simulate(rng: &rng)
                for seconds in [20, 0, 300] {
                    let plain = RaceTimeline(result: result, courseLength: 240, seconds: seconds)
                    let show = RaceTimeline(result: result, courseLength: 240, seconds: seconds, comebackFinish: true)
                    let winner = result.winnerIndex
                    let late = show.distances(at: show.duration * 0.85)
                    let lead = late.max() ?? 0
                    #expect(lead - late[winner] >= 3.999)
                    #expect(show.duration == plain.duration)
                    #expect(show.standings() == plain.standings())
                    #expect(show.distances(at: show.duration) == plain.distances(at: plain.duration))
                    var previous = 0.0
                    for tick in 1..<200 {
                        let time = show.duration * Double(tick) / 200
                        let distance = show.distance(of: winner, at: time)
                        #expect(distance >= previous && distance < 240)
                        previous = distance
                    }
                }
            }
        }
    }

    @Test func raceLastsBetweenSixtyAndNinetySeconds() {
        for (_, timeline) in timelines() {
            #expect(timeline.duration >= 60)
            #expect(timeline.duration <= 90)
        }
    }

    @Test func winnerIsExactlyOnTheLineAtTheFinishAndAloneThere() {
        for (result, timeline) in timelines() {
            let atFinish = timeline.distances(at: timeline.duration)
            #expect(abs(atFinish[result.winnerIndex] - 240) < 1e-6)
            for goat in atFinish.indices where goat != result.winnerIndex {
                #expect(atFinish[goat] < 240)
            }
        }
    }

    @Test func nobodyCrossesEarlyAndNobodyRunsBackwards() {
        for (_, timeline) in timelines() {
            var previous = timeline.distances(at: 0)
            #expect(previous.allSatisfy { $0 == 0 })
            var time = 0.05
            while time < timeline.duration + 6 {
                let now = timeline.distances(at: time)
                for goat in now.indices {
                    #expect(now[goat] >= previous[goat] - 1e-9)
                    if time < timeline.duration { #expect(now[goat] < 240) }
                }
                previous = now
                time += 0.05
            }
        }
    }

    @Test func everyGoatKeepsRunningDuringTheRace() {
        // Slowest moment of any goat, once the field is up to speed: still clearly moving forward.
        for (_, timeline) in timelines() {
            var time = 4.0
            while time < timeline.duration - 0.1 {
                let a = timeline.distances(at: time)
                let b = timeline.distances(at: time + 0.1)
                for goat in a.indices {
                    #expect((b[goat] - a[goat]) / 0.1 > 1.0)
                }
                time += 0.5
            }
        }
    }

    @Test func monotoneCurveHitsItsKnotsWithoutOvershoot() {
        let curve = MonotoneCurve([(0, 0), (2, 1), (2.5, 2), (9, 3)])
        #expect(curve.value(at: -1) == 0)
        #expect(abs(curve.value(at: 2) - 1) < 1e-12)
        #expect(abs(curve.value(at: 2.5) - 2) < 1e-12)
        #expect(curve.value(at: 20) == 3)
        var last = 0.0
        var time = 0.0
        while time <= 9 {
            let value = curve.value(at: time)
            #expect(value >= last - 1e-12)
            #expect(value <= 3)
            last = value
            time += 0.01
        }
    }
}

struct GoatLineupTests {

    @Test func lineupHasEightDistinctNamesWithOneFromEveryTeamPool() {
        var rng = SystemRandomNumberGenerator()
        var previous: [Goat] = []
        for _ in 0..<300 {
            let lineup = Goat.lineup(avoiding: previous, using: &rng)
            #expect(lineup.map(\.number) == Array(1...8))
            #expect(Set(lineup.map(\.name)).count == 8)
            for pool in GoatNames.team {
                #expect(lineup.filter { pool.contains($0.name) }.count == 1)
            }
            // Back-to-back races never share a name.
            #expect(Set(lineup.map(\.name)).isDisjoint(with: previous.map(\.name)))
            previous = lineup
        }
    }

    @Test func namesAreUniqueAcrossPoolsAndShortEnoughToDisplay() {
        let all = GoatNames.team.flatMap { $0 } + GoatNames.wildcards
        #expect(Set(all).count == all.count)
        #expect(all.allSatisfy { $0.count <= 21 })
    }
}

struct CastTests {

    @Test func everySeedCharacterHasSomethingToSayAtEveryMoment() {
        for character in RaceSettings().everyone {
            #expect(!character.names.isEmpty)
            #expect(!character.taglines.isEmpty)
            for moment in RaceCommentary.Moment.allCases {
                let lines = character.lines[moment.rawValue] ?? []
                #expect(!lines.isEmpty)
                #expect(lines.allSatisfy { $0.count <= RaceSettings.maxLineLength })
            }
        }
    }

    @Test func theSeedIsAlreadyCleanSoEditingOneThingChangesNothingElse() {
        #expect(RaceSettings().sanitized() == RaceSettings())
    }

    @Test func lineupGivesEveryCastMemberAGoatAndFillsTheRestWithRandoms() {
        var rng = SystemRandomNumberGenerator()
        let settings = RaceSettings()
        let lineup = Goat.lineup(settings: settings, using: &rng)
        for character in settings.cast {
            let goat = lineup.first { character.names.contains($0.name) }
            #expect(goat?.character.id == character.id)
            #expect(goat?.character.costume == character.costume)
        }
        #expect(lineup.filter { $0.character.isRandoms }.count == 8 - settings.cast.count)
        #expect(lineup.allSatisfy { !$0.tagline.isEmpty })
        #expect(Set(lineup.map(\.tagline)).count == lineup.count)
    }

    @Test func commentatorAlwaysHasALineAndPicksOnWhoeverIsSetToBePickedOn() {
        var rng = SystemRandomNumberGenerator()
        let goats = Goat.lineup(using: &rng)
        var commentator = RaceCommentator()
        var order = Array(goats.indices)
        var rookie = 0
        for _ in 0..<40_000 {
            order.shuffle(using: &rng)
            let line = commentator.next(order: order, goats: goats, using: &rng)
            #expect(goats.indices.contains(line.goat))
            #expect(!line.text.isEmpty)
            #expect(!line.text.contains("{"))
            if goats[line.goat].character.isRandoms { #expect(line.text.contains(goats[line.goat].name)) }
            if goats[line.goat].character.id == "rookie" { rookie += 1 }
        }
        // One goat in eight, but with heckle 3 he gets far more than an eighth of the abuse:
        // about 6,000 of the 40,000 against a fair 5,000, and 5,500 is seven standard deviations from either.
        #expect(rookie > 5_500)
    }

    @Test func winLineIsStableForARace() {
        let goat = Goat(number: 3, name: "Dammit Rookie", color: .red, character: GoatCharacter.seedCast[0])
        #expect(RaceCommentary.winLine(for: goat, seed: 42) == RaceCommentary.winLine(for: goat, seed: 42))
        #expect(RaceCommentary.winLine(for: goat, seed: 7).contains("Rookie"))
    }

    @Test func renamingACharacterRenamesThemInTheirOwnLines() {
        var settings = RaceSettings()
        settings.edit("rookie") { $0.name = "Mike" }
        settings = settings.sanitized()
        var rng = SystemRandomNumberGenerator()
        let lineup = Goat.lineup(settings: settings, using: &rng)
        let goat = lineup.first { $0.character.id == "rookie" }!
        for moment in RaceCommentary.Moment.allCases {
            for line in RaceCommentary.lines(for: goat, moment) {
                let spoken = RaceCommentary.fill(line, goat)
                #expect(spoken.contains("Mike"))
                #expect(!spoken.contains("Rookie"))
            }
        }
    }

    @Test func aNewCharacterRunsUnderTheirOwnNameAndBorrowsTheRandomsLines() {
        var settings = RaceSettings()
        settings.cast.append(GoatCharacter(id: "", name: "Big Mike", costume: .crown, gait: .prancing))
        settings = settings.sanitized()
        let added = settings.cast.last!
        #expect(!added.id.isEmpty)
        #expect(settings.cast.count == 7)

        var rng = SystemRandomNumberGenerator()
        for _ in 0..<30 {
            let lineup = Goat.lineup(settings: settings, using: &rng)
            let goat = lineup.first { $0.character.id == added.id }
            #expect(goat?.name == "Big Mike")
            #expect(lineup.filter { $0.character.isRandoms }.count == 1)
            guard let goat else { continue }
            for moment in RaceCommentary.Moment.allCases {
                let lines = RaceCommentary.lines(for: goat, moment)
                #expect(!lines.isEmpty)
                #expect(lines.allSatisfy { RaceCommentary.fill($0, goat).contains("Big Mike") })
            }
        }
    }

    @Test func anyCastSizeStillFieldsEightDistinctGoats() {
        var rng = SystemRandomNumberGenerator()
        // Nobody at all: eight randoms.
        var empty = RaceSettings()
        empty.cast = []
        #expect(Goat.lineup(settings: empty, using: &rng).allSatisfy { $0.character.isRandoms })

        // Twelve characters, most with no goat names, and the randoms' names all deleted.
        var crowd = RaceSettings()
        crowd.cast += (1...6).map { GoatCharacter(id: "", name: "Extra \($0)") }
        crowd.randoms.names = []
        crowd = crowd.sanitized()
        #expect(crowd.cast.count == 12)
        #expect(Set(crowd.cast.map(\.id)).count == 12)
        var seen: Set<String> = []
        for _ in 0..<200 {
            let lineup = Goat.lineup(settings: crowd, using: &rng)
            #expect(lineup.map(\.number) == Array(1...8))
            #expect(Set(lineup.map(\.name)).count == 8)
            #expect(Set(lineup.map(\.character.id)).count == 8)
            seen.formUnion(lineup.map(\.character.id))
        }
        #expect(seen.count == 12)   // everyone gets a turn

        // A tiny cast with too few random names borrows the seed's.
        var tiny = RaceSettings()
        tiny.cast = [GoatCharacter(id: "solo", name: "Solo")]
        tiny.randoms.names = ["Only One"]
        let lineup = Goat.lineup(settings: tiny.sanitized(), using: &rng)
        #expect(Set(lineup.map(\.name)).count == 8)
    }
}

struct RaceSettingsTests {

    @Test func nothingSavedMeansTheSeedCast() throws {
        let loaded = try JSONDecoder().decode(RaceSettings.self, from: Data("{}".utf8))
        #expect(loaded == RaceSettings())
        #expect(loaded.cast.map(\.id) == ["rookie", "boss", "surfer", "ladyship", "brainiac", "catlady"])
    }

    @Test func aCharacterCanBePostedWithOnlyAName() throws {
        let loaded = try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"cast":[{"name":"Mike"}]}"#.utf8)).sanitized()
        #expect(loaded.cast.count == 1)
        #expect(loaded.cast[0].name == "Mike")
        #expect(!loaded.cast[0].id.isEmpty)
        #expect(loaded.cast[0].odds == .fair)
        #expect(loaded.randoms == GoatCharacter.seedRandoms)
    }

    @Test func sanitizingKeepsOnlyWhatTheAppCanShow() {
        var raw = RaceSettings()
        raw.cast = [
            GoatCharacter(id: "Mike!!", name: "  Big\nMike  ",
                          names: ["  Mike  Got\nLost  ", "", "Mike Got Lost", String(repeating: "x", count: 60)],
                          taglines: ["Fine", "Fine", String(repeating: "t", count: 90)],
                          lines: ["idle": ["{who} is here.", "{who} is here.", String(repeating: "l", count: 300)], "bogus": ["nope"]],
                          heckle: 99),
            GoatCharacter(id: "mike", name: "", names: ["Mike Got Lost", "Second Mike"]),
            GoatCharacter(id: "randoms", name: "Impostor"),
        ]
        raw.cast += (0..<30).map { GoatCharacter(id: "", name: "Filler \($0)") }
        raw.randoms.id = "something-else"
        raw.randoms.name = "Renamed"
        raw.hiddenPlaces = ["Iggys", "Atlantis"]
        raw.prize = "  Free\tshots   for everyone, all night long, forever  "

        let clean = raw.sanitized()
        #expect(clean.cast.count == RaceSettings.maxCast)
        #expect(Set(clean.cast.map(\.id)).count == clean.cast.count)
        #expect(!clean.cast.contains { $0.id == GoatCharacter.randomsID })

        let mike = clean.cast[0]
        #expect(mike.id == "mike")
        #expect(mike.name == "Big Mike")
        #expect(mike.names == ["Mike Got Lost", String(repeating: "x", count: 21)])
        #expect(mike.taglines == ["Fine", String(repeating: "t", count: RaceSettings.maxTaglineLength)])
        #expect(mike.lines == ["idle": ["{who} is here.", String(repeating: "l", count: RaceSettings.maxLineLength)]])
        #expect(mike.heckle == 5)

        #expect(clean.cast[1].id == "mike-2")
        #expect(clean.cast[1].name == "New goat")
        #expect(clean.cast[1].names == ["Second Mike"])   // a goat name belongs to one character

        #expect(clean.randoms.id == GoatCharacter.randomsID)
        #expect(clean.randoms.name == GoatCharacter.seedRandoms.name)
        #expect(clean.hiddenPlaces == ["Iggys"])
        #expect(clean.prize.hasPrefix("Free shots for everyone"))
        #expect(clean.prize.count <= RaceSettings.maxPrizeLength)
        #expect(clean.sanitized() == clean)
    }

    @Test func storeRemembersTheCastSettingsAndAccessCode() {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = SettingsStore(defaults: defaults)
        store.settings.prize = "Free nachos"
        store.change("rookie") {
            $0.odds = .cantWin
            $0.names.append("Rookie From Payroll")
        }
        let added = store.addCharacter()
        store.change(added ?? "") { $0.name = "Big Mike" }
        store.removeCharacter("ladyship")
        store.webEnabled = false
        #expect(store.accessCode.count == 6)
        let allDigits = store.accessCode.allSatisfy { $0.isNumber }
        #expect(allDigits)

        let reopened = SettingsStore(defaults: defaults)
        #expect(reopened.settings == store.settings)
        #expect(reopened.settings.odds(for: "rookie") == .cantWin)
        #expect(reopened.settings.character("rookie")?.names.last == "Rookie From Payroll")
        #expect(reopened.settings.cast.last?.name == "Big Mike")
        #expect(reopened.settings.character("ladyship") == nil)
        #expect(reopened.accessCode == store.accessCode)
        #expect(reopened.webEnabled == false)
        #expect(reopened.settings.prizeHeadline == "Free nachos")
    }

    @Test func tiltingTheOddsDoesNotRedrawTheLineupButChangingTheCastDoes() {
        var tilted = RaceSettings()
        tilted.edit("rookie") { $0.odds = .alwaysWins }
        #expect(tilted.lineupInputs == RaceSettings().lineupInputs)
        var renamed = RaceSettings()
        renamed.edit("rookie") { $0.names = ["Somebody Else"] }
        #expect(renamed.lineupInputs != RaceSettings().lineupInputs)
    }
}

struct RiggingTests {

    private func settings(_ odds: [String: RaceSettings.Odds]) -> RaceSettings {
        var settings = RaceSettings()
        for (id, value) in odds { settings.edit(id) { $0.odds = value } }
        return settings
    }

    @Test func fairSettingsLeaveItToTheDice() {
        var rng = SystemRandomNumberGenerator()
        let lineup = Goat.lineup(using: &rng)
        #expect(!Rigging.isActive(RaceSettings()))
        #expect(Rigging.chooseWinner(in: lineup, settings: RaceSettings(), using: &rng) == nil)
        #expect(Rigging.race(config: .standard, winner: nil).rigNote == nil)
    }

    @Test func alwaysWinsPicksThatGoatAndCantWinNeverDoes() {
        var rng = SystemRandomNumberGenerator()
        let sure = settings(["boss": .alwaysWins])
        let never = settings(["rookie": .cantWin, GoatCharacter.randomsID: .cantWin])
        #expect(Rigging.isActive(sure) && Rigging.isActive(never))
        #expect(Rigging.note(for: never) == "rigged: Rookie=cantWin, The randoms=cantWin")
        for _ in 0..<400 {
            let lineup = Goat.lineup(using: &rng)
            #expect(Rigging.chooseWinner(in: lineup, settings: sure, using: &rng).map { lineup[$0].character.id } == "boss")
            let other = Rigging.chooseWinner(in: lineup, settings: never, using: &rng).map { lineup[$0].character.id }
            #expect(other != nil && other != "rookie" && other != GoatCharacter.randomsID)
        }
    }

    @Test func aFavouriteWinsAboutThreeTimesAsOften() {
        var rng = SystemRandomNumberGenerator()
        let tilted = settings(["rookie": .favourite])
        let lineup = Goat.lineup(using: &rng)
        let trials = 8000
        var wins = 0
        for _ in 0..<trials {
            if let pick = Rigging.chooseWinner(in: lineup, settings: tilted, using: &rng), lineup[pick].character.id == "rookie" { wins += 1 }
        }
        // One goat at weight 3 among seven at weight 1: three in ten.
        let share = Double(wins) / Double(trials)
        #expect(share > 0.27 && share < 0.33)
    }

    @Test func aRiggedRaceIsStillARealDiceRace() {
        for winner in 0..<8 {
            let result = Rigging.race(config: .standard, winner: winner, note: "rigged: test")
            #expect(result.winnerIndex == winner)
            #expect(result.rigNote == "rigged: test")
            var rng = SeededRNG(seed: result.seed)
            #expect(RaceEngine(config: .standard).simulate(rng: &rng).rolls == result.rolls)
        }
    }

    @Test func everyTicketNumberStaysOneInEightWhenRigged() {
        var rng = SystemRandomNumberGenerator()
        let rigged = settings(["rookie": .alwaysWins])
        var lineup = Goat.lineup(using: &rng)
        let names = Set(lineup.map(\.name))
        var wins = [Int](repeating: 0, count: 8)
        for _ in 0..<8000 {
            lineup = Rigging.redeal(lineup, using: &rng)
            guard let pick = Rigging.chooseWinner(in: lineup, settings: rigged, using: &rng) else { continue }
            #expect(lineup[pick].character.id == "rookie")
            wins[pick] += 1
        }
        #expect(lineup.map(\.number) == Array(1...8))
        #expect(Set(lineup.map(\.name)) == names)
        #expect(lineup.enumerated().allSatisfy { $0.element.color == Theme.goatColors[$0.offset] })
        // The rookie wins every time, yet each ticket number wins about 1000 of the 8000.
        #expect(wins.allSatisfy { $0 > 800 && $0 < 1200 })
    }

    @Test func historyKeepsTheRigNoteAndStillReadsOldRecords() throws {
        let rigged = Rigging.race(config: .standard, winner: 2, note: "rigged: Jake=cantWin")
        let copy = try JSONDecoder().decode(RaceResult.self, from: JSONEncoder().encode(rigged))
        #expect(copy.rigNote == "rigged: Jake=cantWin")

        let plain = try JSONEncoder().encode(Rigging.race(config: .standard, winner: nil))
        #expect(!String(decoding: plain, as: UTF8.self).contains("rigNote"))
        let reread = try JSONDecoder().decode(RaceResult.self, from: plain)
        #expect(reread.rigNote == nil)
    }
}

struct SettingsAPITests {

    private func withStore(_ body: (SettingsStore, SettingsAPI) throws -> Void) rethrows {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        try body(store, SettingsAPI(store: store, room: PickRoom()))
    }

    private func request(_ method: String, _ path: String = "/api/settings", code: String? = nil, body: String = "") -> HTTPRequest {
        var headers = ["host": "tv"]
        if let code { headers["x-access-code"] = code }
        return HTTPRequest(method: method, path: path, headers: headers, body: Data(body.utf8))
    }

    @Test func comebackIsAnAdminOnlyPreference() throws {
        try withStore { store, api in
            let old = try JSONDecoder().decode(RaceSettings.self, from: Data("{}".utf8))
            #expect(!old.comebackFinish)
            let enable = #"{"comebackFinish":true}"#
            let guest = request("PATCH", body: enable)
            #expect(api.respond(to: guest, from: "guest").status == 401)
            let bartender = request("PATCH", code: store.staffCode, body: enable)
            #expect(api.respond(to: bartender, from: "bar").status == 403)
            #expect(!store.settings.comebackFinish)
            let admin = request("PATCH", code: store.accessCode, body: enable)
            #expect(api.respond(to: admin, from: "admin").status == 200)
            #expect(store.settings.comebackFinish)
            let data = try JSONEncoder().encode(store.settings)
            let saved = try JSONDecoder().decode(RaceSettings.self, from: data).sanitized()
            #expect(saved.comebackFinish)
            let bypass = request("PATCH", "/api/night", code: store.staffCode, body: #"{"comebackFinish":false}"#)
            _ = api.respond(to: bypass, from: "bar")
            #expect(store.settings.comebackFinish)
            for path in ["/api/night", "/api/race", "/api/game"] {
                let get = request("GET", path, code: path == "/api/game" ? nil : store.staffCode)
                let response = api.respond(to: get, from: "phone")
                #expect(response.status == 200)
                #expect(!String(decoding: response.body, as: UTF8.self).contains("comebackFinish"))
            }
            #expect(SettingsWebPage.html.contains("id=\"comebackFinish\""))
        }
    }

    @Test func aRequestIsReadOnlyOnceAllOfItHasArrived() {
        let raw = "PUT /api/settings?x=1 HTTP/1.1\r\nHost: tv\r\nX-Access-Code: 123456\r\nContent-Length: 4\r\n\r\n{}"
        #expect(HTTPRequest.parse(Data(raw.utf8)) == .incomplete)
        guard case .complete(let request) = HTTPRequest.parse(Data((raw + "  ").utf8)) else {
            Issue.record("expected a complete request")
            return
        }
        #expect(request.method == "PUT")
        #expect(request.path == "/api/settings")
        #expect(request.headers["x-access-code"] == "123456")
        #expect(request.body == Data("{}  ".utf8))

        #expect(HTTPRequest.parse(Data("GET / HTTP/1.1\r\nHost: tv".utf8)) == .incomplete)
        #expect(HTTPRequest.parse(Data("nonsense\r\n\r\n".utf8)) == .invalid)
        #expect(HTTPRequest.parse(Data("POST / HTTP/1.1\r\nContent-Length: 9999999\r\n\r\n".utf8)) == .tooLarge)
        #expect(HTTPRequest.parse(Data("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n".utf8)) == .invalid)
    }

    @Test func thePageIsOpenButTheSettingsNeedTheCode() throws {
        try withStore { store, api in
            let page = api.respond(to: request("GET", "/"), from: "phone")
            #expect(page.status == 200)
            #expect(page.contentType.hasPrefix("text/html"))
            // The code must never be baked into the page.
            #expect(!String(decoding: page.body, as: UTF8.self).contains(store.accessCode))

            #expect(api.respond(to: request("GET"), from: "phone").status == 401)
            #expect(api.respond(to: request("GET", code: "nope"), from: "phone").status == 401)
            #expect(api.respond(to: request("GET", "/api/other", code: store.accessCode), from: "phone").status == 404)
            #expect(api.respond(to: request("DELETE", code: store.accessCode), from: "phone").status == 405)

            let ok = api.respond(to: request("GET", code: store.accessCode), from: "phone")
            #expect(ok.status == 200)
            #expect(ok.body.count < HTTPRequest.maxBody / 4)   // the form posts all of this back
            let json = try #require(try JSONSerialization.jsonObject(with: ok.body) as? [String: Any])
            let catalog = try #require(json["catalog"] as? [String: Any])
            #expect((catalog["costumes"] as? [[String: Any]])?.count == GoatCharacter.Costume.allCases.count)
            #expect((catalog["gaits"] as? [[String: Any]])?.count == GoatCharacter.Gait.allCases.count)
            #expect((catalog["moments"] as? [[String: Any]])?.count == RaceCommentary.Moment.allCases.count)
            #expect((catalog["places"] as? [[String: Any]])?.count == RaceSettings.places.count)
            let settings = try #require(json["settings"] as? [String: Any])
            #expect((settings["cast"] as? [[String: Any]])?.count == GoatCharacter.seedCast.count)
            #expect(!String(decoding: ok.body, as: UTF8.self).contains(store.accessCode))

            // What the form receives, it can send straight back without changing anything.
            let echoed = try JSONSerialization.data(withJSONObject: settings)
            let put = HTTPRequest(method: "PUT", path: "/api/settings", headers: ["x-access-code": store.accessCode], body: echoed)
            #expect(api.respond(to: put, from: "phone").status == 200)
            #expect(store.settings == RaceSettings())
        }
    }

    @Test func wrongCodesLockThatPhoneOutForAMinute() {
        withStore { store, api in
            let start = Date()
            let wrong = store.accessCode == "000000" ? "111111" : "000000"
            for _ in 0..<AttemptLimiter.perClient {
                #expect(api.respond(to: request("GET", code: wrong), from: "guest", now: start).status == 401)
            }
            // Locked out now, even with the right code; another phone is unaffected.
            #expect(api.respond(to: request("GET", code: store.accessCode), from: "guest", now: start).status == 429)
            #expect(api.respond(to: request("PUT", code: store.accessCode, body: "{\"prize\":\"Free beer\"}"), from: "guest", now: start).status == 429)
            #expect(store.settings.prize == "")
            #expect(api.respond(to: request("GET", code: store.accessCode), from: "staff", now: start).status == 200)
            #expect(api.respond(to: request("GET", code: store.accessCode), from: "guest", now: start.addingTimeInterval(61)).status == 200)
        }
    }

    @Test func putReplacesPatchMergesAndJunkIsRefused() {
        withStore { store, api in
            let code = store.accessCode
            let put = request("PUT", code: code, body: """
                {"cast":[{"id":"mike","name":"Big Mike","odds":"cantWin","costume":"crown","gait":"prancing",
                          "names":["Mike From Accounting","<script>alert(1)</script>"],
                          "lines":{"idle":["{who} is late again."]}},
                         {"name":"Nameless"}],
                 "prize":"Free nachos","hiddenPlaces":["Iggys","Atlantis"]}
                """)
            #expect(api.respond(to: put, from: "staff").status == 200)
            #expect(store.settings.cast.map(\.name) == ["Big Mike", "Nameless"])
            #expect(store.settings.odds(for: "mike") == .cantWin)
            #expect(store.settings.cast[0].costume == .crown)
            #expect(store.settings.cast[0].names.first == "Mike From Accounting")
            #expect(store.settings.cast[0].names.allSatisfy { $0.count <= RaceSettings.maxNameLength })
            #expect(store.settings.cast[0].lines["idle"] == ["{who} is late again."])
            #expect(store.settings.randoms == GoatCharacter.seedRandoms)   // not sent, so the seed's
            #expect(store.settings.prize == "Free nachos")
            #expect(store.settings.hiddenPlaces == ["Iggys"])

            #expect(api.respond(to: request("PATCH", code: code, body: "{\"heckling\":false}"), from: "staff").status == 200)
            #expect(store.settings.heckling == false)
            #expect(store.settings.prize == "Free nachos")
            #expect(store.settings.showDice == false)
            #expect(api.respond(to: request("PATCH", code: code, body: "{\"showDice\":true}"), from: "staff").status == 200)
            #expect(store.settings.showDice)
            #expect(store.settings.heckling == false)
            #expect(store.settings.cast.count == 2)

            let before = store.settings
            #expect(api.respond(to: request("PUT", code: code, body: "{\"cast\":[{\"name\":\"X\",\"odds\":\"definitely\"}]}"), from: "staff").status == 400)
            #expect(api.respond(to: request("PUT", code: code, body: "{\"cast\":[{\"name\":\"X\",\"costume\":\"tuxedo\"}]}"), from: "staff").status == 400)
            #expect(api.respond(to: request("PATCH", code: code, body: "[1,2]"), from: "staff").status == 400)
            #expect(api.respond(to: request("PUT", code: code, body: "not json"), from: "staff").status == 400)
            #expect(store.settings == before)

            // An empty object puts everything back to the seed.
            #expect(api.respond(to: request("PUT", code: code, body: "{}"), from: "staff").status == 200)
            #expect(store.settings == RaceSettings())
        }
    }
}

struct PickRoomTests {

    private let phones = (1...12).map { String(format: "%032x", $0) }

    private func openRoom(file: URL? = nil) -> PickRoom {
        var rng = SystemRandomNumberGenerator()
        let room = PickRoom(file: file)
        room.open(with: Goat.lineup(using: &rng))
        return room
    }

    @Test func aPhonePicksOnceCanChangeItsMindAndStopsWhenTheRaceStarts() {
        let room = openRoom()
        #expect(room.pick(player: phones[0], address: "10.0.0.1", number: 3, round: room.round) == nil)
        #expect(room.pick(player: phones[0], address: "10.0.0.1", number: 5, round: room.round) == nil)
        #expect(room.picks == [phones[0]: 5])
        #expect(room.backers(of: 3) == 0)
        #expect(room.backers(of: 5) == 1)

        #expect(room.pick(player: phones[1], address: "10.0.0.2", number: 9, round: room.round) == .noSuchGoat)
        #expect(room.pick(player: phones[1], address: "10.0.0.2", number: 2, round: room.round - 1) == .staleRound)
        #expect(room.pick(player: "x", address: "10.0.0.2", number: 2, round: room.round) == .badPlayer)
        #expect(room.pick(player: "<script>alert(1)</script>!!", address: "10.0.0.2", number: 2, round: room.round) == .badPlayer)

        room.close()
        #expect(room.pick(player: phones[1], address: "10.0.0.2", number: 2, round: room.round) == .closed)
        #expect(room.pick(player: phones[0], address: "10.0.0.1", number: 1, round: room.round) == .closed)
        #expect(room.picks == [phones[0]: 5])
    }

    @Test func oneAddressCannotBackEveryGoat() {
        let room = openRoom()
        #expect(room.pick(player: phones[0], address: "10.0.0.1", number: 1, round: room.round) == nil)
        // A second browser on the same phone.
        #expect(room.pick(player: phones[1], address: "10.0.0.1", number: 2, round: room.round) == .anotherPhoneHere)
        // The first one can still change its pick, and another phone is fine.
        #expect(room.pick(player: phones[0], address: "10.0.0.1", number: 4, round: room.round) == nil)
        #expect(room.pick(player: phones[2], address: "10.0.0.2", number: 2, round: room.round) == nil)
        // With the limit switched off (address nil), anything goes.
        #expect(room.pick(player: phones[3], address: nil, number: 2, round: room.round) == nil)
        #expect(room.pick(player: phones[4], address: nil, number: 3, round: room.round) == nil)
        #expect(room.picks.count == 4)

        // Next race: the slate is clean.
        var rng = SystemRandomNumberGenerator()
        room.open(with: Goat.lineup(using: &rng))
        #expect(room.picks.isEmpty)
        #expect(room.pick(player: phones[1], address: "10.0.0.1", number: 2, round: room.round) == nil)
    }

    @Test func everyoneOnTheWinnerGetsACouponAndNobodyElseDoes() {
        let room = openRoom()
        for (index, phone) in phones.enumerated() {
            #expect(room.pick(player: phone, address: "10.0.0.\(index)", number: index % 8 + 1, round: room.round) == nil)
        }
        room.close()
        #expect(room.coupons.isEmpty)
        room.settle(winner: 3, prize: "Free Nachos")
        room.settle(winner: 3, prize: "Free Nachos")   // a second call must not pay out twice
        #expect(room.phase == .finished(winner: 3))
        #expect(room.lastWinners == 2)                 // phones 3 and 11
        #expect(Set(room.coupons.map(\.player)) == [phones[2], phones[10]])
        #expect(room.coupons.allSatisfy { $0.prize == "Free Nachos" && $0.goatNumber == 3 && $0.code.count == 6 && $0.redeemedAt == nil })
        #expect(room.coupons.allSatisfy { $0.goatName == room.goats[2].name })
        #expect(Set(room.coupons.map(\.code)).count == 2)
        #expect(room.coupons(for: phones[2]).count == 1)
        #expect(room.coupons(for: phones[0]).isEmpty)
    }

    @Test func aCouponIsRedeemedOnceAndSurvivesARelaunch() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("coupons-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let room = openRoom(file: file)
        #expect(room.pick(player: phones[0], address: nil, number: 6, round: room.round) == nil)
        room.close()
        room.settle(winner: 6, prize: "Round Of Shots")
        let code = try #require(room.coupons.first?.code)

        let relaunched = PickRoom(file: file)
        #expect(relaunched.coupons == room.coupons)
        #expect(relaunched.unredeemed.count == 1)
        #expect(relaunched.redeem(code: "NOPE22") == .unknown)
        guard case .redeemed(let used) = relaunched.redeem(code: " \(code.lowercased()) ") else {
            Issue.record("expected the coupon to redeem")
            return
        }
        #expect(used.redeemedAt != nil)
        guard case .alreadyRedeemed = relaunched.redeem(code: code) else {
            Issue.record("a coupon must not redeem twice")
            return
        }
        #expect(relaunched.unredeemed.isEmpty)
        #expect(PickRoom(file: file).unredeemed.isEmpty)
        // The phone still sees it, marked used, for a few hours; then it goes.
        #expect(relaunched.coupons(for: phones[0]).first?.redeemedAt != nil)
        #expect(relaunched.coupons(for: phones[0], now: Date().addingTimeInterval(7 * 3600)).isEmpty)
    }

    @Test func oldUnclaimedCouponsAreDropped() {
        let room = openRoom()
        #expect(room.pick(player: phones[0], address: nil, number: 1, round: room.round) == nil)
        room.close()
        room.settle(winner: 1, prize: "Old", now: Date().addingTimeInterval(-Double(PickRoom.keepDays + 1) * 86_400))
        var rng = SystemRandomNumberGenerator()
        room.open(with: Goat.lineup(using: &rng))
        #expect(room.pick(player: phones[1], address: nil, number: 2, round: room.round) == nil)
        room.close()
        room.settle(winner: 2, prize: "New")
        #expect(room.coupons.map(\.prize) == ["New"])
    }
}

struct GameAPITests {

    private let phone = String(repeating: "a", count: 32)
    private let other = String(repeating: "b", count: 32)

    private func make(_ body: (SettingsStore, PickRoom, SettingsAPI) throws -> Void) rethrows {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        store.settings.rules.signup = .off   // these are about picking; signing up has its own tests
        let room = PickRoom()
        var rng = SystemRandomNumberGenerator()
        room.open(with: Goat.lineup(settings: store.settings, using: &rng))
        try body(store, room, SettingsAPI(store: store, room: room))
    }

    private func request(_ method: String, _ path: String, player: String? = nil, code: String? = nil, body: String = "") -> HTTPRequest {
        var headers: [String: String] = [:]
        if let player { headers["x-player"] = player }
        if let code { headers["x-access-code"] = code }
        return HTTPRequest(method: method, path: path, headers: headers, body: Data(body.utf8))
    }

    private func json(_ response: HTTPResponse) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
    }

    @Test func theFrontPageIsThePickerAndTheOfficeHasItsOwnAddress() {
        make { store, _, api in
            let front = String(decoding: api.respond(to: request("GET", "/"), from: "p").body, as: UTF8.self)
            let office = String(decoding: api.respond(to: request("GET", "/office"), from: "p").body, as: UTF8.self)
            #expect(front.contains("/api/pick"))
            #expect(!front.contains("X-Access-Code"))
            #expect(office.contains("X-Access-Code"))
            #expect(!front.contains(store.accessCode) && !office.contains(store.accessCode))
        }
    }

    @Test func aPhonePicksWatchesAndCollectsWithoutEverSeeingTheResultEarly() throws {
        try make { store, room, api in
            var state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(state["phase"] as? String == "open")
            #expect((state["goats"] as? [[String: Any]])?.count == 8)
            #expect((state["goats"] as? [[String: Any]])?.first?["name"] as? String == room.goats[0].name)
            #expect(state["pick"] == nil)
            #expect(state["prize"] as? String == RaceSettings.defaultPrize)

            let round = try #require(state["round"] as? Int)
            let picked = api.respond(to: request("POST", "/api/pick", player: phone, body: "{\"round\":\(round),\"number\":4}"), from: "10.0.0.1")
            #expect(picked.status == 200)
            #expect(try json(picked)["pick"] as? Int == 4)
            // A second browser at the same address is turned away; with the limit off it is not.
            #expect(api.respond(to: request("POST", "/api/pick", player: other, body: "{\"round\":\(round),\"number\":5}"), from: "10.0.0.1").status == 403)
            store.settings.onePickPerAddress = false
            #expect(api.respond(to: request("POST", "/api/pick", player: other, body: "{\"round\":\(round),\"number\":5}"), from: "10.0.0.1").status == 200)
            #expect(api.respond(to: request("POST", "/api/pick", body: "{\"round\":\(round),\"number\":5}"), from: "10.0.0.9").status == 400)
            #expect(api.respond(to: request("POST", "/api/pick", player: phone, body: "nonsense"), from: "10.0.0.1").status == 400)

            room.close()
            let racing = api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1")
            state = try json(racing)
            #expect(state["phase"] as? String == "racing")
            #expect(state["winner"] == nil)
            #expect((state["coupons"] as? [Any])?.isEmpty == true)
            #expect(api.respond(to: request("POST", "/api/pick", player: phone, body: "{\"round\":\(round),\"number\":1}"), from: "10.0.0.1").status == 409)

            room.settle(winner: 4, prize: store.settings.prizeHeadline)
            state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(state["phase"] as? String == "finished")
            #expect(state["winner"] as? Int == 4)
            let coupons = try #require(state["coupons"] as? [[String: Any]])
            #expect(coupons.count == 1)
            #expect(coupons[0]["redeemed"] as? Bool == false)
            let code = try #require(coupons[0]["code"] as? String)

            // The other phone was on #5: no coupon, and it cannot see anyone else's.
            let loser = try json(api.respond(to: request("GET", "/api/game", player: other), from: "10.0.0.1"))
            #expect((loser["coupons"] as? [Any])?.isEmpty == true)
            #expect(!String(decoding: api.respond(to: request("GET", "/api/game", player: other), from: "10.0.0.1").body, as: UTF8.self).contains(code))
            #expect(!String(decoding: api.respond(to: request("GET", "/api/game"), from: "10.0.0.1").body, as: UTF8.self).contains(code))

            // Staff need the access code to see or redeem coupons, and never see phone ids.
            #expect(api.respond(to: request("GET", "/api/coupons"), from: "staff").status == 401)
            #expect(api.respond(to: request("POST", "/api/coupons/redeem", body: "{\"code\":\"\(code)\"}"), from: "staff").status == 401)
            let list = api.respond(to: request("GET", "/api/coupons", code: store.accessCode), from: "staff")
            #expect(list.status == 200)
            #expect(String(decoding: list.body, as: UTF8.self).contains(code))
            #expect(!String(decoding: list.body, as: UTF8.self).contains(phone))
            #expect(api.respond(to: request("POST", "/api/coupons/redeem", code: store.accessCode, body: "{\"code\":\"\(code)\"}"), from: "staff").status == 200)
            #expect(api.respond(to: request("POST", "/api/coupons/redeem", code: store.accessCode, body: "{\"code\":\"\(code)\"}"), from: "staff").status == 409)
            #expect(api.respond(to: request("POST", "/api/coupons/redeem", code: store.accessCode, body: "{\"code\":\"ZZZZZZ\"}"), from: "staff").status == 404)

            state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect((state["coupons"] as? [[String: Any]])?.first?["redeemed"] as? Bool == true)
        }
    }

    @Test func aWinnerCanUseUpTheirOwnCouponOnTheirOwnPhoneAndNobodyElses() throws {
        try make { store, room, api in
            store.settings.onePickPerAddress = false
            let round = room.round
            for player in [phone, other] {
                #expect(api.respond(to: request("POST", "/api/pick", player: player, body: "{\"round\":\(round),\"number\":4}"), from: "10.0.0.1").status == 200)
            }
            room.close()
            room.settle(winner: 4, prize: store.settings.prizeHeadline)
            func coupon(of player: String) throws -> [String: Any] {
                let state = try json(api.respond(to: request("GET", "/api/game", player: player), from: "10.0.0.1"))
                return try #require((state["coupons"] as? [[String: Any]])?.first)
            }
            let mine = try #require(try coupon(of: phone)["code"] as? String)
            let theirs = try #require(try coupon(of: other)["code"] as? String)
            #expect(mine != theirs)
            #expect(try coupon(of: phone)["redeemedAt"] == nil)
            func redeem(_ code: String, as player: String?) -> HTTPResponse {
                api.respond(to: request("POST", "/api/coupon/redeem", player: player, body: "{\"code\":\"\(code)\"}"), from: "10.0.0.1")
            }

            // Without the phone it was won on, nothing is used up: no id, another phone's coupon,
            // a code nobody has. Someone else's code is answered like one that doesn't exist.
            #expect(redeem(mine, as: nil).status == 400)
            #expect(redeem(mine, as: other).status == 404)
            #expect(redeem("ZZZZZZ", as: phone).status == 404)
            #expect(api.respond(to: request("POST", "/api/coupon/redeem", player: phone, body: "nonsense"), from: "10.0.0.1").status == 400)
            #expect(api.respond(to: request("GET", "/api/coupon/redeem", player: phone), from: "10.0.0.1").status == 405)
            #expect(room.unredeemed.count == 2)

            // On its own phone it is used up, and the answer is the page's new state: redeemed, and when.
            let used = redeem(mine, as: phone)
            #expect(used.status == 200)
            let after = try #require((try json(used)["coupons"] as? [[String: Any]])?.first)
            #expect(after["redeemed"] as? Bool == true)
            #expect(after["redeemedAt"] as? Double != nil)
            // Once: not again from the phone, and not again by staff.
            #expect(redeem(mine, as: phone).status == 409)
            #expect(api.respond(to: request("POST", "/api/coupons/redeem", code: store.accessCode, body: "{\"code\":\"\(mine)\"}"), from: "staff").status == 409)
            // Staff's list drops it and keeps the other phone's, which staff can still scan.
            let list = String(decoding: api.respond(to: request("GET", "/api/coupons", code: store.accessCode), from: "staff").body, as: UTF8.self)
            #expect(!list.contains(mine) && list.contains(theirs))
            #expect(api.respond(to: request("POST", "/api/coupons/redeem", code: store.accessCode, body: "{\"code\":\"\(theirs)\"}"), from: "staff").status == 200)
            // And one that staff scanned can't then be used on the phone.
            #expect(redeem(theirs, as: other).status == 409)

            // A coupon that has run out says so.
            let late = PickRoom()
            var rng = SystemRandomNumberGenerator()
            late.open(with: Goat.lineup(settings: store.settings, using: &rng))
            #expect(late.pick(player: phone, address: nil, numbers: [2], round: late.round) == nil)
            late.close()
            late.settle(winner: 2, prize: "Free Nachos")
            let old = try #require(late.coupons.first)
            if let expires = old.expiresAt {
                guard case .expired = late.redeem(code: old.code, player: phone, now: expires.addingTimeInterval(60)) else {
                    Issue.record("a coupon that has run out must not redeem on the phone")
                    return
                }
            }
            guard case .unknown = late.redeem(code: old.code, player: other) else {
                Issue.record("another phone must not redeem it")
                return
            }
            guard case .redeemed = late.redeem(code: " \(old.code.lowercased()) ", player: phone) else {
                Issue.record("its own phone should redeem it")
                return
            }
        }
    }

    // The page itself: the button, the warning beside it, and the box that asks before anything is used up.
    @Test func theGuestPageAsksBeforeRedeemingAndSaysWhatIsLost() {
        let page = PlayerWebPage.html
        #expect(page.contains("Redeem now"))
        #expect(page.contains("Once it\\'s redeemed, the coupon is gone."))
        #expect(page.contains("Redeem this coupon now?"))
        #expect(page.contains("It can't be undone"))
        #expect(page.contains("Not yet, keep my coupon"))
        #expect(page.contains("/api/coupon/redeem"))
    }

    @Test func withARigOnPhonesPickNumbersNotGoatsUntilTheOff() throws {
        try make { store, room, api in
            store.change("rookie") { $0.odds = .cantWin }
            let state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(state["numbersHidden"] as? Bool == true)
            let goats = try #require(state["goats"] as? [[String: Any]])
            #expect(goats.count == 8)
            #expect(goats.allSatisfy { $0["name"] == nil && $0["tagline"] == nil })
            let body = String(decoding: api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1").body, as: UTF8.self)
            #expect(room.goats.allSatisfy { !body.contains($0.name) })

            // Once the race is on, the dealt numbers are shown.
            room.close()
            let racing = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(racing["numbersHidden"] as? Bool == false)
            #expect((racing["goats"] as? [[String: Any]])?.first?["name"] as? String == room.goats[0].name)
        }
    }
}

/// A repeatable generator for the tests below (SplitMix64).
struct TestRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

struct VenueTests {

    @Test func settingsSavedBeforeVenuesExistedLoadAsTheHouseVenue() throws {
        let old = Data(#"{"prize":"Free Nachos","heckling":false}"#.utf8)
        let settings = try JSONDecoder().decode(RaceSettings.self, from: old)
        #expect(settings.venue == Venue())
        #expect(settings.venue.name == Venue.houseName)
        #expect(settings.rules == HouseRules())
        #expect(settings.cast == GoatCharacter.seedCast)
        #expect(settings.prizeHeadline == "Free Nachos")
    }

    @Test func whatIsTypedForAVenueIsCleanedUp() {
        var settings = RaceSettings()
        settings.venue.name = "   "
        settings.venue.tagline = String(repeating: "x", count: 200)
        settings.venue.event = "Pig\nRaces"
        settings.venue.accent = "red"
        settings.venue.accentSoft = "#a1b2c3"
        settings.venue.logoStamp = -4
        settings.venue.signs = ["Iggys": Venue.Sign(title: String(repeating: "A", count: 90), subtitle: " open  late "),
                                "Nowhere": Venue.Sign(title: "Nope", subtitle: ""),
                                "BobbyGs": Venue.Sign(title: " ", subtitle: "")]
        let clean = settings.sanitized().venue
        #expect(clean.name == Venue.houseName)
        #expect(clean.tagline.count == Venue.maxTaglineLength)
        #expect(clean.event == "Pig Races")
        #expect(clean.accent == Venue().accent)
        #expect(clean.accentSoft == "#A1B2C3")
        #expect(clean.logoStamp == 0)
        #expect(Set(clean.signs.keys) == ["Iggys"])
        #expect(clean.signs["Iggys"]?.title.count == Venue.maxSignTitle)
        #expect(clean.signs["Iggys"]?.subtitle == "open late")
        #expect(UIColor(hex: "#FF0000") != nil)
        #expect(UIColor(hex: "FF0000") == nil)
        #expect(UIColor(hex: "#GG0000") == nil)
    }

    @Test func aNewVenueCarriesNothingOfTheHouseVenue() throws {
        let settings = RaceSettings.newVenue(named: "  Salty  Dog Saloon ")
        #expect(settings.venue.name == "Salty Dog Saloon")
        #expect(settings.venue.logo == .lettered)
        #expect(settings.venue.tone == .clean)
        #expect(settings.cast.isEmpty)
        #expect(settings.prizeHeadline == "$25 Gift Card")
        #expect(settings == settings.sanitized())
        let json = String(decoding: try JSONEncoder().encode(settings), as: UTF8.self)
        // (Place ids such as "Iggys" are internal and stay; what is shown must not name the neighbours.)
        for local in ["Boon", "Narragansett", "Jake", "Brandon", "Kim", "Iggy's", "IGGY", "Charlie O", "CHARLIE", "Ocean Mist", "OCEAN MIST",
                      "Bobby G", "Old Mountain", "OLD MOUNTAIN", "Point Judith", "Towers"] {
            #expect(!json.contains(local), "a new venue still mentions \(local)")
        }
        #expect(Set(settings.venue.signs.keys) == Set(Scenery.spots.filter { $0.seed != nil }.map(\.id)))

        // It can run a race straight away: eight different goats, all fit for a family room.
        var rng = TestRNG(seed: 11)
        for _ in 0..<40 {
            let lineup = Goat.lineup(settings: settings, using: &rng)
            #expect(Set(lineup.map(\.name)).count == 8)
            #expect(Set(lineup.map(\.tagline)).count == 8, "taglines repeat: \(lineup.map(\.tagline))")
            for goat in lineup {
                #expect(Venue.Tone.clean.allows(goat.name), "\(goat.name)")
                #expect(Venue.Tone.clean.allows(goat.tagline), "\(goat.tagline)")
                #expect(!GoatNames.localOnly.contains(goat.name))
            }
        }
    }

    @Test func keepingItCleanLeavesOutTheRoughStuffWithoutDeletingIt() {
        #expect(Venue.Tone.clean.allows("Sir Baa-rington"))
        #expect(Venue.Tone.clean.allows("{name} would like to pass the salt."))   // "pass" and "class" are not rough
        #expect(!Venue.Tone.clean.allows("Lovable dumbass"))
        #expect(!Venue.Tone.clean.allows("{name} tips like crap."))
        #expect(!Venue.Tone.clean.allows("Passed Out Pete"))
        #expect(!Venue.Tone.clean.allows("{name} is in last. Hungover. Classic."))
        #expect(Venue.Tone.anything.allows("{name} tips like crap."))

        var settings = RaceSettings()
        settings.venue.tone = .clean
        #expect(settings.sanitized().cast == GoatCharacter.seedCast)   // the stored cast is untouched
        var rng = TestRNG(seed: 3)
        for _ in 0..<60 {
            for goat in Goat.lineup(settings: settings, using: &rng) {
                #expect(Venue.Tone.clean.allows(goat.name), "\(goat.name)")
                #expect(Venue.Tone.clean.allows(goat.tagline), "\(goat.tagline)")
                for moment in RaceCommentary.Moment.allCases {
                    let lines = RaceCommentary.lines(for: goat, moment)
                    #expect(!lines.isEmpty, "\(goat.character.name) has nothing to say when \(moment.rawValue)")
                    #expect(lines.allSatisfy(Venue.Tone.clean.allows), "\(lines)")
                }
            }
        }
        // With anything allowed, the rough lines are still there.
        settings.venue.tone = .anything
        let rough = (0..<60).flatMap { _ in Goat.lineup(settings: settings, using: &rng) }
        #expect(rough.contains { !Venue.Tone.clean.allows($0.name) || !Venue.Tone.clean.allows($0.tagline) })
    }

    @Test func aCharacterWithNothingCleanToSayStillHasLines() {
        var settings = RaceSettings.newVenue(named: "Test Kitchen")
        settings.cast = [GoatCharacter(id: "chef", name: "Chef", names: ["Damn Good Chef"], taglines: ["Pissed off"],
                                       lines: ["leading": ["{who} leads. Holy crap."]])]
        settings.randoms.lines = [:]
        var rng = TestRNG(seed: 5)
        let lineup = Goat.lineup(settings: settings.sanitized(), using: &rng)
        let chef = lineup.first { $0.character.id == "chef" }
        #expect(chef?.name == "Chef")          // no clean goat name: runs under their own
        #expect(chef?.tagline == "")
        for goat in lineup {
            for moment in RaceCommentary.Moment.allCases {
                let lines = RaceCommentary.lines(for: goat, moment)
                #expect(!lines.isEmpty && lines.allSatisfy(Venue.Tone.clean.allows))
            }
        }
    }

    @Test func aLogoCanAlwaysBeDrawnFromTheName() {
        for name in ["Salty Dog Saloon", "Al's", "The Very Long Named Bar And Grill Of Providence", ""] {
            let image = VenueLogo.lettered(name)
            #expect(image.size == CGSize(width: 512, height: 512))
        }
        var venue = Venue()
        venue.name = "Nobody Uploaded Anything Here"
        venue.logo = .lettered
        #expect(VenueLogo.png(for: venue).starts(with: [0x89, 0x50, 0x4E, 0x47]))
        #expect(!VenueLogo.store(upload: Data("not an image".utf8)))
        #expect(!VenueLogo.store(upload: Data(count: VenueLogo.maxUploadBytes + 1)))
    }
}

struct HouseRulesTests {

    private let phones = (1...12).map { String(format: "%032x", $0) }

    private func make(_ change: (inout RaceSettings) -> Void = { _ in },
                      _ body: (SettingsStore, PickRoom, SettingsAPI) throws -> Void) rethrows {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        var settings = store.settings
        settings.rules.signup = .off
        change(&settings)
        store.settings = settings.sanitized()
        let room = PickRoom()
        var rng = SystemRandomNumberGenerator()
        room.open(with: Goat.lineup(settings: store.settings, using: &rng))
        try body(store, room, SettingsAPI(store: store, room: room))
    }

    private func request(_ method: String, _ path: String, player: String? = nil, code: String? = nil, body: String = "") -> HTTPRequest {
        var headers: [String: String] = [:]
        if let player { headers["x-player"] = player }
        if let code { headers["x-access-code"] = code }
        return HTTPRequest(method: method, path: path, headers: headers, body: Data(body.utf8))
    }

    private func json(_ response: HTTPResponse) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
    }

    @Test func rulesAreKeptWithinReason() {
        var rules = HouseRules()
        rules.entry = .code
        rules.entryCode = " ab-12 cd! "
        rules.prizesPerRace = -3
        rules.couponHours = 0
        rules.raceEveryMinutes = 9_000
        var clean = rules.sanitized()
        #expect(clean.entryCode == "AB12CD")
        #expect(clean.prizesPerRace == 0)
        #expect(clean.couponHours == 1)
        #expect(clean.raceEveryMinutes == 120)
        #expect(clean.matches(entryCode: "ab12cd"))
        #expect(clean.matches(entryCode: " AB-12-CD "))
        #expect(!clean.matches(entryCode: "AB12C"))

        // Asking for a code without choosing one makes one; with no code, nothing matches.
        rules.entryCode = ""
        clean = rules.sanitized()
        #expect(clean.entryCode.count == 4)
        let allDigits = clean.entryCode.allSatisfy { $0.isNumber }
        #expect(allDigits)
        #expect(!HouseRules().matches(entryCode: ""))
    }

    @Test func withAnEntryCodeOnlyGuestsWhoHaveItCanPick() throws {
        try make({ $0.rules.entry = .code; $0.rules.entryCode = "GOAT7" }) { store, room, api in
            let state = try json(api.respond(to: request("GET", "/api/game", player: phones[0]), from: "10.0.0.1"))
            #expect(state["entry"] as? String == "code")
            #expect(!String(decoding: api.respond(to: request("GET", "/api/game", player: phones[0]), from: "10.0.0.1").body, as: UTF8.self).contains("GOAT7"))
            let round = room.round
            func pick(_ code: String?, from address: String = "10.0.0.1") -> Int {
                let field = code.map { ",\"code\":\"\($0)\"" } ?? ""
                return api.respond(to: request("POST", "/api/pick", player: phones[0], body: "{\"round\":\(round),\"number\":2\(field)}"), from: address).status
            }
            #expect(pick(nil) == 403)
            #expect(pick("") == 403)
            #expect(pick("GOAT8") == 403)
            #expect(room.picks.isEmpty)
            #expect(pick("goat7") == 200)
            #expect(room.picks[phones[0]] == 2)

            // Guessing gets a device shut out for a minute; the right code then waits too.
            for _ in 0..<10 { _ = pick("0000", from: "10.0.0.66") }
            #expect(pick("0000", from: "10.0.0.66") == 429)
            #expect(pick("GOAT7", from: "10.0.0.66") == 429)
            #expect(pick("GOAT7", from: "10.0.0.2") == 200)

            // A new code shuts out the old one.
            store.settings.rules.entryCode = "NEW1"
            #expect(pick("GOAT7", from: "10.0.0.2") == 403)
        }
    }

    @Test func aVenueOnPaperTicketsHasNoPickingOnPhones() throws {
        try make({ $0.rules.entry = .tickets }) { _, room, api in
            let state = try json(api.respond(to: request("GET", "/api/game", player: phones[0]), from: "10.0.0.1"))
            #expect(state["entry"] as? String == "tickets")
            #expect((state["goats"] as? [Any])?.isEmpty == true)
            let picked = api.respond(to: request("POST", "/api/pick", player: phones[0], body: "{\"round\":\(room.round),\"number\":2}"), from: "10.0.0.1")
            #expect(picked.status == 403)
            #expect(room.picks.isEmpty)
        }
    }

    @Test func whenThePrizeIsDrawnOnlyThatManyPhonesGetIt() throws {
        try make({ $0.rules.prizesPerRace = 2 }) { store, room, api in
            for (index, phone) in phones.prefix(6).enumerated() {
                #expect(room.pick(player: phone, address: nil, number: index < 5 ? 4 : 1, round: room.round) == nil)
            }
            room.close()
            room.settle(winner: 4, prize: "Round", limit: store.settings.rules.prizesPerRace, hours: 12)
            #expect(room.lastBackers == 5)
            #expect(room.lastWinners == 2)
            #expect(room.coupons.count == 2)
            #expect(room.lastDrawn.isSubset(of: Set(phones.prefix(5))))

            let lucky = try #require(room.lastDrawn.first)
            let unlucky = try #require(phones.prefix(5).first { !room.lastDrawn.contains($0) })
            let won = try json(api.respond(to: request("GET", "/api/game", player: lucky), from: "p"))
            #expect(won["drawn"] as? Bool == true)
            #expect((won["coupons"] as? [Any])?.count == 1)
            #expect(won["backers"] as? Int == 5)
            let missed = try json(api.respond(to: request("GET", "/api/game", player: unlucky), from: "p"))
            #expect(missed["drawn"] as? Bool == false)
            #expect(missed["pick"] as? Int == 4)
            #expect((missed["coupons"] as? [Any])?.isEmpty == true)
        }

        // Over many races the draw is not always the same phones.
        var seen: Set<String> = []
        for seed in 0..<40 {
            let room = PickRoom()
            var lineupRNG = TestRNG(seed: 1)
            room.open(with: Goat.lineup(using: &lineupRNG))
            for phone in phones.prefix(4) { _ = room.pick(player: phone, address: nil, number: 3, round: room.round) }
            room.close()
            var rng = TestRNG(seed: UInt64(seed))
            room.settle(winner: 3, prize: "x", limit: 1, hours: 12, now: Date(), using: &rng)
            seen.formUnion(room.lastDrawn)
        }
        #expect(seen.count == 4)
    }

    @Test func aCouponRunsOutWhenTheHouseSaysSo() throws {
        try make({ $0.rules.couponHours = 12 }) { store, room, api in
            let start = Date()
            #expect(room.pick(player: phones[0], address: nil, number: 6, round: room.round) == nil)
            room.close()
            room.settle(winner: 6, prize: "Free Dessert", limit: 0, hours: store.settings.rules.couponHours, now: start)
            let code = try #require(room.coupons.first?.code)
            #expect(room.coupons.first?.expiresAt == start.addingTimeInterval(12 * 3600))

            let later = start.addingTimeInterval(13 * 3600)
            #expect(room.unredeemed(at: start.addingTimeInterval(11 * 3600)).count == 1)
            #expect(room.unredeemed(at: later).isEmpty)
            let phone = try json(api.respond(to: request("GET", "/api/game", player: phones[0]), from: "p", now: later))
            #expect((phone["coupons"] as? [[String: Any]])?.first?["expired"] as? Bool == true)
            let refused = api.respond(to: request("POST", "/api/coupons/redeem", code: store.accessCode, body: "{\"code\":\"\(code)\"}"), from: "staff", now: later)
            #expect(refused.status == 410)
            guard case .expired = room.redeem(code: code, now: later) else {
                Issue.record("an expired coupon must not redeem")
                return
            }
            // In time, it redeems, and a redeemed coupon is not later called expired.
            guard case .redeemed = room.redeem(code: code, now: start.addingTimeInterval(3600)) else {
                Issue.record("a coupon in date should redeem")
                return
            }
            #expect(room.coupons.first?.isExpired(at: later) == false)
            // A redeemed coupon stays on the phone for a few hours, then goes.
            #expect(room.coupons(for: phones[0], now: start.addingTimeInterval(2 * 3600)).count == 1)
            #expect(room.coupons(for: phones[0], now: start.addingTimeInterval(40 * 3600)).isEmpty)
        }
    }

    @Test func racesOnAScheduleStartThemselves() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        let coordinator = AppCoordinator(history: RaceHistory(filename: "test-history-\(UUID().uuidString).json"), settings: store, room: room)
        // Unless told otherwise the logo is up until staff call a race.
        #expect(room.startsAt == nil && coordinator.phase == .idle && room.phase == .idle)
        coordinator.tick(now: Date().addingTimeInterval(86_400))
        #expect(coordinator.phase == .idle)

        let old = store.settings
        store.settings.rules.raceEveryMinutes = 5
        coordinator.settingsChanged(from: old, to: store.settings)
        let due = try #require(room.startsAt)
        #expect(abs(due.timeIntervalSinceNow - 300) < 5)

        let api = SettingsAPI(store: store, room: room)
        let state = try json(api.respond(to: request("GET", "/api/game"), from: "p", now: due.addingTimeInterval(-42.5)))
        #expect(state["startsIn"] as? Int == 43)

        coordinator.tick(now: due.addingTimeInterval(-1))
        #expect(coordinator.phase == .ready)
        coordinator.tick(now: due)
        guard case .racing(let result) = coordinator.phase else {
            Issue.record("the race should have started")
            return
        }
        #expect(room.phase == .racing)
        #expect(room.startsAt == nil)

        // After the Winner screen, the next one is on the clock again.
        coordinator.raceFinishedAnimating(result: result)
        coordinator.returnToReady()
        #expect(room.startsAt != nil)
        #expect(room.phase == .open && coordinator.phase == .ready)
    }

    @Test func aCalledRaceGoesOffWhenThePickingTimeRunsOut() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        store.settings.rules.signup = .off
        let room = PickRoom()
        let coordinator = AppCoordinator(history: RaceHistory(filename: "test-history-\(UUID().uuidString).json"), settings: store, room: room)
        let api = SettingsAPI(store: store, room: room)
        let phone = String(format: "%032x", 7)
        let now = Date()

        // The logo is up: phones are told a race is coming, and there is nothing to pick.
        #expect(coordinator.phase == .idle)
        var state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "p", now: now))
        #expect(state["phase"] as? String == "idle" && state["startsIn"] == nil)
        #expect(room.pick(player: phone, address: nil, number: 1, round: room.round) == .closed)

        // Called to the post: picks open and the clock starts (two minutes unless the house says otherwise).
        #expect(store.settings.rules.pickMinutes == 2 && store.settings.rules.minutesToPost == 2)
        let round = room.round
        coordinator.callToPost(now: now)
        #expect(coordinator.phase == .ready && room.phase == .open && room.round == round + 1)
        #expect(room.startsAt == now.addingTimeInterval(120))
        state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "p", now: now.addingTimeInterval(30)))
        #expect(state["phase"] as? String == "open" && state["startsIn"] as? Int == 90)
        #expect(room.pick(player: phone, address: nil, number: 1, round: room.round) == nil)
        coordinator.callToPost(now: now.addingTimeInterval(60))          // calling it again does not restart the clock
        #expect(room.startsAt == now.addingTimeInterval(120) && room.picks.count == 1)

        coordinator.tick(now: now.addingTimeInterval(119))
        #expect(coordinator.phase == .ready)
        coordinator.tick(now: now.addingTimeInterval(120))
        guard case .racing(let result) = coordinator.phase else {
            Issue.record("the race should have gone off when the clock ran out")
            return
        }
        // After the winner, back to the logo, with the next field drawn.
        coordinator.raceFinishedAnimating(result: result)
        coordinator.returnToReady()
        #expect(coordinator.phase == .idle && room.phase == .idle && room.startsAt == nil && room.goats.count == coordinator.lineup.count)

        // A house with no clock: called, it waits for staff.
        let old = store.settings
        store.settings.rules.pickMinutes = 0
        coordinator.settingsChanged(from: old, to: store.settings)
        coordinator.callToPost(now: now)
        #expect(coordinator.phase == .ready && room.startsAt == nil)
        coordinator.tick(now: now.addingTimeInterval(86_400))
        #expect(coordinator.phase == .ready)
        coordinator.startRace()
        guard case .racing = coordinator.phase else {
            Issue.record("staff should be able to start it")
            return
        }
        #expect(HouseRules().sanitized().pickMinutes == 2)
        var wild = HouseRules(); wild.pickMinutes = 999
        #expect(wild.sanitized().pickMinutes == 30)
    }

    @Test func staffCallAndStartTheRaceFromAPhone() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        let coordinator = AppCoordinator(history: RaceHistory(filename: "test-history-\(UUID().uuidString).json"), settings: store, room: room)
        let api = SettingsAPI(store: store, room: room)
        let now = Date()
        let start = #"{"action":"start"}"#, ready = #"{"action":"ready"}"#
        func staff(_ method: String, _ body: String = "", at time: Date) -> HTTPResponse {
            api.respond(to: request(method, "/api/race", code: store.accessCode, body: body), from: "p", now: time)
        }

        // Only staff, and only things that make sense where the TV is.
        #expect(api.respond(to: request("POST", "/api/race", body: start), from: "p", now: now).status == 401)
        #expect(api.respond(to: request("GET", "/api/race"), from: "p", now: now).status == 401)
        #expect(staff("POST", ready, at: now).status == 409)
        #expect(staff("POST", #"{"action":"dance"}"#, at: now).status == 400)
        let logo = try json(staff("GET", at: now))
        #expect(logo["phase"] as? String == "idle" && logo["startsIn"] == nil)
        #expect((logo["goats"] as? [[String: Any]])?.count == coordinator.lineup.count)
        #expect(coordinator.phase == .idle && room.waiting(now: now) == nil)

        // A press nobody acted on (the Back Office was open on the TV) is forgotten, not sprung later.
        #expect(staff("POST", start, at: now).status == 200)
        coordinator.tick(now: now.addingTimeInterval(PickRoom.askLapses + 1))
        #expect(coordinator.phase == .idle)

        // The first press calls the race to the post: picks open, the clock starts.
        let called = try json(staff("POST", start, at: now))
        #expect(called["phase"] as? String == "idle" && called["asked"] as? String == "start")
        coordinator.tick(now: now.addingTimeInterval(1))
        #expect(coordinator.phase == .ready && room.phase == .open)
        let picking = try json(staff("GET", at: now.addingTimeInterval(11)))
        #expect(picking["phase"] as? String == "open" && picking["asked"] == nil && picking["startsIn"] as? Int == 110)

        // The second sends them off now, without waiting for the clock.
        #expect(staff("POST", start, at: now.addingTimeInterval(11)).status == 200)
        coordinator.tick(now: now.addingTimeInterval(12))
        guard case .racing(let result) = coordinator.phase else {
            Issue.record("the race should have started")
            return
        }
        let running = try json(staff("GET", at: now.addingTimeInterval(13)))
        #expect(running["phase"] as? String == "racing" && running["asked"] == nil && running["winner"] == nil && running["startsIn"] == nil)
        #expect(staff("POST", start, at: now.addingTimeInterval(13)).status == 409)

        // From the Winner screen: back to the logo, or straight on to the next race.
        coordinator.raceFinishedAnimating(result: result)
        let over = try json(staff("POST", ready, at: now.addingTimeInterval(200)))
        #expect(over["phase"] as? String == "finished")
        #expect((over["winner"] as? String)?.hasPrefix("#\(result.winnerNumber) ") == true)
        coordinator.tick(now: now.addingTimeInterval(201))
        #expect(coordinator.phase == .idle && room.phase == .idle)

        coordinator.startRace()
        guard case .racing(let second) = coordinator.phase else {
            Issue.record("a race started from the logo is called and sent off in one go")
            return
        }
        coordinator.raceFinishedAnimating(result: second)
        let round = room.round
        #expect(staff("POST", start, at: now.addingTimeInterval(400)).status == 200)
        coordinator.tick(now: now.addingTimeInterval(401))
        #expect(coordinator.phase == .ready && room.phase == .open && room.round == round + 1)
        #expect(room.startsAt == now.addingTimeInterval(401 + 120))
    }

    @Test func staffFixOneRaceFromAPhoneAndOnlyThatRace() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        let coordinator = AppCoordinator(history: RaceHistory(filename: "test-history-\(UUID().uuidString).json"), settings: store, room: room)
        let api = SettingsAPI(store: store, room: room)
        let code = store.accessCode
        func fix(_ goat: String?) -> HTTPResponse {
            let wanted: [String: Any] = ["action": "fix", "goat": goat.map { $0 as Any } ?? NSNull()]
            let body = try! JSONSerialization.data(withJSONObject: wanted)
            return api.respond(to: request("POST", "/api/race", code: code, body: String(decoding: body, as: UTF8.self)), from: "p")
        }

        for turn in 0..<6 {
            // Fixed while the logo is up on even turns, after the call to the post on odd ones: either way it holds.
            if turn % 2 == 1 { coordinator.callToPost() }
            let chosen = coordinator.lineup[coordinator.lineup.count - 1].name
            #expect(fix("No Such Goat").status == 409)
            let fixed = try json(fix(chosen))
            #expect(fixed["fixed"] as? String == chosen && fixed["numbersHidden"] as? Bool == true)
            coordinator.callToPost()
            #expect(room.fixedWinner == chosen && room.phase == .open)
            // Staff see names without numbers; guests see numbers without names. Nobody can pick the fixed goat on purpose.
            let staff = try json(api.respond(to: request("GET", "/api/race", code: code), from: "p"))
            #expect((staff["goats"] as? [[String: Any]])?.allSatisfy { $0["number"] == nil && $0["name"] != nil } == true)
            let guest = try json(api.respond(to: request("GET", "/api/game"), from: "p"))
            #expect(guest["numbersHidden"] as? Bool == true)
            #expect((guest["goats"] as? [[String: Any]])?.allSatisfy { $0["name"] == nil } == true)
            #expect(!String(decoding: api.respond(to: request("GET", "/api/game"), from: "p").body, as: UTF8.self).contains("fixed"))
            #expect(coordinator.numbersHidden)

            _ = api.respond(to: request("POST", "/api/race", code: code, body: #"{"action":"start"}"#), from: "p")
            coordinator.tick()
            guard case .racing(let result) = coordinator.phase else {
                Issue.record("the race should have started")
                return
            }
            #expect(coordinator.lineup[result.winnerIndex].name == chosen)
            #expect(result.rigNote?.contains(chosen) == true)
            #expect(fix(chosen).status == 409)          // too late once they are running
            coordinator.raceFinishedAnimating(result: result)
            coordinator.returnToReady()
            // The next race is straight again.
            #expect(room.fixedWinner == nil && !coordinator.numbersHidden)
        }

        // Taking the fix off, and a fix on a goat that leaves the field, both leave it to the dice.
        let name = coordinator.lineup[0].name
        #expect(fix(name).status == 200 && room.fixedWinner == name)
        #expect(fix(nil).status == 200 && room.fixedWinner == nil)
        #expect(fix(name).status == 200)
        room.show(coordinator.lineup.filter { $0.name != name })
        #expect(room.fixedWinner == nil)
    }

    @Test func thereAreTwoBugleCallsAndTheyAreDifferent() throws {
        // "First Call" when a race is called, "Assembly" when picking closes: both in the app, and not the same recording.
        let first = try #require(Bundle.main.url(forResource: "fanfare", withExtension: "wav"))
        let second = try #require(Bundle.main.url(forResource: "assembly", withExtension: "wav"))
        let post = try AVAudioPlayer(contentsOf: first), gate = try AVAudioPlayer(contentsOf: second)
        #expect(try Data(contentsOf: first) != Data(contentsOf: second))
        #expect((5.0...8.0).contains(gate.duration) && gate.duration < post.duration)
        #expect(gate.numberOfChannels == 1)
    }

    @Test func theCrowdIsThereFromTheGateAndBuildsToTheWire() {
        // In before the bell, up with it for the break, then never quieter than it was in the gate.
        #expect(RaceAudio.gateCrowd >= 0.2)
        #expect(RaceAudio.crowd(run: 0, elapsed: 0) >= 0.5)
        #expect(RaceAudio.crowd(run: 0, elapsed: 0) > RaceAudio.crowd(run: 0.08, elapsed: 6))
        var last = 0.0
        for step in 0...40 {
            let run = 0.1 + 0.9 * Double(step) / 40
            let level = RaceAudio.crowd(run: run, elapsed: 8 + 80 * run)
            #expect(level >= last && level >= 0.3 && level <= 1)
            last = level
        }
        #expect(RaceAudio.crowd(run: 1, elapsed: 90) == 1 && RaceAudio.crowd(run: 0.5, elapsed: 45) < 0.5)
    }

    @Test func aTightRaceComesDownToTheWire() throws {
        // How far clear the winner is at the line, as the race is drawn.
        func margin(_ result: RaceResult) -> Double {
            let timeline = RaceTimeline(result: result, courseLength: 240)
            let places = timeline.distances(at: timeline.duration)
            return places[result.winnerIndex] - (places.enumerated().filter { $0.offset != result.winnerIndex }.map(\.element).max() ?? 0)
        }
        let config = RaceConfig(goatCount: 6)
        var loose = 0.0, tight = 0.0, widest = 0.0
        var winners: Set<Int> = []
        for _ in 0..<40 {
            let plain = Rigging.race(config: config, winner: nil)
            #expect(plain.rigNote == nil)
            loose += margin(plain)
            let close = Rigging.race(config: config, winner: nil, tight: true)
            #expect(close.rigNote == "tight race")
            #expect(margin(close) >= 0)   // still a winner, and nobody else on the line
            tight += margin(close)
            widest = max(widest, margin(close))
            winners.insert(close.winnerIndex)
            // It is still an ordinary race off the dice: its seed runs it again exactly.
            var rng = SeededRNG(seed: close.seed)
            #expect(RaceEngine(config: config).simulate(rng: &rng).rolls == close.rolls)
        }
        // Scene units, where a furlong between two goats is three: a tight race is won by well under a furlong.
        #expect(tight / 40 < 0.5 * loose / 40, "tight \(tight / 40) against \(loose / 40)")
        #expect(tight / 40 < 1.0 && widest < 3.0)
        #expect(winners.count >= 4)   // and it does not choose who wins: over forty races most of the field has
        // With a goat chosen, that goat still wins, and closely.
        for goat in [0, 3, 5] {
            let fixed = Rigging.race(config: config, winner: goat, tight: true, note: "fixed")
            #expect(fixed.winnerIndex == goat && fixed.rigNote == "fixed; tight race" && margin(fixed) < 3.0)
        }
        #expect(Rigging.race(config: config, winner: 2, note: "fixed").rigNote == "fixed")

        // It is one of the night's settings: a bartender can turn it on, and the race that runs is a tight one.
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        let coordinator = AppCoordinator(history: RaceHistory(filename: "test-history-\(UUID().uuidString).json"), settings: store, room: room)
        let api = SettingsAPI(store: store, room: room)
        #expect(!store.settings.tightRace)
        let night = try json(api.respond(to: request("PATCH", "/api/night", code: store.staffCode, body: #"{"tightRace":true}"#), from: "s"))
        #expect(night["tightRace"] as? Bool == true && store.settings.tightRace)
        coordinator.startRace()
        guard case .racing(let run) = coordinator.phase else { Issue.record("the race should be running"); return }
        #expect(run.rigNote == "tight race" && margin(run) < 3.0)
        #expect(try JSONDecoder().decode(RaceSettings.self, from: JSONEncoder().encode(store.settings)).tightRace)
        #expect(try !JSONDecoder().decode(RaceSettings.self, from: Data("{}".utf8)).tightRace)
        #expect(SettingsWebPage.html.contains("id=\"raceTight\""))
    }

    @Test func aWinnersCouponCanBeScanned() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        let api = SettingsAPI(store: store, room: room)
        func get(_ path: String, host: String? = "192.168.145.110:4628", method: String = "GET") -> HTTPResponse {
            api.respond(to: HTTPRequest(method: method, path: path, headers: host.map { ["host": $0] } ?? [:], body: Data()), from: "g")
        }

        // What the code on a winner's phone says: the staff page's address for that coupon.
        #expect(SettingsAPI.couponLink("K7WQ2M", host: "192.168.145.110:4628") == "HTTP://192.168.145.110:4628/R/K7WQ2M")
        #expect(SettingsAPI.couponLink("K7WQ2M", host: "goat-tv.local:4628") == "HTTP://GOAT-TV.LOCAL:4628/R/K7WQ2M")
        for host in [nil, "", "evil.example/x?", "a b", "<script>", String(repeating: "a", count: 90)] as [String?] {
            #expect(SettingsAPI.couponLink("K7WQ2M", host: host) == nil)
        }
        #expect(SettingsAPI.couponLink("K7WQ2O", host: "10.0.0.1") == nil)   // no letter O in a coupon code
        #expect(PickRoom.isCouponCode("K7WQ2M") && !PickRoom.isCouponCode("k7wq2m") && !PickRoom.isCouponCode("K7WQ2") && !PickRoom.isCouponCode("K7WQ2M2"))

        // The picture of it: served to anybody, for any code of the right shape, so it gives nothing away.
        let picture = get("/coupon/K7WQ2M.png")
        #expect(picture.status == 200 && picture.contentType == "image/png")
        #expect(picture.body.prefix(4) == Data([0x89, 0x50, 0x4E, 0x47]))
        #expect(get("/coupon/k7wq2m.png").body == picture.body)
        #expect(get("/coupon/ZZZZZZ.png").status == 200)
        for path in ["/coupon/K7WQ2O.png", "/coupon/.png", "/coupon/K7WQ2M", "/coupon/K7WQ2M22.png", "/coupon/../office.png"] {
            #expect(get(path).status == 404, "\(path)")
        }
        #expect(get("/coupon/K7WQ2M.png", host: nil).status == 400)
        #expect(get("/coupon/K7WQ2M.png", method: "POST").status == 405)

        // Where it sends the phone that scans it: the staff page, which still wants a code before it does anything.
        let page = get("/R/K7WQ2M")
        #expect(page.status == 200 && page.contentType.hasPrefix("text/html"))
        #expect(page.body == Data(SettingsWebPage.html.utf8) && get("/r/k7wq2m").body == page.body)
        #expect(get("/r/nothing").status == 404 && get("/r/").status == 404)
        #expect(api.respond(to: request("POST", "/api/coupons/redeem", body: #"{"code":"K7WQ2M"}"#), from: "g").status == 401)

        // The staff page reads that picture with its own reader: run here as the phone's browser would run it.
        let html = SettingsWebPage.html
        #expect(html.contains("var GoatQR") && !html.contains("/*QR-READER*/"))
        #expect(html.contains("id=\"scanGo\"") && html.contains("capture=\"environment\"") && html.contains("id=\"tabWinners\"") && html.contains("id=\"tabSettings\""))
        #expect(html.contains("body.bartender.tab-winners main > section.settingsTab"))
        let js = try #require(JSContext())
        js.evaluateScript(QRReaderScript.js)
        #expect(js.exception == nil)
        func read(_ png: Data) throws -> String? {
            let image = try #require(UIImage(data: png)?.cgImage)
            let w = image.width, h = image.height
            var pixels = [UInt8](repeating: 0, count: w * h)
            let context = try #require(CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                                 bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            js.setObject(pixels.map { Int($0) }, forKeyedSubscript: "pixels" as NSString)
            let said = try #require(js.evaluateScript("GoatQR.read(Uint8ClampedArray.from(pixels), \(w), \(h))"))
            #expect(js.exception == nil)
            return said.isNull || said.isUndefined ? nil : said.toString()
        }
        for (code, host) in [("K7WQ2M", "192.168.145.110:4628"), ("ABCDEF", "10.0.0.2:4628"), ("Z9Y8X7", "255.255.255.255:65535"), ("QRSTUV", "goat-races-tv.local:4628")] {
            let png = get("/coupon/\(code).png", host: host).body
            #expect(try read(png) == "HTTP://\(host.uppercased())/R/\(code)")
        }
        // The codes the TV shows read too, and a picture with no code in it reads as nothing.
        let office = try #require(QRCode.image(for: "http://192.168.145.110:4628/office#123456")?.pngData())
        #expect(try read(office) == "http://192.168.145.110:4628/office#123456")
        #expect(try read(VenueLogo.png(for: store.settings.venue)) == nil)

        // The winner's own page shows the code, and only on a coupon that can still be used.
        #expect(PlayerWebPage.html.contains("'/coupon/' + encodeURIComponent(coupon.code) + '.png'"))
    }

    @Test func thePicksCanDecideTheWinner() throws {
        var rng = SystemRandomNumberGenerator()
        // Number 3 has one pick, number 1 has two, number 5 has four; 2, 4 and 6 have none.
        let picks = [1, 1, 3, 5, 5, 5, 5]
        for _ in 0..<40 {
            #expect(Rigging.winner(by: .fewest, picks: picks, using: &rng) == 3)   // never a goat nobody picked
            #expect(Rigging.winner(by: .most, picks: picks, using: &rng) == 5)
            #expect(Rigging.winner(by: .middle, picks: picks, using: &rng) == 1)
        }
        #expect(Rigging.winner(by: .none, picks: picks, using: &rng) == nil)
        for rule in RaceSettings.PickFix.allCases { #expect(Rigging.winner(by: rule, picks: [], using: &rng) == nil) }
        #expect(Rigging.winner(by: .middle, picks: [4, 4], using: &rng) == 4)
        // Level on picks: chance splits them, and both get their turn.
        var tied: Set<Int> = [], middles: Set<Int> = []
        for _ in 0..<200 {
            tied.insert(try #require(Rigging.winner(by: .fewest, picks: [2, 6, 4, 4], using: &rng)))
            middles.insert(try #require(Rigging.winner(by: .middle, picks: [1, 2, 2, 3, 3, 3, 4, 4, 4, 4], using: &rng)))
        }
        #expect(tied == [2, 6])
        #expect(middles == [2, 3])   // four goats picked: one of the two in the middle

        // In a race: phones pick, the race goes off, and the number with the fewest picks wins it.
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        let coordinator = AppCoordinator(history: RaceHistory(filename: "test-history-\(UUID().uuidString).json"), settings: store, room: room)
        let api = SettingsAPI(store: store, room: room)
        let admin = store.accessCode, bartender = store.staffCode
        func staff(_ method: String, _ path: String, body: String = "", code: String? = nil) throws -> [String: Any] {
            try json(api.respond(to: request(method, path, code: code ?? bartender, body: body), from: "s"))
        }
        func phone(_ id: Int) -> String { "p" + String(repeating: "0", count: 15) + String(format: "%04d", id) }
        func back(_ numbers: [Int]) {
            for (index, number) in numbers.enumerated() {
                #expect(room.pick(player: phone(index), address: "10.0.0.\(index + 1)", number: number, round: room.round) == nil)
            }
        }
        func goatViews(_ response: HTTPResponse) throws -> [[String: Any]] { try #require(try json(response)["goats"] as? [[String: Any]]) }

        // Off: guests see how the picks stand, as before.
        coordinator.callToPost()
        back([2, 2, 7])
        var seen = try goatViews(api.respond(to: request("GET", "/api/game", player: phone(0)), from: "10.0.0.1"))
        #expect(seen.first { $0["number"] as? Int == 2 }?["backers"] as? Int == 2)

        // A bartender turns it on; it is not one of the odd ones out.
        #expect(try staff("PATCH", "/api/night", body: #"{"byPicks":"fewest"}"#)["byPicks"] as? String == "fewest")
        #expect(api.respond(to: request("PATCH", "/api/night", code: bartender, body: #"{"byPicks":"nobody"}"#), from: "s").status == 400)
        #expect(store.settings.byPicks == .fewest)
        // Guests no longer see the counts, so nobody can pick the least-backed goat on purpose. Staff do.
        seen = try goatViews(api.respond(to: request("GET", "/api/game", player: phone(0)), from: "10.0.0.1"))
        #expect(seen.count == 8 && seen.allSatisfy { $0["backers"] == nil || $0["backers"] is NSNull })
        #expect(seen.allSatisfy { $0["name"] is String })   // the numbers and names stay up: nothing is redealt
        let race = try staff("GET", "/api/race")
        #expect(race["byPicks"] as? String == "Fewest picks wins" && race["numbersHidden"] as? Bool == false)
        let runners = try #require(race["goats"] as? [[String: Any]])
        #expect(runners.first { $0["number"] as? Int == 2 }?["picks"] as? Int == 2)

        let field = coordinator.lineup
        coordinator.startRace()
        guard case .racing(let result) = coordinator.phase else { Issue.record("the race should be running"); return }
        #expect(result.winnerNumber == 7)
        #expect(coordinator.lineup == field)
        #expect(result.rigNote == "by the picks: fewest picks wins (#7 had 1 of 3)")
        coordinator.raceFinishedAnimating(result: result)
        #expect(room.lastWinners == 1)

        // Most picks, with a character rigged to always win as well: the picks outrank the odds.
        coordinator.returnToReady()
        var next = store.settings
        next.byPicks = .most
        next.cast[0].odds = .alwaysWins
        store.settings = next.sanitized()
        coordinator.settingsChanged(from: RaceSettings(), to: store.settings)
        coordinator.callToPost()
        back([4, 4, 4, 1, 6])
        coordinator.startRace()
        guard case .racing(let crowd) = coordinator.phase else { Issue.record("the race should be running"); return }
        #expect(crowd.winnerNumber == 4)
        coordinator.raceFinishedAnimating(result: crowd)
        #expect(room.lastBackers == 3)

        // A goat fixed for this one race comes before the picks.
        coordinator.returnToReady()
        next = store.settings
        next.cast[0].odds = .fair
        store.settings = next.sanitized()
        coordinator.settingsChanged(from: RaceSettings(), to: store.settings)
        coordinator.callToPost()
        back([3, 3, 5])
        let chosen = try #require(coordinator.lineup.first { $0.number == 1 }).name
        #expect(room.fix(winner: chosen))
        coordinator.startRace()
        guard case .racing(let fixed) = coordinator.phase else { Issue.record("the race should be running"); return }
        #expect(coordinator.lineup[fixed.winnerIndex].name == chosen)
        coordinator.raceFinishedAnimating(result: fixed)

        // Nobody picked: the dice decide, and nothing is marked as fixed.
        coordinator.returnToReady()
        coordinator.callToPost()
        coordinator.startRace()
        guard case .racing(let open) = coordinator.phase else { Issue.record("the race should be running"); return }
        #expect(open.rigNote == nil)

        // The setting survives a save, a profile's JSON and the admin page, and old settings read as off.
        let saved = try JSONDecoder().decode(RaceSettings.self, from: JSONEncoder().encode(store.settings))
        #expect(saved.byPicks == .most)
        #expect(try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"byPicks":"sideways"}"#.utf8)).byPicks == .none)
        #expect(try JSONDecoder().decode(RaceSettings.self, from: Data("{}".utf8)).byPicks == .none)
        let whole = try staff("PATCH", "/api/settings", body: #"{"byPicks":"middle"}"#, code: admin)
        #expect((whole["settings"] as? [String: Any])?["byPicks"] as? String == "middle")
        #expect(((whole["catalog"] as? [String: Any])?["pickFixes"] as? [[String: Any]])?.count == 4)
        #expect(SettingsWebPage.html.contains("Winner by the picks") && PlayerWebPage.html.contains("goat.backers == null"))
    }

    @Test func theBartenderCodeRunsTheNightAndOpensNothingElse() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        let coordinator = AppCoordinator(history: RaceHistory(filename: "test-history-\(UUID().uuidString).json"), settings: store, room: room)
        let api = SettingsAPI(store: store, room: room)
        let admin = store.accessCode, bartender = store.staffCode
        #expect(bartender.count == 6 && bartender != admin)
        // Both codes are kept between launches.
        let again = SettingsStore(defaults: defaults)
        #expect(again.accessCode == admin && again.staffCode == bartender)
        func ask(_ method: String, _ path: String, code: String, body: String = "") -> HTTPResponse {
            api.respond(to: request(method, path, code: code, body: body), from: "p")
        }

        // Everything about the place stays shut to the bartender code, and says why.
        for (method, path) in [("GET", "/api/settings"), ("PUT", "/api/settings"), ("PATCH", "/api/settings"), ("GET", "/api/contacts"),
                               ("GET", "/api/contacts.csv"), ("POST", "/api/contacts/clear"), ("POST", "/api/contacts/remove"),
                               ("PUT", "/api/logo"), ("POST", "/api/venue/new")] {
            let refused = ask(method, path, code: bartender, body: "{}")
            #expect(refused.status == 403, "\(method) \(path) should need the admin code")
            #expect(String(decoding: refused.body, as: UTF8.self).contains("admin code"))
        }
        #expect(store.settings == RaceSettings())
        #expect(ask("GET", "/api/settings", code: admin).status == 200)

        // The night is open to it: the race, the coupons, and the next race's settings.
        #expect(ask("GET", "/api/race", code: bartender).status == 200)
        #expect(ask("GET", "/api/coupons", code: bartender).status == 200)
        #expect(ask("POST", "/api/coupons/redeem", code: bartender, body: #"{"code":"NOSUCH"}"#).status != 403)
        var night = try json(ask("GET", "/api/night", code: bartender))
        #expect(night["role"] as? String == "bartender" && night["goats"] as? Int == 8 && night["pickMinutes"] as? Int == 2)
        #expect(try json(ask("GET", "/api/night", code: admin))["role"] as? String == "admin")
        // It is told the choices and nothing more: no cast, no odds, no codes, no key.
        #expect(Set(night.keys) == ["role", "event", "goats", "raceSeconds", "pickMinutes", "raceEveryMinutes", "prize", "heckling", "showDice",
                                    "byPicks", "tightRace", "entry", "entries", "pickKind", "places", "lesserPrizes", "pickKinds",
                                              "prizes", "fields", "lengths", "pickTimes", "pickFixes"])
        let text = String(decoding: ask("GET", "/api/night", code: bartender).body, as: UTF8.self)
        #expect(!text.contains(admin) && !text.contains(bartender))

        let saved = try #require((night["prizes"] as? [String])?.last)
        night = try json(ask("PATCH", "/api/night", code: bartender,
                             body: #"{"goats":6,"raceSeconds":45,"pickMinutes":1,"heckling":false,"showDice":true,"prize":"\#(saved.uppercased())"}"#))
        #expect(night["goats"] as? Int == 6 && night["raceSeconds"] as? Int == 45 && night["pickMinutes"] as? Int == 1)
        #expect(night["heckling"] as? Bool == false && night["showDice"] as? Bool == true && night["prize"] as? String == saved)
        #expect(store.settings.rules.goats == 6 && store.settings.prizeHeadline == saved && !store.settings.heckling)
        coordinator.settingsChanged(from: RaceSettings(), to: store.settings)
        #expect(coordinator.lineup.count == 6)

        // Only what is on the lists: no prize of its own, no field of forty, and nothing slipped in beside them.
        let before = store.settings
        #expect(ask("PATCH", "/api/night", code: bartender, body: #"{"prize":"Free bar all night"}"#).status == 400)
        #expect(ask("PATCH", "/api/night", code: bartender, body: #"{"goats":40}"#).status == 400)
        #expect(ask("PATCH", "/api/night", code: bartender, body: #"{"pickMinutes":7}"#).status == 400)
        #expect(ask("PATCH", "/api/night", code: bartender, body: #"{"raceSeconds":5}"#).status == 400)
        #expect(ask("PATCH", "/api/night", code: bartender, body: #"{"goats":7,"cast":[],"onePickPerAddress":false,"rules":{"prizesPerRace":50}}"#).status == 200)
        var expected = before
        expected.rules.goats = 7
        #expect(store.settings == expected)

        // It calls and starts the race like the admin code does.
        #expect(ask("POST", "/api/race", code: bartender, body: #"{"action":"start"}"#).status == 200)
        coordinator.tick()
        #expect(coordinator.phase == .ready)

        // A new bartender code shuts the old one out and leaves the admin code alone; wrong codes are still wrong.
        store.newStaffCode()
        #expect(store.staffCode != bartender && store.staffCode != admin && store.accessCode == admin)
        #expect(ask("GET", "/api/night", code: bartender).status == 401)
        #expect(ask("GET", "/api/night", code: store.staffCode).status == 200)
        #expect(ask("GET", "/api/night", code: "").status == 401)
        let page = SettingsWebPage.html
        #expect(page.contains("/api/night") && page.contains("body.bartender") && page.contains("Race night"))
        #expect(!page.contains(admin) && !page.contains(store.staffCode))
    }

    @Test func theStaffPageHasANextRaceCard() {
        #expect(PlayerWebPage.html.contains("Next race soon"))
        let page = SettingsWebPage.html
        for piece in ["Next race", "raceGo", "/api/race", "Call to the post", "Start the race now", "Call the next race to the post", "Fix this race for",
                      "Time to pick", "Jokes and roasts in the call", "Updated from the TV"] {
            #expect(page.contains(piece), "the staff page should have \(piece)")
        }
    }

    @Test func theVenueIsOnThePageGuestsSeeAndOnlyStaffCanChangeIt() throws {
        try make({ $0.venue.name = "Salty Dog Saloon"; $0.venue.accent = "#17A7A0"; $0.venue.logo = .lettered }) { store, _, api in
            let state = try json(api.respond(to: request("GET", "/api/game"), from: "p"))
            #expect(state["venue"] as? String == "Salty Dog Saloon")
            #expect(state["accent"] as? String == "#17A7A0")

            let logo = api.respond(to: request("GET", "/logo.png"), from: "p")
            #expect(logo.status == 200)
            #expect(logo.contentType == "image/png")
            #expect(logo.body.starts(with: [0x89, 0x50, 0x4E, 0x47]))

            #expect(api.respond(to: request("PUT", "/api/logo", body: "junk"), from: "p").status == 401)
            #expect(api.respond(to: request("PUT", "/api/logo", code: store.accessCode, body: "junk"), from: "staff").status == 400)
            #expect(store.settings.venue.logo == .lettered)

            #expect(api.respond(to: request("POST", "/api/venue/new", body: "{\"name\":\"Evil Twin\"}"), from: "p").status == 401)
            #expect(store.settings.venue.name == "Salty Dog Saloon")
            #expect(api.respond(to: request("POST", "/api/venue/new", code: store.accessCode, body: "{\"name\":\"  \"}"), from: "staff").status == 400)
            let made = api.respond(to: request("POST", "/api/venue/new", code: store.accessCode, body: "{\"name\":\"<b>Tiki Hut</b>\"}"), from: "staff")
            #expect(made.status == 200)
            #expect(store.settings.venue.name == "<b>Tiki Hut</b>")   // kept as text; every screen shows it as text
            #expect(store.settings.cast.isEmpty)

            // Another venue cannot put the house venue's logo up, whatever it posts.
            let sneaky = api.respond(to: request("PATCH", "/api/settings", code: store.accessCode, body: "{\"venue\":{\"name\":\"Tiki Hut\",\"logo\":\"house\"}}"), from: "staff")
            #expect(sneaky.status == 200)
            #expect(store.settings.venue.logo == .lettered)

            // The catalog tells the staff page what it can offer.
            let catalog = try #require(try json(made)["catalog"] as? [String: Any])
            #expect((catalog["palettes"] as? [Any])?.count == Venue.palettes.count)
            #expect((catalog["spots"] as? [Any])?.count == RaceSettings.places.count)
            #expect(catalog["defaultPrize"] as? String == "$25 Gift Card")
        }
    }
}

struct PrizeTests {

    private func json(_ response: HTTPResponse) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
    }

    @Test func thePrizeIsPickedFromAListOrTyped() {
        var settings = RaceSettings()
        #expect(settings.prizeChoices.first == RaceSettings.defaultPrize)
        #expect(settings.prizeChoices == [RaceSettings.defaultPrize] + RaceSettings.starterPrizes)

        settings.choosePrize("Free Dessert")
        #expect(settings.prizeHeadline == "Free Dessert")
        #expect(settings.prizes == RaceSettings.starterPrizes)      // choosing does not change the list

        settings.choosePrize("  Bucket   of Wings ", keep: true)     // typing a new one keeps it
        #expect(settings.prizeHeadline == "Bucket of Wings")
        #expect(settings.prizes.last == "Bucket of Wings")
        settings.choosePrize("bucket of wings", keep: true)
        #expect(settings.prizes.filter { $0.lowercased() == "bucket of wings" }.count == 1)

        settings.choosePrize("   ")                                   // nothing typed changes nothing
        #expect(settings.prizeHeadline == "bucket of wings")

        settings.choosePrize(RaceSettings.defaultPrize.uppercased(), keep: true)   // the standing prize is never a copy on the list
        #expect(settings.prize == "")
        #expect(settings.prizeHeadline == RaceSettings.defaultPrize)

        settings.choosePrize("Free Dessert")
        settings.removePrize("free dessert")                          // removing the one in use falls back
        #expect(settings.prizeHeadline == RaceSettings.defaultPrize)
        #expect(!settings.prizeChoices.contains("Free Dessert"))

        // A prize set some other way (the API, an old profile) is still offered.
        settings.prize = "Mystery Box"
        #expect(settings.prizeChoices.last == "Mystery Box")
    }

    @Test func thePrizeListIsKeptWithinReason() throws {
        var raw = RaceSettings()
        raw.prizes = ["  Free\tFries ", "free fries", "", String(repeating: "x", count: 80)] + (1...30).map { "Prize \($0)" }
        let clean = raw.sanitized()
        #expect(clean.prizes.count == RaceSettings.maxPrizes)
        #expect(clean.prizes[0] == "Free Fries")
        #expect(clean.prizes[1].count == RaceSettings.maxPrizeLength)
        #expect(clean.sanitized() == clean)
        #expect(RaceSettings().sanitized() == RaceSettings())

        // Settings saved before there was a list get the starter list, and keep their prize.
        let old = try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"prize":"Free Nachos"}"#.utf8))
        #expect(old.prizes == RaceSettings.starterPrizes)
        #expect(old.prizeChoices.contains("Free Nachos"))
    }

    @Test func aRaceKeepsThePrizeItStartedWith() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        store.settings.rules.signup = .off
        let coordinator = AppCoordinator(history: RaceHistory(filename: "test-history-\(UUID().uuidString).json"), settings: store, room: room)
        coordinator.callToPost()
        let api = SettingsAPI(store: store, room: room)
        let phones = (1...8).map { String(format: "%032x", $0) }
        store.settings.onePickPerAddress = false
        store.settings.choosePrize("Free Appetizer")

        // On the start screen a change shows at once.
        var state = try json(api.respond(to: HTTPRequest(method: "GET", path: "/api/game", headers: [:], body: Data()), from: "p", now: Date()))
        #expect(state["prize"] as? String == "Free Appetizer")
        #expect(room.prize == nil)

        for (index, phone) in phones.enumerated() {
            #expect(room.pick(player: phone, address: nil, number: index + 1, round: room.round) == nil)
        }
        coordinator.startRace()
        #expect(room.prize == "Free Appetizer")

        // Staff change it while the goats are running: this race is still for what it started with.
        store.settings.choosePrize("Free Dessert")
        state = try json(api.respond(to: HTTPRequest(method: "GET", path: "/api/game", headers: [:], body: Data()), from: "p", now: Date()))
        #expect(state["prize"] as? String == "Free Appetizer")
        guard case .racing(let result) = coordinator.phase else {
            Issue.record("the race should be running")
            return
        }
        coordinator.raceFinishedAnimating(result: result)
        #expect(room.coupons.count == 1)
        #expect(room.coupons.first?.prize == "Free Appetizer")

        // The next race is for the new one.
        coordinator.returnToReady()
        #expect(room.prize == nil)
        state = try json(api.respond(to: HTTPRequest(method: "GET", path: "/api/game", headers: [:], body: Data()), from: "p", now: Date()))
        #expect(state["prize"] as? String == "Free Dessert")
    }

    @Test func theStaffPageGetsThePrizeList() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let api = SettingsAPI(store: store, room: PickRoom())
        let headers = ["x-access-code": store.accessCode]
        let body = Data(#"{"prize":"Free Dessert","prizes":["Free Dessert","Mug Club Mug","mug club mug"]}"#.utf8)
        let saved = api.respond(to: HTTPRequest(method: "PATCH", path: "/api/settings", headers: headers, body: body), from: "staff", now: Date())
        #expect(saved.status == 200)
        let catalog = try #require(try json(saved)["catalog"] as? [String: Any])
        #expect(catalog["prize"] as? String == "Free Dessert")
        #expect(catalog["prizes"] as? [String] == [RaceSettings.defaultPrize, "Free Dessert", "Mug Club Mug"])
        #expect(store.settings.prizes == ["Free Dessert", "Mug Club Mug"])
    }
}

struct SceneryTests {

    private func spot(_ id: String) throws -> Scenery.Spot { try #require(Scenery.spot(id)) }

    @Test func theCourseStartsAsItAlwaysWas() throws {
        let settings = RaceSettings()
        #expect(Scenery.spots.count == 8)
        #expect(Set(Scenery.spots.map(\.id)).count == 8)
        for spot in Scenery.spots {
            #expect(Scenery.kind(at: spot, in: settings)?.id == spot.home)
            #expect(Scenery.kind(spot.home) != nil)
        }
        #expect(Scenery.lettering(at: try spot("Iggys"), in: settings) == Venue.Sign(title: "IGGY'S", subtitle: "DOUGHBOYS & CHOWDER HOUSE"))
        #expect(Scenery.lettering(at: try spot("Towers"), in: settings) == nil)        // no sign on the towers
        #expect(Scenery.lettering(at: try spot("Market"), in: settings) == nil)        // the market carries the logo instead
        #expect(Scenery.summary(of: try spot("CharlieOs"), in: settings) == "Tavern · CHARLIE O'S")
        // The spots run down the course in order, and every kind with a sign has a way to letter it.
        #expect(Scenery.spots.map(\.x) == Scenery.spots.map(\.x).sorted())
        for kind in Scenery.kinds where kind.hasSign {
            #expect(SceneTextures.placeSigns.contains { $0.anchor == kind.id && Double($0.width) == kind.signWidth }, "no sign style for \(kind.id)")
        }
    }

    @Test func anyBuildingCanStandOnAnySpotItFits() throws {
        var settings = RaceSettings()
        let lot = try spot("Iggys")
        Scenery.stand("Brewery", on: lot, in: &settings)
        settings = settings.sanitized()
        #expect(Scenery.kind(at: lot, in: settings)?.id == "Brewery")
        // A different kind of place says what it is, not what used to be here.
        #expect(Scenery.lettering(at: lot, in: settings) == Venue.Sign(title: "THE BREWERY", subtitle: "TAPROOM  •  TOURS"))
        settings.venue.signs["Iggys"] = Venue.Sign(title: "Hop Yard", subtitle: "open late")
        #expect(Scenery.lettering(at: lot, in: settings) == Venue.Sign(title: "Hop Yard", subtitle: "OPEN LATE"))
        settings.venue.signs["Iggys"] = Venue.Sign(title: "", subtitle: "Trivia Tuesdays")
        #expect(Scenery.lettering(at: lot, in: settings) == Venue.Sign(title: "THE BREWERY", subtitle: "TRIVIA TUESDAYS"))

        // The same kind can stand in two places, and going back to a spot's own building is the default again.
        Scenery.stand("Brewery", on: try spot("BobbyGs"), in: &settings)
        Scenery.stand("ClamShack", on: lot, in: &settings)
        #expect(settings.venue.buildings == ["BobbyGs": "Brewery"])

        // A sign-less landmark can go on the street, and a bar on the point.
        Scenery.stand("Lighthouse", on: try spot("Towers"), in: &settings)
        Scenery.stand("Tavern", on: try spot("Lighthouse"), in: &settings)
        #expect(Scenery.lettering(at: try spot("Towers"), in: settings) == nil)
        #expect(Scenery.lettering(at: try spot("Lighthouse"), in: settings)?.title == "THE TAVERN")

        // The market hall only fits the square at the finish, the towers only the street.
        let before = settings
        Scenery.stand("Market", on: lot, in: &settings)
        Scenery.stand("Towers", on: try spot("OceanMist"), in: &settings)
        Scenery.stand("Castle", on: lot, in: &settings)
        #expect(settings == before)
        #expect(!Scenery.choices(for: lot).contains { $0.id == "Market" })
        #expect(Scenery.choices(for: lot).first?.id == "ClamShack")
        #expect(Scenery.choices(for: try spot("Market")).first?.id == "Market")
        #expect(!Scenery.choices(for: try spot("Market")).contains { $0.id == "Towers" })

        // Another building at the finish carries the venue's name.
        settings.venue.name = "Salty Dog Saloon"
        Scenery.stand("Tavern", on: try spot("Market"), in: &settings)
        #expect(Scenery.lettering(at: try spot("Market"), in: settings)?.title == "SALTY DOG SALOON")

        // An empty lot.
        Scenery.stand(nil, on: lot, in: &settings)
        #expect(Scenery.kind(at: lot, in: settings) == nil)
        #expect(Scenery.lettering(at: lot, in: settings) == nil)
        #expect(Scenery.summary(of: lot, in: settings) == "Nothing")
        Scenery.stand("Pizzeria", on: lot, in: &settings)
        #expect(Scenery.summary(of: lot, in: settings) == "Pizza parlour · PIZZA")
    }

    @Test func whatStandsWhereIsKeptWithinReason() throws {
        var raw = RaceSettings()
        raw.venue.buildings = ["Iggys": "Castle", "Atlantis": "Tavern", "CharlieOs": "Tavern", "OceanMist": "Towers",
                               "Towers": "Market", "BobbyGs": "Lighthouse", "Market": "Brewery"]
        let clean = raw.sanitized()
        #expect(clean.venue.buildings == ["BobbyGs": "Lighthouse", "Market": "Brewery"])
        #expect(clean.sanitized() == clean)
        // Settings saved before buildings could be moved still load, with everything where it was.
        let old = try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"hiddenPlaces":["Iggys"],"venue":{"name":"Boon Street Market"}}"#.utf8))
        #expect(old.venue.buildings.isEmpty)
        #expect(Scenery.kind(at: try spot("Iggys"), in: old) == nil)
        #expect(Scenery.kind(at: try spot("Towers"), in: old)?.id == "Towers")
    }

    @Test func theStaffPageCanRearrangeTheCourse() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let api = SettingsAPI(store: store, room: PickRoom())
        let body = Data(#"{"hiddenPlaces":["Towers"],"venue":{"buildings":{"Iggys":"Pizzeria","OceanMist":"Market"},"signs":{"Iggys":{"title":"Sal's","subtitle":""}}}}"#.utf8)
        let saved = api.respond(to: HTTPRequest(method: "PATCH", path: "/api/settings", headers: ["x-access-code": store.accessCode], body: body),
                                from: "staff", now: Date())
        #expect(saved.status == 200)
        #expect(store.settings.venue.buildings == ["Iggys": "Pizzeria"])
        let payload = try #require(try JSONSerialization.jsonObject(with: saved.body) as? [String: Any])
        let catalog = try #require(payload["catalog"] as? [String: Any])
        let spots = try #require(catalog["spots"] as? [[String: Any]])
        #expect(spots.count == Scenery.spots.count)
        let lot = try #require(spots.first { $0["id"] as? String == "Iggys" })
        #expect(lot["kind"] as? String == "Pizzeria")
        #expect(lot["title"] as? String == "PIZZA")            // what the sign would say with nothing typed
        #expect(lot["summary"] as? String == "Pizza parlour · Sal's")
        #expect(lot["hasSign"] as? Bool == true)
        #expect((lot["choices"] as? [[String: Any]])?.first?["id"] as? String == "ClamShack")
        let towers = try #require(spots.first { $0["id"] as? String == "Towers" })
        #expect(towers["kind"] as? String == "")
        #expect(towers["summary"] as? String == "Nothing")
        let water = try #require(spots.first { $0["id"] as? String == "OceanMist" })
        #expect(water["kind"] as? String == "BeachBar")          // the market hall does not fit over the water
    }

    @Test func everyKindOfBuildingHasItsModel() throws {
        let coast = RaceAssets.templates.coast
        for id in Scenery.kinds.map(\.id) + [Scenery.deck] {
            #expect(coast.childNode(withName: "Kind" + id, recursively: true) != nil, "no model for \(id)")
        }
        for kind in Scenery.kinds where kind.hasSign {
            let model = try #require(coast.childNode(withName: "Kind" + kind.id, recursively: true))
            #expect(model.childNode(withName: kind.id + "Sign", recursively: true) != nil, "no sign anchor on \(kind.id)")
        }
        let market = try #require(coast.childNode(withName: "Kind" + Scenery.market, recursively: true))
        #expect(market.childNode(withName: "MarketLogoSign", recursively: true) != nil)
        #expect(market.childNode(withName: "MarketBandSign", recursively: true) != nil)
    }
}

struct RaceLengthTests {

    private func results() -> [RaceResult] {
        (1...30).map { seed in
            var rng = SeededRNG(seed: UInt64(seed) &* 104_729)
            return RaceEngine(config: .standard).simulate(rng: &rng)
        }
    }

    @Test func aRaceRunsAboutAsLongAsTheHouseAsksFor() {
        for result in results() {
            let standard = RaceTimeline(result: result, courseLength: 240).duration
            #expect(RaceTimeline(result: result, courseLength: 240, seconds: 0).duration == standard)
            for seconds in HouseRules.lengthChoices where seconds > 0 {
                let timeline = RaceTimeline(result: result, courseLength: 240, seconds: seconds)
                #expect(timeline.duration >= Double(seconds) * 0.8 - 1e-9)
                #expect(timeline.duration <= Double(seconds) * 1.2 + 1e-9)
                // The same race, only shown faster or slower: the dice's winner is alone on the line.
                let atFinish = timeline.distances(at: timeline.duration)
                #expect(abs(atFinish[result.winnerIndex] - 240) < 1e-6)
                for goat in atFinish.indices where goat != result.winnerIndex {
                    #expect(atFinish[goat] < 240)
                }
                var last = timeline.distances(at: 0)
                var time = 0.0
                while time <= timeline.duration {
                    let now = timeline.distances(at: time)
                    for goat in now.indices { #expect(now[goat] >= last[goat] - 1e-9) }
                    last = now
                    time += timeline.duration / 200
                }
            }
        }
    }

    @Test func theLengthIsKeptWithinReason() throws {
        var rules = HouseRules()
        #expect(rules.raceSeconds == 0)
        rules.raceSeconds = 5
        #expect(rules.sanitized().raceSeconds == RaceTimeline.shortest)
        rules.raceSeconds = 99_999
        #expect(rules.sanitized().raceSeconds == RaceTimeline.longest)
        rules.raceSeconds = -4
        #expect(rules.sanitized().raceSeconds == 0)
        #expect(HouseRules.lengthLabel(0) == "60 to 90 seconds (standard)")
        #expect(HouseRules.lengthLabel(30) == "About 30 seconds")
        #expect(HouseRules.lengthLabel(120) == "About 2 minutes")
        // Rules saved before races had a length still load.
        let old = try JSONDecoder().decode(HouseRules.self, from: Data(#"{"entry":"code","entryCode":"DOG42"}"#.utf8))
        #expect(old.raceSeconds == 0)
    }
}

struct GuestSignupTests {

    private let phone = String(repeating: "a", count: 32)
    private let other = String(repeating: "b", count: 32)

    private func make(_ body: (SettingsStore, PickRoom, GuestList, SettingsAPI) throws -> Void) rethrows {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let room = PickRoom()
        var rng = SystemRandomNumberGenerator()
        room.open(with: Goat.lineup(settings: store.settings, using: &rng))
        let guests = GuestList()
        try body(store, room, guests, SettingsAPI(store: store, room: room, guests: guests))
    }

    private func request(_ method: String, _ path: String, player: String? = nil, code: String? = nil, body: String = "") -> HTTPRequest {
        var headers: [String: String] = [:]
        if let player { headers["x-player"] = player }
        if let code { headers["x-access-code"] = code }
        return HTTPRequest(method: method, path: path, headers: headers, body: Data(body.utf8))
    }

    private func json(_ response: HTTPResponse) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
    }

    @Test func aGuestMustGiveAWayToReachThemAndTickItsBox() {
        let guests = GuestList()
        typealias Form = GuestList.Form
        #expect(guests.signUp(player: phone, form: Form(name: "Pat"), venue: "Boon Street Market") == .nothingGiven)
        #expect(guests.signUp(player: phone, form: Form(email: "pat@example.com"), venue: "V") == .emailNotAgreed)
        #expect(guests.signUp(player: phone, form: Form(phone: "401-555-0123"), venue: "V") == .textNotAgreed)
        // Ticking the other box does not count: each kind of message has its own.
        #expect(guests.signUp(player: phone, form: Form(email: "pat@example.com", textOK: true), venue: "V") == .emailNotAgreed)
        #expect(guests.signUp(player: phone, form: Form(email: "pat@example.com", phone: "401-555-0123", emailOK: true), venue: "V") == .textNotAgreed)
        #expect(guests.signUp(player: phone, form: Form(email: "pat at example", emailOK: true), venue: "V") == .badEmail)
        #expect(guests.signUp(player: phone, form: Form(phone: "555-0123", textOK: true), venue: "V") == .badPhone)
        #expect(guests.signUp(player: "x", form: Form(email: "pat@example.com", emailOK: true), venue: "V") == .badPlayer)
        #expect(guests.contacts.isEmpty)
        #expect(!guests.isSignedUp(phone))

        let when = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(guests.signUp(player: phone, form: Form(name: "  Pat \n O'Neil ", email: " Pat@Example.com ", emailOK: true),
                              venue: "Boon Street Market", now: when) == nil)
        #expect(guests.isSignedUp(phone))
        let saved = guests.contacts[0]
        #expect(saved.name == "Pat O'Neil")
        #expect(saved.email == "Pat@Example.com")
        #expect(saved.phone.isEmpty && saved.textConsentAt == nil && saved.textConsentText.isEmpty)
        #expect(saved.emailConsentAt == when)
        #expect(saved.emailConsentText == GuestList.emailConsent(venue: "Boon Street Market"))
        #expect(saved.venue == "Boon Street Market")
        #expect(saved.hint == "P•••@Example.com")
    }

    @Test func theSameGuestIsOneRowHoweverManyTimesTheySignUp() {
        let guests = GuestList()
        typealias Form = GuestList.Form
        let first = Date(timeIntervalSince1970: 1_800_000_000), later = first.addingTimeInterval(3600)
        guests.signUp(player: phone, form: Form(name: "Pat", email: "pat@example.com", emailOK: true), venue: "V", now: first)
        // Another phone, the same address in other capitals, and now a number as well.
        #expect(guests.signUp(player: other, form: Form(email: "PAT@example.com", phone: "(401) 555-0123", emailOK: true, textOK: true), venue: "V", now: later) == nil)
        #expect(guests.contacts.count == 1)
        let merged = guests.contacts[0]
        #expect(merged.players == [phone, other])
        #expect(merged.name == "Pat")
        #expect(merged.emailConsentAt == first)          // agreed once, at the time they first did
        #expect(merged.phone == "+14015550123")
        #expect(merged.textConsentAt == later)
        #expect(merged.textConsentText.contains("Reply STOP"))
        #expect(merged.hint == "p•••@example.com and •••0123")
        #expect(guests.isSignedUp(other))

        // Asking for their details back takes the whole row, for every phone it was on.
        #expect(guests.forget(player: other))
        #expect(guests.contacts.isEmpty)
        #expect(!guests.isSignedUp(phone))
        #expect(!guests.forget(player: other))
    }

    @Test func whatIsTypedIsCleanedBeforeItIsKept() {
        #expect(GuestList.cleanEmail(" a.b+c@mail.example.co ") == "a.b+c@mail.example.co")
        for bad in ["", "a@b", "@b.com", "a@.com", "a@b.", "a b@c.com", "a@b@c.com", "a@b.c", "a,b@c.com", "<a@b.com>", String(repeating: "a", count: 120) + "@b.com"] {
            #expect(GuestList.cleanEmail(bad) == nil, "\(bad) was taken as an email")
        }
        #expect(GuestList.cleanPhone("401 555 0123") == "+14015550123")
        #expect(GuestList.cleanPhone("1 (401) 555-0123") == "+14015550123")
        #expect(GuestList.cleanPhone("+44 20 7946 0958") == "+442079460958")
        for bad in ["", "555-0123", "011 555 0123", "123 555 0123", "40155501234", "call me", "401555O123", "+1234"] {
            #expect(GuestList.cleanPhone(bad) == nil, "\(bad) was taken as a phone number")
        }
        #expect(GuestList.cleanName("  Mary\u{0007}  Ann\tSmith ") == "Mary Ann Smith")
        #expect(GuestList.cleanName(String(repeating: "x", count: 500)).count == GuestList.maxNameLength)
    }

    @Test func theSpreadsheetCannotBeTurnedAgainstWhoeverOpensIt() {
        let guests = GuestList()
        let when = Date(timeIntervalSince1970: 1_800_000_000)
        guests.signUp(player: phone, form: .init(name: "=HYPERLINK(\"http://x\",\"hi\")", email: "pat@example.com", phone: "4015550123", emailOK: true, textOK: true),
                      venue: "Bob's \"Best\" Bar, Grill", now: when)
        guests.signUp(player: other, form: .init(name: "+1 Sam", email: "sam@example.com", emailOK: true), venue: "V", now: when.addingTimeInterval(60))
        let lines = guests.csv().components(separatedBy: "\r\n")
        #expect(lines[0] == "name,email,email_consent_at,mobile,text_consent_at,signed_up_at,venue,email_consent_wording,text_consent_wording")
        #expect(lines.count == 4 && lines[3].isEmpty)
        #expect(lines[1].hasPrefix("\"'+1 Sam\",\"sam@example.com\","))          // newest first; a leading + is made plain text
        #expect(lines[2].hasPrefix("\"'=HYPERLINK(\"\"http://x\"\",\"\"hi\"\")\",\"pat@example.com\",\"2027-01-15T08:00:00Z\",\"+14015550123\","))
        #expect(lines[2].contains("\"Bob's \"\"Best\"\" Bar, Grill\""))
        #expect(lines[2].contains("Reply STOP"))
        #expect(GuestList.csvField("@SUM(A1)") == "\"'@SUM(A1)\"")
        #expect(GuestList.csvField("-2+3") == "\"'-2+3\"")
        #expect(GuestList.csvField("two\nlines") == "\"two lines\"")
    }

    @Test func theListIsKeptBetweenLaunches() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("contacts-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let guests = GuestList(file: file)
        guests.signUp(player: phone, form: .init(email: "pat@example.com", emailOK: true), venue: "V")
        guests.signUp(player: other, form: .init(phone: "4015550123", textOK: true), venue: "V")
        let again = GuestList(file: file)
        #expect(again.contacts == guests.contacts)
        #expect(again.contacts.count == 2)
        let id = again.contacts[0].id
        #expect(again.remove(id: id))
        #expect(!again.remove(id: id))
        #expect(GuestList(file: file).contacts.count == 1)
        again.removeAll()
        #expect(GuestList(file: file).contacts.isEmpty)
    }

    @Test func aPhoneSignsUpBeforeItCanPick() throws {
        try make { store, room, guests, api in
            #expect(store.settings.rules.signup == .required)          // how a fresh install starts
            var state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(state["signup"] as? String == "required")
            #expect(state["signedUp"] as? Bool == false)
            #expect(state["emailConsent"] as? String == GuestList.emailConsent(venue: store.settings.venue.name))
            #expect((state["textConsent"] as? String)?.contains("Reply STOP") == true)
            #expect(state["privacyLink"] == nil)
            let round = try #require(state["round"] as? Int)
            let pick = "{\"round\":\(round),\"number\":4}"

            let early = api.respond(to: request("POST", "/api/pick", player: phone, body: pick), from: "10.0.0.1")
            #expect(early.status == 403)
            #expect(room.picks.isEmpty)

            // The box has to be ticked; the server does not take the phone's word for the wording.
            let unticked = api.respond(to: request("POST", "/api/signup", player: phone, body: #"{"email":"pat@example.com"}"#), from: "10.0.0.1")
            #expect(unticked.status == 400)
            #expect(try json(unticked)["error"] as? String == GuestList.Refusal.emailNotAgreed.message)
            #expect(api.respond(to: request("POST", "/api/signup", player: phone, body: "nonsense"), from: "10.0.0.1").status == 400)
            #expect(api.respond(to: request("POST", "/api/signup", body: #"{"email":"pat@example.com","emailOK":true}"#), from: "10.0.0.1").status == 400)
            #expect(guests.contacts.isEmpty)

            let body = #"{"name":"Pat","email":"pat@example.com","emailOK":true,"emailConsentText":"anything at all"}"#
            let signed = api.respond(to: request("POST", "/api/signup", player: phone, body: body), from: "10.0.0.1")
            #expect(signed.status == 200)
            state = try json(signed)
            #expect(state["signedUp"] as? Bool == true)
            #expect(state["signedUpAs"] as? String == "p•••@example.com")
            #expect(guests.contacts[0].emailConsentText == GuestList.emailConsent(venue: store.settings.venue.name))
            #expect(api.respond(to: request("POST", "/api/pick", player: phone, body: pick), from: "10.0.0.1").status == 200)
            #expect(room.picks[phone] == 4)
            // Nobody else is signed up by that.
            store.settings.onePickPerAddress = false
            #expect(api.respond(to: request("POST", "/api/pick", player: other, body: pick), from: "10.0.0.1").status == 403)

            // The guest takes their details back: off the list, and signing up is asked again.
            let gone = try json(api.respond(to: request("POST", "/api/signup/forget", player: phone), from: "10.0.0.1"))
            #expect(gone["signedUp"] as? Bool == false)
            #expect(guests.contacts.isEmpty)
        }
    }

    @Test func aGuestGetsInBySigningUpOrWithACodeFromTheBar() throws {
        try make { store, room, guests, api in
            func pick(_ player: String, _ number: Int, code: String? = nil, from address: String) -> HTTPResponse {
                let body = code.map { #"{"round":\#(room.round),"number":\#(number),"code":"\#($0)"}"# } ?? #"{"round":\#(room.round),"number":\#(number)}"#
                return api.respond(to: request("POST", "/api/pick", player: player, body: body), from: address)
            }
            func said(_ response: HTTPResponse) -> String { String(decoding: response.body, as: UTF8.self) }

            // A bartender switches the night to "sign up free, or a code from the bar".
            let bartender = store.staffCode
            var night = try json(api.respond(to: request("PATCH", "/api/night", code: bartender, body: #"{"entry":"either"}"#), from: "s"))
            #expect(night["entry"] as? String == "either" && store.settings.rules.entry == .either)
            let code = try #require(night["entryCode"] as? String)
            #expect(code.count == 4 && code == store.settings.rules.entryCode)
            let names = try #require(night["entries"] as? [[String: Any]]).compactMap { $0["name"] as? String }
            #expect(names == ["Free with sign-up", "Code from the bar (with a purchase)", "Free with sign-up, or a code from the bar", "Paper tickets only"])

            // The guest's phone is told both ways are open, and the sign-up form's wording.
            let view = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(view["entry"] as? String == "either" && view["signup"] as? String == "required" && view["signedUp"] as? Bool == false)
            #expect(view["emailConsent"] is String)

            // Neither signed up nor holding a code: no pick, and it says what to do. A wrong code is no better.
            let neither = pick(phone, 3, from: "10.0.0.1")
            #expect(neither.status == 403 && said(neither).contains("Sign up to play free, or type a code from the bar"))
            #expect(pick(phone, 3, code: " ", from: "10.0.0.1").status == 403)
            let wrong = pick(phone, 3, code: code == "0000" ? "1111" : "0000", from: "10.0.0.1")
            #expect(wrong.status == 403 && said(wrong).contains("not tonight's code"))
            #expect(room.picks.isEmpty)

            // The code from the bar gets a phone in without signing up, and nobody is added to the list.
            #expect(pick(phone, 3, code: code, from: "10.0.0.1").status == 200)
            #expect(room.picks[phone] == 3 && guests.contacts.isEmpty)

            // Signing up gets another phone in without a code.
            #expect(api.respond(to: request("POST", "/api/signup", player: other, body: #"{"name":"Pat","email":"pat@example.com","emailOK":true}"#), from: "10.0.0.2").status == 200)
            #expect(pick(other, 5, from: "10.0.0.2").status == 200)
            #expect(room.picks[other] == 5 && guests.contacts.count == 1)

            // A new code stops the old one, for a phone that has not signed up.
            night = try json(api.respond(to: request("PATCH", "/api/night", code: bartender, body: #"{"newEntryCode":true}"#), from: "s"))
            let fresh = try #require(night["entryCode"] as? String)
            if fresh != code {
                #expect(pick(phone, 4, code: code, from: "10.0.0.1").status == 403)
                #expect(pick(phone, 4, code: fresh, from: "10.0.0.1").status == 200)
            }
            // Too many wrong codes from one phone and it is told to wait; signing up still works from there.
            let third = String(repeating: "c", count: 32)
            var refusals: [Int] = []
            for _ in 0..<12 { refusals.append(pick(third, 2, code: fresh == "9999" ? "8888" : "9999", from: "10.0.0.3").status) }
            #expect(refusals.first == 403 && refusals.last == 429)

            // Code only: the same code, and now everybody needs it (with whatever the sign-up rule says as well).
            night = try json(api.respond(to: request("PATCH", "/api/night", code: bartender, body: #"{"entry":"code"}"#), from: "s"))
            #expect(night["entry"] as? String == "code" && night["entryCode"] as? String == fresh)
            // Free: no code is shown, and none is needed; the house's sign-up rule is back in charge.
            night = try json(api.respond(to: request("PATCH", "/api/night", code: bartender, body: #"{"entry":"phones"}"#), from: "s"))
            #expect(night["entry"] as? String == "phones" && night["entryCode"] == nil)
            #expect(pick(other, 6, from: "10.0.0.2").status == 200)
            #expect(pick(String(repeating: "d", count: 32), 6, from: "10.0.0.4").status == 403)   // not signed up, and sign-up is required
            #expect(api.respond(to: request("PATCH", "/api/night", code: bartender, body: #"{"entry":"vip"}"#), from: "s").status == 400)

            #expect(HouseRules().entryLabel(.phones) == "Free with sign-up")
            var relaxed = HouseRules()
            relaxed.signup = .off
            #expect(relaxed.entryLabel(.phones) == "Free: anyone who scans")
            relaxed.entry = .either
            #expect(relaxed.signupOnPhones == .required && relaxed.sanitized().entryCode.count == 4)
            #expect(PlayerWebPage.html.contains("state.entry === 'either'") && SettingsWebPage.html.contains("id=\"raceCodeNew\""))
        }
    }

    @Test func theOrderOfFinishIsTheOneOnScreenWhenTheWinnerCrosses() {
        var rng = SeededRNG(seed: 20261226)
        var differsFromTheDice = 0
        for goats in [4, 6, 8, 12] {
            for _ in 0..<60 {
                let result = RaceEngine(config: RaceConfig(goatCount: goats, furlongs: RaceConfig.standard.furlongs)).simulate(rng: &rng)
                let placings = result.placings()
                #expect(placings.first == result.winnerIndex && placings.sorted() == Array(0..<goats))
                // Whoever is ahead on screen at the line is ahead in the result, whatever the race length is set to.
                for seconds in [0, 30, 180] {
                    let timeline = RaceTimeline(result: result, courseLength: 800, seconds: seconds)
                    let shown = timeline.distances(at: timeline.duration)
                    for (ahead, behind) in zip(placings, placings.dropFirst()) { #expect(shown[ahead] >= shown[behind] - 1e-6) }
                }
                #expect(result.placings() == placings)
                if placings != result.finishOrder { differsFromTheDice += 1 }
            }
        }
        // The dice go on rolling after the winner is home; the screen stops, and so does the result.
        #expect(differsFromTheDice > 0)
    }

    @Test func anExactaTrifectaOrSuperfectaPaysForAsManyAsAreRightFromTheFront() throws {
        func phone(_ letter: Character) -> String { String(repeating: letter, count: 32) }
        func room(_ kind: RaceSettings.PickKind, lesser: [String], picks: [(Character, [Int])]) -> PickRoom {
            let room = PickRoom()
            var rng = SystemRandomNumberGenerator()
            room.open(with: Goat.lineup(settings: RaceSettings(), using: &rng))
            for (letter, numbers) in picks { #expect(room.pick(player: phone(letter), address: nil, numbers: numbers, round: room.round) == nil) }
            room.close(prize: "Top", kind: kind, lesser: lesser)
            return room
        }
        let picks: [(Character, [Int])] = [("a", [3, 5, 1]), ("b", [3, 5, 2]), ("c", [3, 4, 1]), ("d", [5, 3, 1]), ("e", [3, 5, 1])]

        // Trifecta 3-5-1, with a prize at every level: two hit it, one has the first two, one the winner, one nothing.
        var trifecta = room(.trifecta, lesser: ["Small", "Middle", "Unused"], picks: picks)
        trifecta.settle(winner: 3, prize: "Top", placings: [3, 5, 1, 2, 4, 6])
        func won(_ room: PickRoom, _ letter: Character) -> [String] { room.coupons(for: phone(letter)).map { $0.prize + " / " + ($0.call ?? "-") } }
        #expect(won(trifecta, "a") == ["Top / Trifecta 3-5-1"] && won(trifecta, "e") == ["Top / Trifecta 3-5-1"])
        #expect(won(trifecta, "b") == ["Middle / First two 3-5"])
        #expect(won(trifecta, "c") == ["Small / Winner only 3"])
        #expect(won(trifecta, "d").isEmpty)
        #expect(trifecta.lastPlacings == [3, 5, 1] && trifecta.lastWinners == 4 && trifecta.lastBackers == 4)
        #expect(trifecta.lastPayouts == [PickRoom.Payout(right: 3, name: "Trifecta", prize: "Top", phones: 2, coupons: 2),
                                         PickRoom.Payout(right: 2, name: "First two", prize: "Middle", phones: 1, coupons: 1),
                                         PickRoom.Payout(right: 1, name: "Winner only", prize: "Small", phones: 1, coupons: 1)])
        #expect(trifecta.lastRight == [phone("a"): 3, phone("e"): 3, phone("b"): 2, phone("c"): 1])
        #expect(trifecta.coupons.allSatisfy { $0.goatNumber == 3 })

        // No prize set below the top: only the whole pick wins, and one is drawn when the house says one a level.
        trifecta = room(.trifecta, lesser: ["", "", ""], picks: picks)
        trifecta.settle(winner: 3, prize: "Top", limit: 1, placings: [3, 5, 1, 2, 4, 6])
        #expect(trifecta.coupons.count == 1 && trifecta.coupons[0].prize == "Top" && [phone("a"), phone("e")].contains(trifecta.coupons[0].player))
        #expect(trifecta.lastPayouts == [PickRoom.Payout(right: 3, name: "Trifecta", prize: "Top", phones: 2, coupons: 1)])

        // The same picks in an exacta race: only the first two count, so three phones hit it.
        let exacta = room(.exacta, lesser: ["Small", "Middle", "Unused"], picks: picks.map { ($0.0, Array($0.1.prefix(2))) })
        exacta.settle(winner: 3, prize: "Top", placings: [3, 5, 1, 2, 4, 6])
        #expect(won(exacta, "a") == ["Top / Exacta 3-5"] && won(exacta, "b") == ["Top / Exacta 3-5"] && won(exacta, "e") == ["Top / Exacta 3-5"])
        #expect(won(exacta, "c") == ["Small / Winner only 3"] && won(exacta, "d").isEmpty)
        #expect(exacta.lastPlacings == [3, 5])

        // A superfecta: all four, or it is a lesser level.
        let superfecta = room(.superfecta, lesser: ["Small", "Middle", "Big"], picks: [("a", [3, 5, 1, 2]), ("b", [3, 5, 1, 6]), ("c", [2, 5, 1, 3])])
        superfecta.settle(winner: 3, prize: "Top", placings: [3, 5, 1, 2, 4, 6])
        #expect(won(superfecta, "a") == ["Top / Superfecta 3-5-1-2"] && won(superfecta, "b") == ["Big / First three 3-5-1"] && won(superfecta, "c").isEmpty)

        // A single pick is as it always was: the winner, and nothing said about a call.
        let single = room(.win, lesser: ["Small", "Middle", "Big"], picks: [("a", [3]), ("b", [5])])
        single.settle(winner: 3, prize: "Top", placings: [3, 5, 1, 2, 4, 6])
        #expect(won(single, "a") == ["Top / -"] && won(single, "b").isEmpty && single.lastPlacings == [3])
        #expect(single.lastPayouts == [PickRoom.Payout(right: 1, name: "Winner", prize: "Top", phones: 1, coupons: 1)])

        // What a pick has to be: each goat once, goats that are running, no more than four.
        let open = PickRoom()
        var rng = SystemRandomNumberGenerator()
        open.open(with: Goat.lineup(settings: RaceSettings(), using: &rng))
        #expect(open.pick(player: phone("a"), address: nil, numbers: [3, 3], round: open.round) == .badOrder)
        #expect(open.pick(player: phone("a"), address: nil, numbers: [], round: open.round) == .badOrder)
        #expect(open.pick(player: phone("a"), address: nil, numbers: [1, 2, 3, 4, 5], round: open.round) == .badOrder)
        #expect(open.pick(player: phone("a"), address: nil, numbers: [1, 99], round: open.round) == .noSuchGoat)
        #expect(open.picks.isEmpty && open.orders.isEmpty)
        #expect(open.pick(player: phone("a"), address: nil, numbers: [2, 1], round: open.round) == nil)
        #expect(open.picks[phone("a")] == 2 && open.orders[phone("a")] == [2, 1] && open.backers(of: 2) == 1 && open.backers(of: 1) == 0)

        #expect(RaceSettings.tiers(.trifecta, prize: "Top", lesser: ["Small", "", "Unused"])
                == [RaceSettings.PrizeTier(right: 3, name: "Trifecta", prize: "Top"), RaceSettings.PrizeTier(right: 1, name: "Winner only", prize: "Small")])
        #expect(RaceSettings.tiers(.win, prize: "Top", lesser: ["Small", "Middle", "Big"]) == [RaceSettings.PrizeTier(right: 1, name: "Winner", prize: "Top")])
        // A coupon saved by an older build has no call, and still reads.
        let old = #"[{"code":"ABCDEF","player":"p","prize":"x","goatNumber":1,"goatName":"g","issuedAt":0}]"#
        #expect(try JSONDecoder().decode([Coupon].self, from: Data(old.utf8)).first?.call == nil)
    }

    @Test func theBartenderSetsWhatGuestsPickAndThePhonesFollow() throws {
        try make { store, room, guests, api in
            store.settings.rules.signup = .off
            let bartender = store.staffCode
            func night(_ body: String) -> HTTPResponse { api.respond(to: request("PATCH", "/api/night", code: bartender, body: body), from: "s") }
            func pick(_ player: String, _ body: String, from address: String) -> HTTPResponse {
                api.respond(to: request("POST", "/api/pick", player: player, body: #"{"round":\#(room.round),\#(body)}"#), from: address)
            }
            let prizes = store.settings.prizeChoices
            let small = try #require(prizes.last), top = store.settings.prizeHeadline

            var view = try json(night(#"{"pickKind":"trifecta","lesserPrizes":["\#(small.uppercased())","",""]}"#))
            #expect(view["pickKind"] as? String == "trifecta" && view["places"] as? Int == 3)
            #expect(view["lesserPrizes"] as? [String] == [small, "", ""])   // kept as the saved prize is written
            #expect(store.settings.pickKind == .trifecta && store.settings.lesserPrizes == [small, "", ""])
            #expect((view["pickKinds"] as? [[String: Any]])?.compactMap { $0["id"] as? String } == ["win", "exacta", "trifecta", "superfecta"])
            #expect(night(#"{"pickKind":"quinella"}"#).status == 400)
            #expect(night(#"{"lesserPrizes":["A car","",""]}"#).status == 400)
            #expect(night(#"{"lesserPrizes":[""]}"#).status == 400)
            #expect(store.settings.pickKind == .trifecta && store.settings.lesserPrizes == [small, "", ""])

            // The phone is told what to pick and what each level wins.
            var game = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(game["picking"] as? String == "trifecta" && game["places"] as? Int == 3 && game["pickName"] as? String == "Trifecta")
            let tiers = try #require(game["tiers"] as? [[String: Any]])
            #expect(tiers.compactMap { $0["right"] as? Int } == [3, 1] && tiers.compactMap { $0["prize"] as? String } == [top, small])

            // Three goats, in order, each once. One number (a page from before the change) is told what is wanted.
            let one = pick(phone, #""number":3"#, from: "10.0.0.1")
            #expect(one.status == 400 && String(decoding: one.body, as: UTF8.self).contains("choose 3 goats"))
            #expect(pick(phone, #""numbers":[3,5]"#, from: "10.0.0.1").status == 400)
            #expect(pick(phone, #""numbers":[3,5,5]"#, from: "10.0.0.1").status == 400)
            #expect(room.picks.isEmpty)
            game = try json(pick(phone, #""number":3,"numbers":[3,5,1]"#, from: "10.0.0.1"))
            #expect(game["order"] as? [Int] == [3, 5, 1] && game["pick"] as? Int == 3)
            #expect(pick(other, #""numbers":[3,2,1]"#, from: "10.0.0.2").status == 200)
            // Changing it is the same again.
            #expect(pick(phone, #""numbers":[3,5,2]"#, from: "10.0.0.1").status == 200 && room.orders[phone] == [3, 5, 2])
            #expect(pick(phone, #""numbers":[3,5,1]"#, from: "10.0.0.1").status == 200)

            // Staff still see the picks to win, goat by goat.
            let staff = try json(api.respond(to: request("GET", "/api/race", code: bartender), from: "s"))
            let onThree = (staff["goats"] as? [[String: Any]])?.first { $0["number"] as? Int == 3 }?["picks"] as? Int
            #expect(onThree == 2)

            // The race is run as a trifecta even if the setting changes after the off.
            room.close(prize: top, kind: store.settings.picking, lesser: store.settings.lesserPrizes)
            #expect(night(#"{"pickKind":"win"}"#).status == 200)
            game = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(game["phase"] as? String == "racing" && game["places"] as? Int == 3 && game["order"] as? [Int] == [3, 5, 1])
            room.settle(winner: 3, prize: top, placings: [3, 5, 1, 2, 4, 6])
            game = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(game["phase"] as? String == "finished" && game["placings"] as? [Int] == [3, 5, 1] && game["right"] as? Int == 3 && game["drawn"] as? Bool == true)
            let mine = try #require((game["coupons"] as? [[String: Any]])?.first)
            #expect(mine["prize"] as? String == top && mine["call"] as? String == "Trifecta 3-5-1")
            game = try json(api.respond(to: request("GET", "/api/game", player: other), from: "10.0.0.2"))
            #expect(game["right"] as? Int == 1 && game["drawn"] as? Bool == true)
            #expect(((game["coupons"] as? [[String: Any]])?.first)?["call"] as? String == "Winner only 3")
            let waiting = try json(api.respond(to: request("GET", "/api/coupons", code: bartender), from: "s"))
            #expect((waiting["coupons"] as? [[String: Any]])?.compactMap { $0["call"] as? String }.sorted() == ["Trifecta 3-5-1", "Winner only 3"])

            // A paper-ticket house picks one number whatever the setting says.
            store.settings.pickKind = .superfecta
            #expect(store.settings.picking == .superfecta)
            store.settings.rules.entry = .tickets
            #expect(store.settings.picking == .win)
            // Old settings, saved before there were kinds of pick, are single picks.
            let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(RaceSettings())) as? [String: Any]
            var older = try #require(saved)
            older["pickKind"] = nil; older["lesserPrizes"] = nil
            let read = try JSONDecoder().decode(RaceSettings.self, from: JSONSerialization.data(withJSONObject: older))
            #expect(read.pickKind == .win && read.lesserPrizes == ["", "", ""])
            #expect(PlayerWebPage.html.contains("numbers: numbers") && SettingsWebPage.html.contains("id=\"raceKind\""))
        }
    }

    @Test func theHouseDecidesWhetherSigningUpIsAskedAtAll() throws {
        try make { store, room, guests, api in
            let pick = "{\"round\":\(room.round),\"number\":2}"
            store.settings.rules.signup = .optional
            var state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(state["signup"] as? String == "optional")
            #expect(api.respond(to: request("POST", "/api/pick", player: phone, body: pick), from: "10.0.0.1").status == 200)   // skipping is fine

            store.settings.rules.signup = .off
            state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(state["signup"] as? String == "off")
            #expect(state["signedUp"] == nil && state["textConsent"] == nil)
            #expect(api.respond(to: request("POST", "/api/signup", player: phone, body: #"{"email":"pat@example.com","emailOK":true}"#), from: "10.0.0.1").status == 403)
            #expect(guests.contacts.isEmpty)

            // Paper tickets: nothing to pick on a phone, so nothing to sign up for.
            store.settings.rules.signup = .required
            store.settings.rules.entry = .tickets
            state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(state["signup"] as? String == "off")

            // Settings saved before sign-ups existed ask for one; the three choices survive a round trip.
            let old = try JSONDecoder().decode(HouseRules.self, from: Data(#"{"entry":"phones"}"#.utf8))
            #expect(old.signup == .required)
            for choice in HouseRules.Signup.allCases {
                var rules = HouseRules()
                rules.signup = choice
                #expect(try JSONDecoder().decode(HouseRules.self, from: JSONEncoder().encode(rules)).signup == choice)
            }
        }
    }

    @Test func onlyStaffSeeTheListAndTheyCanTakePeopleOffIt() throws {
        try make { store, _, guests, api in
            let code = store.accessCode
            for (index, name) in ["Pat", "Sam", "Lee"].enumerated() {
                let player = String(format: "%032x", index + 1)
                let body = "{\"name\":\"\(name)\",\"email\":\"\(name.lowercased())@example.com\",\"phone\":\"401555010\(index)\",\"emailOK\":true,\"textOK\":\(index == 0)}"
                let sent = api.respond(to: request("POST", "/api/signup", player: player, body: index == 0 ? body : body.replacingOccurrences(of: ",\"phone\":\"401555010\(index)\"", with: "")), from: "10.0.0.\(index)")
                #expect(sent.status == 200)
            }
            for path in ["/api/contacts", "/api/contacts.csv"] {
                #expect(api.respond(to: request("GET", path), from: "10.0.0.9").status == 401)
                #expect(api.respond(to: request("GET", path, player: phone), from: "10.0.0.9").status == 401)
            }
            #expect(api.respond(to: request("POST", "/api/contacts/clear"), from: "10.0.0.9").status == 401)
            #expect(guests.contacts.count == 3)
            // Nothing a guest's phone is sent carries anybody's details.
            let game = String(decoding: api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.9").body, as: UTF8.self)
            #expect(!game.contains("example.com") && !game.contains("401555"))
            // Nor does the settings profile staff download and pass around.
            let profile = String(decoding: api.respond(to: request("GET", "/api/settings", code: code), from: "staff").body, as: UTF8.self)
            #expect(!profile.contains("example.com") && !profile.contains("401555"))

            let list = try json(api.respond(to: request("GET", "/api/contacts", code: code), from: "staff"))
            #expect(list["count"] as? Int == 3)
            #expect(list["emails"] as? Int == 3)
            #expect(list["phones"] as? Int == 1)
            let latest = try #require(list["latest"] as? [[String: Any]])
            #expect(Set(latest.compactMap { $0["name"] as? String }) == ["Pat", "Sam", "Lee"])

            let sheet = api.respond(to: request("GET", "/api/contacts.csv", code: code), from: "staff")
            #expect(sheet.status == 200)
            #expect(sheet.contentType.hasPrefix("text/csv"))
            #expect(sheet.extraHeaders.contains { $0.0 == "Content-Disposition" && $0.1.contains("attachment") })
            let text = String(decoding: sheet.body.dropFirst(3), as: UTF8.self)
            #expect(Array(sheet.body.prefix(3)) == [0xEF, 0xBB, 0xBF])
            #expect(text.components(separatedBy: "\r\n").count == 5)
            #expect(text.contains("\"pat@example.com\"") && text.contains("\"+14015550100\""))

            let pat = try #require(latest.first { $0["name"] as? String == "Pat" }?["id"] as? String)
            let after = try json(api.respond(to: request("POST", "/api/contacts/remove", code: code, body: "{\"id\":\"\(pat)\"}"), from: "staff"))
            #expect(after["count"] as? Int == 2)
            #expect(api.respond(to: request("POST", "/api/contacts/remove", code: code, body: "{\"id\":\"\(pat)\"}"), from: "staff").status == 404)
            #expect(try json(api.respond(to: request("POST", "/api/contacts/clear", code: code), from: "staff"))["count"] as? Int == 0)
            #expect(guests.contacts.isEmpty)
        }
    }

    @Test func aScriptCannotFillTheListFromOneAddress() throws {
        try make { _, _, guests, api in
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            var statuses: [Int] = []
            for index in 0..<40 {
                let player = String(format: "%032x", index + 1)
                let body = "{\"email\":\"guest\(index)@example.com\",\"emailOK\":true}"
                statuses.append(api.respond(to: request("POST", "/api/signup", player: player, body: body), from: "10.0.0.66", now: start).status)
            }
            #expect(statuses.prefix(30).allSatisfy { $0 == 200 })
            #expect(statuses.suffix(10).allSatisfy { $0 == 429 })
            #expect(guests.contacts.count == 30)
            // Another table is not held up by it, and a minute later neither is that one.
            #expect(api.respond(to: request("POST", "/api/signup", player: phone, body: #"{"email":"pat@example.com","emailOK":true}"#), from: "10.0.0.7", now: start).status == 200)
            #expect(api.respond(to: request("POST", "/api/signup", player: other, body: #"{"email":"sam@example.com","emailOK":true}"#), from: "10.0.0.66", now: start.addingTimeInterval(61)).status == 200)
        }
    }

    @Test func theVenueCanLinkItsPrivacyPolicyAndNothingElse() throws {
        #expect(Venue.link(" https://example.com/privacy ") == "https://example.com/privacy")
        #expect(Venue.link("http://example.com") == "http://example.com")
        for bad in ["", "example.com/privacy", "javascript:alert(1)", "https://", "https://localhost", "https://exa mple.com", "https://example.com/\"><script>",
                    "data:text/html,hi", "https://example.com/" + String(repeating: "a", count: 200)] {
            #expect(Venue.link(bad) == nil, "\(bad) was taken as a link")
        }
        try make { store, _, _, api in
            var settings = store.settings
            settings.venue.privacyLink = "javascript:alert(1)"
            #expect(settings.sanitized().venue.privacyLink.isEmpty)
            settings.venue.privacyLink = "https://example.com/privacy"
            store.settings = settings.sanitized()
            let state = try json(api.respond(to: request("GET", "/api/game", player: phone), from: "10.0.0.1"))
            #expect(state["privacyLink"] as? String == "https://example.com/privacy")
            // Profiles written before the link existed still load.
            #expect(try JSONDecoder().decode(Venue.self, from: Data(#"{"name":"Salty Dog"}"#.utf8)).privacyLink.isEmpty)
        }
    }
}

struct RaceCallTests {

    /// A lineup with plain names, so lines can be matched to goats.
    private func goats(_ random: inout SystemRandomNumberGenerator) -> [Goat] {
        Goat.lineup(settings: RaceSettings(), using: &random)
    }

    private func races(_ count: Int = 40, seconds: Int = 0) -> [(result: RaceResult, timeline: RaceTimeline)] {
        (1...count).map { seed in
            var rng = SeededRNG(seed: UInt64(seed) &* 104_729)
            let result = RaceEngine(config: .standard).simulate(rng: &rng)
            return (result, RaceTimeline(result: result, courseLength: 240, seconds: seconds))
        }
    }

    @Test func everyCallOpensWithTheOffAndEndsWithTheWinnerByNameAndNumber() {
        var random = SystemRandomNumberGenerator()
        for race in races() {
            let lineup = goats(&random)
            let call = RaceCallScript.plan(timeline: race.timeline, goats: lineup, winner: race.result.winnerIndex, heckling: true, seed: race.result.seed)
            let winner = lineup[race.result.winnerIndex]
            #expect(call.first?.kind == .off)
            #expect(call.first?.time == 0)
            #expect(call.last?.kind == .finish)
            #expect(call.last?.time == race.timeline.duration)
            #expect(call.last?.text.contains(winner.name) == true)
            #expect(call.last?.text.contains("Number \(winner.number)") == true)
            #expect(call.filter { $0.kind == .finish }.count == 1)
            #expect(call.count >= 6, "a race should have more to say than \(call.map(\.text))")
        }
    }

    @Test func linesNeverTalkOverEachOtherOrOverTheFinish() {
        var random = SystemRandomNumberGenerator()
        for seconds in [0, 30, 180] {
            for race in races(25, seconds: seconds) {
                let call = RaceCallScript.plan(timeline: race.timeline, goats: goats(&random), winner: race.result.winnerIndex, heckling: true, seed: race.result.seed)
                let spoken = call.filter { $0.kind != .finish }
                for (line, next) in zip(spoken, spoken.dropFirst()) {
                    #expect(line.time + line.seconds <= next.time + 0.001, "\"\(line.text)\" runs into \"\(next.text)\"")
                }
                for line in spoken {
                    #expect(line.time + line.seconds <= race.timeline.duration, "\"\(line.text)\" is still going at the finish")
                    #expect(line.time >= 0)
                }
            }
        }
    }

    @Test func theCallIsAboutTheRaceThatIsRun() {
        var random = SystemRandomNumberGenerator()
        for race in races() {
            let lineup = goats(&random)
            let call = RaceCallScript.plan(timeline: race.timeline, goats: lineup, winner: race.result.winnerIndex, heckling: false, seed: race.result.seed)
            let orders = RaceCallScript.orders(timeline: race.timeline)
            for line in call where line.kind == .lead {
                // Whoever is said to take the lead is in front a moment after the line starts.
                let later = orders[min(Int((line.time + 0.5) / 0.25), orders.count - 1)]
                let before = orders[max(Int(line.time / 0.25) - 8, 0)]
                #expect(later[0] == line.goat || before[0] != line.goat, "\(line.text) at \(line.time)")
                #expect(line.text.contains(lineup[line.goat].name))
            }
            // The last word before the finish is about the winner.
            let late = call.last { $0.kind == .late }
            #expect(late?.text.contains(lineup[race.result.winnerIndex].name) == true)
        }
    }

    @Test func roastLinesAreOnlyReadWithHecklingOn() {
        var random = SystemRandomNumberGenerator()
        var roasts = 0
        for race in races(20) {
            let lineup = goats(&random)
            let clean = RaceCallScript.plan(timeline: race.timeline, goats: lineup, winner: race.result.winnerIndex, heckling: false, seed: race.result.seed)
            #expect(!clean.contains { $0.kind == .roast })
            let rough = RaceCallScript.plan(timeline: race.timeline, goats: lineup, winner: race.result.winnerIndex, heckling: true, seed: race.result.seed)
            roasts += rough.filter { $0.kind == .roast }.count
            // No roast is read twice in one race.
            let read = rough.filter { $0.kind == .roast }.map(\.text)
            #expect(Set(read).count == read.count)
        }
        #expect(roasts >= 20, "about one roast a race at the very least, got \(roasts) in 20")
    }

    @Test func theCallBuildsFromTheOffToTheLine() {
        var random = SystemRandomNumberGenerator()
        for race in races(30) {
            let lineup = goats(&random)
            let call = RaceCallScript.plan(timeline: race.timeline, goats: lineup, winner: race.result.winnerIndex, heckling: true, seed: race.result.seed)
            // "And they're off!" is a shout; after it the caller only ever gets more worked up.
            #expect(call.first?.drama == .driving)
            for (line, next) in zip(call.dropFirst(), call.dropFirst(2)) {
                #expect(line.drama <= next.drama, "\"\(next.text)\" is calmer than the line before it")
            }
            #expect(call.last?.drama == .climax)
            #expect(call.dropLast().allSatisfy { $0.drama < .climax })
            // And it is one long climb: every line is called with more behind it than the last.
            let body = Array(call.dropFirst().dropLast())
            for (line, next) in zip(body, body.dropFirst()) {
                #expect(line.excitement <= next.excitement)
            }
            #expect((body.first?.excitement ?? 1) < 0.15 && (body.last?.excitement ?? 0) > 0.85 && call.last?.excitement == 1)
            // The same words take less time late in the race than early in it.
            let early = body.prefix(3).reduce(0.0) { $0 + Double($1.text.count) / $1.seconds } / 3
            let late = body.suffix(3).reduce(0.0) { $0 + Double($1.text.count) / $1.seconds } / 3
            #expect(late > early * 1.1, "\(late) characters a second at the end against \(early) at the start")
            #expect(call.contains { $0.drama == .settled } && call.contains { $0.drama == .building })
            let drive = call.dropFirst().dropLast().filter { $0.drama == .driving }
            #expect(drive.count >= 3, "the stretch should have a few lines, got \(drive.map(\.text))")
            // Down the stretch nobody tells a joke, and nobody talks about the back of the field.
            #expect(!drive.contains { $0.kind == .roast })
            #expect(!drive.contains { $0.text.contains("midfield") || $0.text.contains("trails the field") || $0.text.contains("dead last") })
            // The long run through the whole field belongs to the early part of the race.
            #expect(!drive.contains { $0.text.contains(" third, then ") || $0.text.contains(" next!") })
            // The finish says the winner, the number, and something about how it was won.
            let finish = call.last?.text ?? ""
            #expect(finish.contains(lineup[race.result.winnerIndex].name))
            #expect(finish.count <= 110, "\(finish) is a lot to shout on the line")
        }
    }

    @Test func theStretchIsCalledWithoutAGap() {
        var random = SystemRandomNumberGenerator()
        for race in races(30) {
            let lineup = goats(&random)
            let build = RaceCallScript.Build(timeline: race.timeline)
            let spares = RaceCallScript.spares(timeline: race.timeline, goats: lineup)
            let orders = RaceCallScript.orders(timeline: race.timeline)
            #expect(!spares.isEmpty)
            for spare in spares {
                // Never before the field has settled or past the line, and short enough to squeeze in.
                #expect(spare.line.time >= 7.9 && spare.until <= race.timeline.duration && spare.until > spare.line.time)
                #expect(spare.line.text.count <= 60, "\(spare.line.text) is too long to throw in")
                #expect(spare.line.kind == .filler)
                // The stretch has its own, and they are the hottest.
                if spare.line.time >= build.drive - 0.5 { #expect(spare.line.excitement >= 0.6) }
                // A goat it names is at the front of the field for as long as it is offered.
                for time in stride(from: spare.line.time, to: spare.until, by: 0.5) {
                    let front = orders[min(Int(time / 0.25), orders.count - 1)].prefix(2).map { lineup[$0].name }
                    for goat in lineup where spare.line.text.contains(goat.name) {
                        #expect(front.contains(goat.name), "\(spare.line.text) at \(time)s, when the front two are \(front)")
                    }
                }
            }
            // There is something to say at any moment of the race...
            for time in stride(from: 10.0, to: race.timeline.duration - 3, by: 0.5) {
                #expect(spares.contains { $0.line.time <= time && time <= $0.until }, "nothing to say at \(time)s")
            }
            // ...and down the stretch several things, so a silence can always be filled.
            for time in stride(from: build.drive, to: race.timeline.duration - 3, by: 0.5) {
                #expect(spares.filter { $0.line.time <= time && time <= $0.until }.count >= 4, "little to say at \(time)s")
            }
        }
    }

    @Test func aSpareIsOnlySaidWhenItFitsAndHasNotJustBeenSaid() {
        func spare(_ text: String, _ from: Double, _ until: Double, seconds: Double) -> RaceCallSpare {
            RaceCallSpare(line: RaceCallLine(id: 1, time: from, kind: .filler, goat: 0, text: text, seconds: seconds, drama: .driving, excitement: 0.8), until: until)
        }
        let spares = [spare("To the wire!", 80, 100, seconds: 1.0), spare("It's Rookie and Boss!", 80, 90, seconds: 2.0), spare("Here they come!", 95, 100, seconds: 1.2)]
        // The one that fills more of the gap; nothing that runs past the deadline, is not true yet, or is no longer true.
        #expect(RaceCallScript.spare(among: spares, at: 82, deadline: 85)?.line.text == "It's Rookie and Boss!")
        #expect(RaceCallScript.spare(among: spares, at: 82, deadline: 83.5)?.line.text == "To the wire!")
        #expect(RaceCallScript.spare(among: spares, at: 82, deadline: 82.5) == nil)
        #expect(RaceCallScript.spare(among: spares, at: 92, deadline: 99)?.line.text == "To the wire!")
        #expect(RaceCallScript.spare(among: spares, at: 70, deadline: 99) == nil)
        // Not the same shout twice running, the real length of a recording counts, and only what has been recorded.
        #expect(RaceCallScript.spare(among: spares, at: 84, deadline: 99, lastSaid: ["It's Rookie and Boss!": 82])?.line.text == "To the wire!")
        #expect(RaceCallScript.spare(among: spares, at: 96, deadline: 99, lastSaid: ["To the wire!": 94, "Here they come!": 93]) == nil)
        #expect(RaceCallScript.spare(among: spares, at: 82, deadline: 83.5, lengths: ["To the wire!": 1.8]) == nil)
        #expect(RaceCallScript.spare(among: spares, at: 82, deadline: 85, ready: { $0 == "To the wire!" })?.line.text == "To the wire!")
        // The caller waits most of a second to fill a silence at halfway and hardly at all on the line.
        #expect(RaceAudio.quiet(0.3) > 0.5 && RaceAudio.quiet(0.8) < 0.25 && RaceAudio.quiet(1) <= 0.05)
        #expect(RaceAudio.quiet(0.4) > RaceAudio.quiet(0.7))
        // A line follows the last word of the one before, not the silence after it: a breath apart early on, none at the finish.
        let trim = VoiceTrim.Silence(lead: 0.05, tail: 0.25)
        #expect(abs(RaceAudio.heard(2.3, trim, rate: 1.25) - 1.6) < 0.001)
        #expect(RaceAudio.breath(0) > 0.1 && RaceAudio.breath(1) == 0 && RaceAudio.breath(0.5) > RaceAudio.breath(0.9))
        // A new leader is called on the moment early in the race and up to a second ahead of it in the last strides.
        #expect(RaceAudio.anticipation(0.2) == 0 && RaceAudio.anticipation(0.6) > 0.4 && RaceAudio.anticipation(1) >= 1 && RaceAudio.anticipation(1) <= 1.3)
    }

    @Test func theSilenceAtEachEndOfARecordingIsMeasured() throws {
        // 0.2 s of nothing, a second of tone, 0.3 s of nothing.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tone-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 66_150))
        buffer.frameLength = 66_150
        let samples = try #require(buffer.floatChannelData)[0]
        for frame in 0..<66_150 {
            samples[frame] = (8_820..<52_920).contains(frame) ? Float(0.5 * sin(2 * Double.pi * 440 * Double(frame) / 44_100)) : 0
        }
        do {
            let file = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ])
            try file.write(from: buffer)
        }
        let silence = VoiceTrim.silence(in: try Data(contentsOf: url), type: "wav")
        #expect(abs(silence.lead - 0.2) < 0.01 && abs(silence.tail - 0.3) < 0.01)
        // Something that is not a recording has none, and neither has one with nothing in it.
        #expect(VoiceTrim.silence(in: Data("not audio".utf8)) == VoiceTrim.Silence())
    }

    @Test func theCallerGetsQuickerAndLouderAllTheWayRound() throws {
        let steps = Array(stride(from: 0.0, through: 1.0, by: 0.1))
        for energy in RaceCallSettings.Energy.allCases {
            for (earlier, later) in zip(steps, steps.dropFirst()) {
                #expect(energy.playback(earlier) < energy.playback(later))
                #expect(energy.loudness(earlier) < energy.loudness(later))
                #expect(energy.speechRate(earlier) < energy.speechRate(later))
                #expect(energy.pitch(earlier) < energy.pitch(later))
                #expect(energy.pace(earlier) < energy.pace(later))
            }
            // A long way from the first furlong to the last: about a third quicker and nearly twice as loud.
            #expect(energy.playback(1) / energy.playback(0) >= 1.3)
            #expect(energy.loudness(1) == 1 && energy.loudness(0) <= 0.6)
            #expect((0.5...2).contains(energy.playback(0)) && (0.5...2).contains(energy.playback(1)))
            // The finish is the loudest line but not the quickest.
            #expect(energy.playback(RaceCallLine.finishPace) < energy.playback(1))
            #expect(energy.shouts(.climax) && !energy.shouts(.settled) && !energy.shouts(.building))
            // What the voice service is asked for climbs in five steps, each its own recording.
            var sent: [[String: Any]] = []
            for step in 0...4 { sent.append(ElevenLabs.delivery(energy, drama: .building, excitement: Double(step) / 4)) }
            for (before, after) in zip(sent, sent.dropFirst()) {
                #expect((before["stability"] as? Double ?? 0) > (after["stability"] as? Double ?? 0))
                #expect((before["style"] as? Double ?? 0) < (after["style"] as? Double ?? 0))
            }
            for one in sent {
                #expect((0.1...1).contains(one["stability"] as? Double ?? -1) && (0...1).contains(one["style"] as? Double ?? -1))
                #expect(one["speed"] as? Double == energy.speed)
            }
            #expect(Set((0...4).map { ElevenLabs.style(energy, drama: .building, excitement: Double($0) / 4) }).count == 5)
        }
        #expect(!RaceCallSettings.Energy.lively.shouts(.driving) && RaceCallSettings.Energy.hyped.shouts(.driving))
        #expect(ElevenLabs.level(0.49, .settled) == 2 && ElevenLabs.level(nil, .climax) == 4 && ElevenLabs.level(7, .settled) == 4)
        // Moments apart in the build are the same recording; the top of it is sent in capitals to the models that take direction.
        #expect(ElevenLabs.style(.hyped, drama: .driving, excitement: 0.70) == ElevenLabs.style(.hyped, drama: .driving, excitement: 0.80))
        #expect(ElevenLabs.script("Rookie digs in!", model: "eleven_v4_turbo", energy: .hyped, drama: .driving, excitement: 0.95) == "[shouting] ROOKIE DIGS IN.")
        #expect(ElevenLabs.script("Rookie digs in!", model: "eleven_v4_turbo", energy: .hyped, drama: .driving, excitement: 0.7) == "[shouting] ROOKIE DIGS IN.")
        #expect(ElevenLabs.script("Rookie digs in!", model: "eleven_v4_turbo", energy: .hyped, drama: .driving, excitement: 0.6) == "[shouting] Rookie digs in.")
        #expect(ElevenLabs.script("Rookie digs in!", model: "eleven_flash_v2_5", energy: .hyped, drama: .driving, excitement: 0.95) == "Rookie digs in.")
        // The caller drops on the last word of a phrase; only the finish is left as a shout. The caption keeps its marks.
        #expect(RaceCallScript.cadence("Here comes Rookie! Here comes Rookie!", drama: .driving) == "Here comes Rookie. Here comes Rookie.")
        #expect(RaceCallScript.cadence("Can Rookie hold on?", drama: .driving) == "Can Rookie hold on?")
        #expect(RaceCallScript.cadence("Rookie wins it! Number 3!", drama: .climax) == "Rookie wins it! Number 3!")
        #expect(ElevenLabs.script("Rookie wins it!", model: "eleven_v4_turbo", energy: .hyped, drama: .climax) == "[shouting] ROOKIE WINS IT!")
    }

    @Test func aVoiceThePlanCannotUseIsStoodInForByAStockVoice() {
        let json = #"""
        {"voices":[
          {"voice_id":"DduhIyyKkOosbP8VefhP","name":"David - Sports Arena Announcer","category":"professional","description":"Booming stadium announcer"},
          {"voice_id":"lib2","name":"Hype Sports Commentator","category":"professional","description":"sports announcer, excited"},
          {"voice_id":"stock1","name":"Sarah","category":"premade","labels":{"descriptive":"calm","use_case":"narration"}},
          {"voice_id":"stock2","name":"Brian","category":"premade","labels":{"descriptive":"confident","accent":"american","gender":"male","use_case":"news"}}
        ]}
        """#
        let voices = ElevenLabs.voices(from: Data(json.utf8))
        #expect(voices.map(\.premade) == [false, false, true, true])
        // The house voice is the one a venue starts with, when the account has it.
        #expect(ElevenLabs.houseVoice(among: voices)?.id == "DduhIyyKkOosbP8VefhP")
        // ...unless the account has its own Racecaller, by that voice's id or by the name; then that is where it starts.
        let own = voices + [ServiceVoice(id: "mine1", name: "racecaller", about: "")]
        #expect(ElevenLabs.ownCaller(among: voices) == nil && ElevenLabs.houseVoice(among: own)?.id == "mine1")
        #expect(ElevenLabs.houseVoice(among: own + [ServiceVoice(id: ElevenLabs.ownCallerID, name: "Renamed", about: "")])?.id == ElevenLabs.ownCallerID)
        #expect(ElevenLabs.bestCaller(among: own)?.id == "mine1")
        #expect(ElevenLabs.houseVoice(among: Array(voices.dropFirst())) == nil)
        #expect(ElevenLabs.houseVoice.name == "David - Sports Arena Announcer" && !ElevenLabs.houseVoice.owner.isEmpty)
        #expect(ElevenLabs.addRequest(ElevenLabs.houseVoice, key: "k").url?.absoluteString
                == "https://api.elevenlabs.io/v1/voices/add/\(ElevenLabs.houseVoiceOwner)/DduhIyyKkOosbP8VefhP")
        // The stand-in is a stock voice, never another library voice, and the most caller-like of them.
        #expect(ElevenLabs.standIn(among: voices, for: "DduhIyyKkOosbP8VefhP")?.id == "stock2")
        #expect(ElevenLabs.standIn(among: voices, for: "stock2")?.id == "stock1")
        #expect(ElevenLabs.standIn(among: Array(voices.prefix(2)), for: "lib2") == nil)
    }

    @Test func theCallerIntroducesTheRaceWithoutGivingItAway() {
        var random = SystemRandomNumberGenerator()
        var watched: [Int: Int] = [:], wins = 0
        for race in races(60) {
            let lineup = goats(&random)
            // The call to the post, on the start screen: where we are, what it is for, how to get in and how long there is.
            let post = RaceCallScript.post(goats: lineup.count, venue: "The Rusty Anchor", prize: "$25 Gift Card", furlongs: 10, minutes: 2, phones: true,
                                           seed: race.result.seed)
            #expect(post.count == 2)
            #expect(post == RaceCallScript.post(goats: lineup.count, venue: "The Rusty Anchor", prize: "$25 Gift Card", furlongs: 10, minutes: 2, phones: true,
                                                seed: race.result.seed))
            #expect(post[0].text.contains("The Rusty Anchor") && post[0].text.contains("a $25 Gift Card") && post[0].text.count <= 110)
            #expect(post[1].text.contains("can the code") && post[1].text.hasSuffix("Two minutes to post!"))
            // No goat is named, so a voice service records these once.
            #expect(post.allSatisfy { line in line.goat == nil && !lineup.contains { line.text.contains($0.name) } })

            // In the gate: one of the field is picked out, by number and name, with its tagline, and the field is set.
            let intro = RaceCallScript.intro(goats: lineup, heckling: true, seed: race.result.seed)
            #expect(intro.count == 2)
            #expect(intro == RaceCallScript.intro(goats: lineup, heckling: true, seed: race.result.seed))
            let goat = lineup[intro[0].goat ?? 0]
            #expect(intro[0].text.contains("number \(goat.number), \(goat.name)") || intro[0].text.contains("lane \(goat.number), \(goat.name)"))
            #expect(intro[0].text.contains(goat.tagline))
            #expect(intro[1].goat == nil && !lineup.contains { intro[1].text.contains($0.name) })
            #expect(intro.last?.drama == .building)
            let plain = RaceCallScript.intro(goats: lineup, heckling: false, seed: race.result.seed)
            #expect(!plain[0].text.contains(lineup[plain[0].goat ?? 0].tagline))
            watched[intro[0].goat ?? -1, default: 0] += 1
            if intro[0].goat == race.result.winnerIndex { wins += 1 }
        }
        // Who gets picked out says nothing about who wins: every lane has its turn, and the one
        // picked out wins about one race in eight.
        #expect(watched.count >= 6)
        #expect(wins <= 20, "the goat to watch won \(wins) of 60")
        #expect(RaceCallScript.intro(goats: [], heckling: true, seed: 1).isEmpty)
        // With no clock the caller does not promise one, a venue on paper tickets is not told to scan, and no prize means no dollar sign.
        let byHand = RaceCallScript.post(goats: 8, venue: "The Rusty Anchor", prize: "", furlongs: 10, minutes: 0, phones: false, seed: 7)
        #expect(!byHand[1].text.contains("minute") && byHand[1].text.contains("ticket") && !byHand[0].text.contains("$"))
        #expect(RaceCallScript.post(goats: 8, venue: "", prize: "", furlongs: 10, minutes: 1, phones: true, seed: 7)[1].text.hasSuffix("One minute to post!"))
        #expect(RaceCallScript.post(goats: 1, venue: "x", prize: "y", furlongs: 10, minutes: 2, phones: true, seed: 1).isEmpty)
    }

    @Test func theSameRaceGetsTheSameCall() {
        var random = SystemRandomNumberGenerator()
        let race = races(1)[0]
        let lineup = goats(&random)
        let first = RaceCallScript.plan(timeline: race.timeline, goats: lineup, winner: race.result.winnerIndex, heckling: true, seed: race.result.seed)
        let again = RaceCallScript.plan(timeline: race.timeline, goats: lineup, winner: race.result.winnerIndex, heckling: true, seed: race.result.seed)
        #expect(first == again)
        #expect(RaceCallScript.plan(timeline: race.timeline, goats: Array(lineup.prefix(3)), winner: 0, heckling: true, seed: 1).isEmpty)
    }

    @Test func callerSettingsAreCleanedAndOldSettingsGetTheDefaults() throws {
        var settings = RaceSettings()
        #expect(settings.call.voice == .service)
        #expect(settings.call.sounds)
        settings.call.volume = 73
        settings.call.voiceID = "abc-123 <script>"
        settings.call.voiceName = String(repeating: "x", count: 200)
        let clean = settings.sanitized().call
        #expect(clean.volume == 80)
        #expect(clean.voiceID == "abc123script")
        #expect(clean.voiceName.count == RaceCallSettings.maxVoiceNameLength)
        settings.call.voiceID = ""
        #expect(settings.sanitized().call.voiceName.isEmpty)

        let old = try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"heckling":false}"#.utf8))
        #expect(old.call == RaceCallSettings())
        let partial = try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"call":{"voice":"builtIn"}}"#.utf8))
        #expect(partial.call.voice == .builtIn)
        #expect(partial.call.volume == 100)
        #expect(!RaceCallSettings.Voice.off.label.isEmpty)
        var off = RaceCallSettings()
        off.voice = .off
        #expect(!off.hasCaller)
    }

    @Test func theStaffPageCanSetTheCallerButNeverSeesTheKey() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let api = SettingsAPI(store: store, room: PickRoom())
        let headers = ["x-access-code": store.accessCode]
        let patch = HTTPRequest(method: "PATCH", path: "/api/settings", headers: headers,
                                body: Data(#"{"call":{"voice":"builtIn","sounds":false,"volume":40,"voiceID":"","voiceName":""}}"#.utf8))
        let response = api.respond(to: patch, from: "p", now: Date())
        #expect(response.status == 200)
        #expect(store.settings.call.voice == .builtIn)
        #expect(!store.settings.call.sounds)
        #expect(store.settings.call.volume == 40)

        let body = String(decoding: response.body, as: UTF8.self)
        let root = try JSONSerialization.jsonObject(with: response.body) as? [String: Any]
        let catalog = root?["catalog"] as? [String: Any]
        #expect((catalog?["callers"] as? [[String: Any]])?.count == 3)
        #expect(catalog?["callerKeySet"] is Bool)
        #expect(!body.lowercased().contains("apikey") && !body.lowercased().contains("api_key") && !body.contains("xi-api"))
    }

    @Test func aKeyIsOneRunOfPrintableCharacters() {
        #expect(VoiceKey.clean("  sk_0123456789abcdef \n") == "sk_0123456789abcdef")
        #expect(VoiceKey.clean("short") == nil)
        #expect(VoiceKey.clean("sk_0123 456789abcdef") == nil)
        #expect(VoiceKey.clean("sk_0123456789abcdéf") == nil)
        #expect(VoiceKey.clean(String(repeating: "a", count: 201)) == nil)
        #expect(VoiceKey.hint("sk_0123456789abcdef") == "••••cdef")
    }

    @Test func aSpeechRequestCarriesTheKeyInAHeaderAndTheLineInTheBody() throws {
        let request = ElevenLabs.speechRequest(text: "And they're off!", voice: "voice123", model: "eleven_v4_turbo", key: "sk_test_key")
        #expect(request.url?.absoluteString == "https://api.elevenlabs.io/v1/text-to-speech/voice123?output_format=mp3_44100_128")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "xi-api-key") == "sk_test_key")
        #expect(request.url?.absoluteString.contains("sk_test_key") == false)
        let body = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]
        #expect(body?["text"] as? String == "[excited] And they're off.")
        #expect(body?["model_id"] as? String == "eleven_v4_turbo")
        #expect((body?["voice_settings"] as? [String: Any])?["speed"] as? Double == 1.2)
    }

    @Test func theEnergySettingMakesTheCallerQuickerAndMoreWorkedUp() throws {
        func sent(_ model: String, _ energy: RaceCallSettings.Energy, peak: Bool) throws -> (text: String, voice: [String: Any]) {
            let request = ElevenLabs.speechRequest(text: "Down the stretch!", voice: "v1", model: model, key: "k", energy: energy, drama: peak ? .driving : .settled)
            let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
            return (body["text"] as? String ?? "", body["voice_settings"] as? [String: Any] ?? [:])
        }
        // The service's top speed is 1.2; the TV plays the recording faster still.
        #expect(try sent("eleven_v4_turbo", .hyped, peak: false).voice["speed"] as? Double == 1.2)
        #expect(try sent("eleven_v4_turbo", .flatOut, peak: false).voice["speed"] as? Double == 1.2)
        let order = RaceCallSettings.Energy.allCases
        #expect(order == [.lively, .hyped, .flatOut])
        for (calmer, wilder) in zip(order, order.dropFirst()) {
            #expect(calmer.playback < wilder.playback)
            #expect(calmer.pace < wilder.pace)
            #expect(calmer.stability > wilder.stability)
            #expect(calmer.style < wilder.style)
            #expect(calmer.speechRate < wilder.speechRate)
            #expect(calmer.speed <= wilder.speed)
        }
        #expect(order.allSatisfy { (0.7...1.2).contains($0.speed) && !$0.label.isEmpty })
        // The newer models are told how to say it; the older one would read the direction out, so it is not sent one.
        #expect(try sent("eleven_v4_turbo", .hyped, peak: true).text == "[shouting] DOWN THE STRETCH.")
        #expect(try sent("eleven_v4_turbo", .lively, peak: true).text == "[excited] Down the stretch.")
        #expect(try sent("eleven_v4_turbo", .flatOut, peak: true).text == "[shouting] DOWN THE STRETCH.")
        #expect(try sent("eleven_v4_turbo", .flatOut, peak: false).text == "[excited] Down the stretch.")
        #expect(try sent("eleven_flash_v2_5", .flatOut, peak: true).text == "Down the stretch.")
        // A different delivery is a different recording.
        #expect(Set(order.map { ElevenLabs.style($0, drama: .settled) }).count == 3)
        #expect(Set(RaceCallLine.Drama.allCases.map { ElevenLabs.style(.hyped, drama: $0) }).count == 4)

        // Old settings get the default; a made-up energy does not get in.
        let old = try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"call":{"voice":"service"}}"#.utf8))
        #expect(old.call.energy == .hyped)
        #expect((try? JSONDecoder().decode(RaceCallSettings.self, from: Data(#"{"energy":"ludicrous"}"#.utf8))) == nil)
    }

    @Test func theCallerTalksRightThroughTheRace() {
        var random = SystemRandomNumberGenerator()
        for energy in RaceCallSettings.Energy.allCases {
            for heckling in [true, false] {
                var talk = 0.0, total = 0.0
                for seconds in [0, 180] {
                    for race in races(15, seconds: seconds) {
                        let call = RaceCallScript.plan(timeline: race.timeline, goats: goats(&random), winner: race.result.winnerIndex,
                                                       heckling: heckling, seed: race.result.seed, pace: energy.pace)
                        // From once the field has sorted itself out to the line.
                        let body = call.filter { $0.time >= 4 }
                        for (line, next) in zip(body, body.dropFirst()) {
                            let silence = next.time - (line.time + line.seconds)
                            #expect(silence <= 3.0, "\(String(format: "%.1f", silence))s of silence after \"\(line.text)\" in a \(Int(race.timeline.duration))s race")
                        }
                        talk += body.dropLast().reduce(0) { $0 + $1.seconds }
                        total += race.timeline.duration - 4
                        // The running order may come round again in a long race, but never soon; down
                        // the stretch a caller does say the same thing again, a few seconds apart.
                        for (index, line) in call.enumerated() {
                            if let earlier = call[..<index].last(where: { $0.text == line.text }) {
                                #expect(line.kind == .filler && line.time - earlier.time >= (line.drama == .driving ? 7 : 30), "\"\(line.text)\" again after \(Int(line.time - earlier.time))s")
                            }
                        }
                    }
                }
                #expect(talk / total >= 0.8)
            }
        }
    }

    @Test func aQuickerCallerFitsMoreInAndStillNeverTalksOverItself() {
        var calm = 0, quick = 0
        for race in races(25) {
            var random = SystemRandomNumberGenerator()
            let goats = goats(&random)
            func call(_ pace: Double) -> [RaceCallLine] {
                RaceCallScript.plan(timeline: race.timeline, goats: goats, winner: race.result.winnerIndex, heckling: true,
                                    seed: race.result.seed, pace: pace)
            }
            let fast = call(RaceCallSettings.Energy.flatOut.pace)
            calm += call(1).count
            quick += fast.count
            #expect(fast.first?.kind == .off && fast.last?.kind == .finish)
            for (line, next) in zip(fast, fast.dropFirst()) {
                #expect(line.time + line.seconds <= next.time + 0.001, "\"\(line.text)\" runs into \"\(next.text)\"")
                #expect(line.seconds < RaceCallScript.seconds(toSay: line.text))
            }
        }
        #expect(quick > calm)
    }

    @Test func announcerVoicesComeFirstAndSlowOnesLast() throws {
        let json = #"""
        {"voices":[
          {"public_owner_id":"own1","voice_id":"slow1","name":"Serena","accent":"american","gender":"female","age":"middle_aged","descriptive":"calm","use_case":"narrative_story","description":"A soothing voice for meditation and audiobook narration.","preview_url":"https://api.elevenlabs.io/v1/voices/slow1/preview","is_added_by_user":false},
          {"public_owner_id":"own2","voice_id":"hype1","name":"Duke - Sports Announcer","accent":"american","gender":"male","age":"middle_aged","descriptive":"hyped","use_case":"entertainment_tv","description":"High energy\nplay by play commentator.","preview_url":"http://insecure.example/x.mp3","is_added_by_user":true},
          {"public_owner_id":"own3","voice_id":"plain1","name":"Sam"},
          {"voice_id":"nobody","name":"No owner"}
        ],"has_more":false}
        """#
        let voices = ElevenLabs.libraryVoices(from: Data(json.utf8))
        #expect(voices.map(\.id) == ["hype1", "plain1", "slow1"])
        #expect(voices[0].added && !voices[2].added)
        #expect(voices[0].about == "american · male · middle aged · hyped · entertainment tv · High energy play by play commentator.")
        #expect(voices[0].preview == nil)   // only ever fetched over https
        #expect(voices[2].preview?.host == "api.elevenlabs.io")
        #expect(ElevenLabs.libraryVoices(from: Data("{}".utf8)).isEmpty)
        #expect(ElevenLabs.callerScore("a calm, soothing narrator") < 0)
        #expect(ElevenLabs.callerScore("Female sports commentator") == ElevenLabs.callerScore("sports commentator"))

        let search = ElevenLabs.libraryRequest(search: "horse racing & more", key: "sk_test_key")
        let items = URLComponents(url: try #require(search.url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(search.url?.path == "/v1/shared-voices")
        #expect(items.first { $0.name == "search" }?.value == "horse racing & more")
        #expect(search.url?.absoluteString.contains("sk_test_key") == false)
        #expect(search.value(forHTTPHeaderField: "xi-api-key") == "sk_test_key")

        let odd = LibraryVoice(id: "hype1/../x", owner: "own2?a=b", name: "Duke", about: "", preview: nil, added: false)
        let add = ElevenLabs.addRequest(odd, key: "sk_test_key")
        #expect(add.httpMethod == "POST")
        #expect(add.url?.absoluteString == "https://api.elevenlabs.io/v1/voices/add/own2%3Fa%3Db/hype1%2F%2E%2E%2Fx")
        let body = try JSONSerialization.jsonObject(with: add.httpBody ?? Data()) as? [String: Any]
        #expect(body?["new_name"] as? String == "Duke")
        // A key that is fine but not allowed to add voices says so, and is not called a bad key.
        let refused = ElevenLabs.error(status: 401, body: Data(#"{"detail":{"status":"missing_permissions","message":"The API key you used is missing the permission voices_write."}}"#.utf8))
        #expect(refused == .refused("The API key you used is missing the permission voices_write."))
    }

    @Test func theServicesRefusalsAreTurnedIntoPlainWords() {
        func error(_ status: Int, _ body: String) -> VoiceError { ElevenLabs.error(status: status, body: Data(body.utf8)) }
        #expect(error(401, #"{"detail":{"status":"invalid_api_key","message":"Invalid API key"}}"#) == .badKey)
        #expect(error(401, #"{"detail":{"status":"quota_exceeded","message":"This request exceeds your quota."}}"#) == .outOfCredit)
        // A free account can add a voice from the public library but not use it. That is not "out of credit".
        #expect(error(402, #"{"detail":{"status":"payment_required","message":"Free users cannot use library voices via the API. Please upgrade your subscription to use this voice."}}"#) == .needsPlan)
        #expect(error(402, #"{"detail":{"status":"payment_required","message":"Payment required."}}"#) == .outOfCredit)
        #expect(VoiceError.needsPlan.message.contains("paid plan"))
        #expect(error(429, "") == .busy)
        #expect(error(503, "<html>") == .busy)
        #expect(error(404, #"{"detail":{"status":"voice_not_found","message":"A voice with that id does not exist."}}"#) == .noVoice)
        #expect(error(422, #"{"detail":[{"loc":["body","model_id"],"msg":"model not available","type":"value_error"}]}"#) == .refused("model not available"))
        #expect(error(400, "nonsense") == .refused("error 400"))
        // What the service says goes on a TV: one short line of ordinary characters.
        let long = ElevenLabs.message(in: Data(("{\"detail\":\"" + String(repeating: "a", count: 400) + "\\u0007\"}").utf8))
        #expect(long.count == 140)
        for problem in [VoiceError.noKey, .badKey, .outOfCredit, .needsPlan, .busy, .noVoice, .offline, .refused("x")] {
            #expect(!problem.message.isEmpty)
        }
    }

    @Test func voicesAreReadFromTheServicesListAndTheMostCallerLikeIsChosen() {
        let json = #"""
        {"voices":[
          {"voice_id":"a1","name":"Rachel","category":"premade","labels":{"gender":"female","use_case":"narration"},"description":"calm"},
          {"voice_id":"b2","name":"Big Mike","labels":{"use_case":"sports commentator","accent":"american"},"description":"An energetic announcer"},
          {"voice_id":"c3","name":"Whisper"},
          {"name":"No id"}
        ],"has_more":false,"total_count":3}
        """#
        let voices = ElevenLabs.voices(from: Data(json.utf8))
        #expect(voices.map(\.id) == ["a1", "b2", "c3"])
        #expect(voices[1].about.contains("sports commentator"))
        #expect(ElevenLabs.bestCaller(among: voices)?.id == "b2")
        // With nothing to go on, the first voice on the account.
        #expect(ElevenLabs.bestCaller(among: [voices[2], voices[0]])?.id == "c3")
        #expect(ElevenLabs.bestCaller(among: []) == nil)
        #expect(ElevenLabs.voices(from: Data("not json".utf8)).isEmpty)
    }

    @Test func aLineIsOnlyPaidForOnce() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("clips-\(UUID().uuidString)", isDirectory: true)
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let clips = VoiceClips(folder: folder, defaults: defaults)
        #expect(clips.cached("And they're off!", voice: "v1") == nil)
        clips.keep(Data([1, 2, 3]), for: "And they're off!", voice: "v1")
        #expect(clips.cached("And they're off!", voice: "v1") == Data([1, 2, 3]))
        // A different voice, or different words, is a different recording.
        #expect(clips.cached("And they're off!", voice: "v2") == nil)
        #expect(clips.cached("And they're off", voice: "v1") == nil)
        #expect(clips.cached("And they're off!", voice: "v1", style: "flatOut!") == nil)
        #expect(clips.charactersVoiced == 16)
        #expect(clips.count == 1)
        // The file name gives away neither the words nor the voice.
        let name = clips.file(for: "Jake's Mis-Steak wins it!", voice: "v1").lastPathComponent
        #expect(!name.contains("Jake") && !name.contains("v1"))
        clips.removeAll()
        #expect(clips.count == 0)
    }
}

struct DiceRollTests {
    @Test func theDieOnScreenIsTheRollBeingRun() throws {
        for seconds in [0, 30, 240] {
            for seed in 1...30 {
                var rng = SeededRNG(seed: UInt64(seed) &* 7919)
                let result = RaceEngine(config: .standard).simulate(rng: &rng)
                let timeline = RaceTimeline(result: result, courseLength: 240, seconds: seconds)
                #expect(timeline.rollCount == result.firstPlaceRollIndex + 1)
                #expect(abs(timeline.secondsPerRoll * Double(timeline.rollCount) - timeline.duration) < 0.0001)
                // Nothing before the off or after the winner; in between every roll in turn, each once.
                #expect(timeline.roll(at: -0.1) == nil)
                #expect(timeline.roll(at: timeline.duration) == nil)
                #expect(timeline.roll(at: 0) == 0)
                #expect(timeline.roll(at: timeline.duration - 0.001) == result.firstPlaceRollIndex)
                var seen: [Int] = []
                var time = 0.0
                while time < timeline.duration {
                    let roll = try #require(timeline.roll(at: time))
                    if seen.last != roll { seen.append(roll) }
                    time += 0.1
                }
                #expect(seen == Array(0..<timeline.rollCount))
                // The last roll shown is the winner's own number.
                #expect(result.rolls[result.firstPlaceRollIndex].face == result.winnerNumber)
                // While a roll is up, its goat is on the move.
                let roll = timeline.rollCount / 2
                let goat = result.rolls[roll].face - 1
                let start = Double(roll) * timeline.secondsPerRoll
                #expect(timeline.distance(of: goat, at: start + timeline.secondsPerRoll) > timeline.distance(of: goat, at: start))
            }
        }
    }

    @Test func theDiceAreHiddenUnlessTheHouseShowsThem() throws {
        #expect(RaceSettings().showDice == false)
        let old = try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"heckling":false}"#.utf8))
        #expect(old.showDice == false)
        var settings = RaceSettings()
        settings.showDice = true
        #expect(settings.sanitized().showDice)
        let kept = try JSONDecoder().decode(RaceSettings.self, from: JSONEncoder().encode(settings))
        #expect(kept.showDice)
    }
}

struct SeedCastTests {
    @Test func theSeedCastIsNobodyReal() {
        let settings = RaceSettings()
        #expect(settings.cast.map(\.name) == ["Rookie", "Big Boss", "Surfer Dude", "Her Ladyship", "Brainiac", "Cat Lady"])
        let everything = (settings.cast + [settings.randoms]).flatMap { [$0.name] + $0.names + $0.taglines + $0.lines.values.flatMap { $0 } }
        for person in ["Jake", "Brandon", "Sydney", "Kim", "Sarah", "Ashley", "ContractorHUB", "Surf Shack"] {
            #expect(!everything.contains { $0.contains(person) }, "\(person) is still in the seed")
        }
        for character in settings.cast {
            #expect(character.names.count >= 9)
            #expect(character.names.allSatisfy { $0.count <= RaceSettings.maxNameLength }, "\(character.name) has a name too long for the standings")
            #expect(!character.taglines.isEmpty)
            for moment in RaceCommentary.Moment.allCases {
                let lines = character.lines[moment.rawValue] ?? []
                #expect(lines.count >= 2, "\(character.name) needs lines for \(moment.rawValue)")
                #expect(lines.allSatisfy { $0.contains("{who}") })
            }
        }
        #expect(Set(settings.cast.flatMap(\.names)).count == settings.cast.flatMap(\.names).count)
    }

    @Test func aTVWithTheFirstCastIsMovedToTheSeedCastOnce() throws {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        // As saved by the first builds: the old team, one of them renamed, and one of the venue's own.
        var old = RaceSettings()
        old.cast = ["jake", "brandon", "sydney", "kim", "sarah", "ashley"].map { GoatCharacter(id: $0, name: $0.capitalized, names: ["\($0) goat"]) }
        old.cast[3].name = "Monty"
        old.cast.append(GoatCharacter(id: "mike", name: "Big Mike", names: ["Mike From Accounting"]))
        old.prize = "Free nachos"
        defaults.set(try JSONEncoder().encode(old), forKey: "raceSettings.v2")

        let store = SettingsStore(defaults: defaults)
        #expect(store.settings.cast.map(\.id) == GoatCharacter.seedCast.map(\.id) + ["mike"])
        #expect(store.settings.cast.last?.names == ["Mike From Accounting"])
        #expect(store.settings.prize == "Free nachos")

        // Only once: a venue that loads the old team's profile afterwards keeps it.
        store.settings.cast = old.cast
        let reopened = SettingsStore(defaults: defaults)
        #expect(reopened.settings.cast.map(\.id) == old.cast.map(\.id))

        // A fresh install is simply the seed.
        let fresh = "goat-tests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: fresh)?.removePersistentDomain(forName: fresh) }
        #expect(SettingsStore(defaults: UserDefaults(suiteName: fresh)!).settings.cast == GoatCharacter.seedCast)
    }

    @Test func theSeedNamesAreRacehorseNamesAndATVWithTheOldJokesGetsThemOnce() throws {
        // Nothing the app seeds now is one of the retired jokes.
        let seeded = GoatNames.team.flatMap { $0 } + GoatNames.wildcards + GoatNames.anywhere + GoatNames.classics
        #expect(seeded.allSatisfy { !GoatNames.retiredNames.contains($0) })
        #expect((GoatNames.taglines.values.flatMap { $0 } + GoatNames.anywhereTaglines).allSatisfy { !GoatNames.retiredTaglines.contains($0) })
        #expect(seeded.allSatisfy { $0.count <= RaceSettings.maxNameLength })
        #expect((GoatNames.taglines.values.flatMap { $0 } + GoatNames.anywhereTaglines).allSatisfy { $0.count <= RaceSettings.maxTaglineLength })
        #expect(GoatNames.localOnly.isSubset(of: Set(GoatNames.wildcards)))
        #expect(GoatNames.retiredNames.contains("Rookie Mis-Steak") && GoatNames.retiredNames.contains("Fixed Your Crap") && GoatNames.retiredNames.contains("Puke And Rally"))

        // A TV as build 11 left it: the joke names, one name staff typed, a character of the venue's own.
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var old = RaceSettings()
        old.edit("rookie") { $0.names = ["Blame The Rookie", "Rookie Lost The Keys", "Rookie From Payroll"]; $0.taglines = ["Lovable dumbass", "Our Dave"] }
        old.edit("catlady") { $0.names = ["Herding Cats", "Fur Real", "Nine Lives"]; $0.taglines = ["Smells faintly of tuna"] }
        old.cast.append(GoatCharacter(id: "mike", name: "Big Mike", names: ["Mike From Accounting"], taglines: ["Day drinker"]))
        old.randoms.names = ["86 The Calamari", "Clam Cake Carl", "Hoof Hearted", "Our Own Goat"]
        old.randoms.taglines = ["Still hungover", "Tips like crap"]
        let rookieLines = old.character("rookie")?.lines
        defaults.set(try JSONEncoder().encode(old), forKey: "raceSettings.v2")
        defaults.set(2, forKey: "settings.seedVersion")

        let store = SettingsStore(defaults: defaults)
        let rookie = try #require(store.settings.character("rookie")), cats = try #require(store.settings.character("catlady"))
        #expect(rookie.names == GoatNames.team[0] + ["Rookie From Payroll"])
        #expect(rookie.taglines == (GoatNames.taglines["rookie"] ?? []) + ["Our Dave"])
        #expect(rookie.lines == rookieLines && rookie.costume == .trafficCone)   // the character is who it was
        #expect(cats.names == GoatNames.team[5] && cats.taglines == GoatNames.taglines["catlady"])
        // The venue's own character had none of the old names, so it is as it was (its tagline was one of ours, and is renewed).
        #expect(store.settings.character("mike")?.names == ["Mike From Accounting"] && store.settings.character("mike")?.taglines == [])
        // The randoms had the Narragansett ones, so they get the local racehorses, and keep what staff typed.
        #expect(store.settings.randoms.names == GoatNames.wildcards + ["Our Own Goat"])
        #expect(store.settings.randoms.taglines == GoatNames.taglines["randoms"])
        #expect(store.settings.cast.flatMap(\.names).allSatisfy { !GoatNames.retiredNames.contains($0) })

        // Only once: staff who type an old name back in keep it.
        store.settings.edit("rookie") { $0.names.append("Dammit Rookie") }
        #expect(SettingsStore(defaults: defaults).settings.character("rookie")?.names.last == "Dammit Rookie")

        // A venue that was never Narragansett gets the randoms for anywhere.
        var elsewhere = RaceSettings.newVenue(named: "The Anchor")
        elsewhere.randoms.names = ["Extra Napkins", "Goatzilla"]
        #expect(GoatNames.refresh(&elsewhere) && elsewhere.randoms.names == GoatCharacter.genericRandoms.names)
        var untouched = RaceSettings()
        #expect(!GoatNames.refresh(&untouched) && untouched == RaceSettings())

        // With the jokes on, a seed character's goat is called what it runs as; a venue's own character by name.
        let seedGoat = Goat(number: 1, name: "Maiden Voyage", color: .red, character: GoatCharacter.seedCast[0])
        #expect(RaceCommentary.who(seedGoat) == "Maiden Voyage")
        #expect(RaceCommentary.fill("{who} won. Nobody is more confused than {who}.", seedGoat) == "Maiden Voyage won. Nobody is more confused than Maiden Voyage.")
        var mike = GoatCharacter.seedCast[0]
        mike.name = "Mike"
        #expect(RaceCommentary.who(Goat(number: 1, name: "Maiden Voyage", color: .red, character: mike)) == "Mike")
        #expect(RaceCommentary.who(Goat(number: 1, name: "Harbor Lights", color: .red, character: .seedRandoms)) == "Harbor Lights")
    }
}

struct FieldSizeTests {
    private func settings(goats: Int) -> RaceSettings {
        var settings = RaceSettings()
        settings.rules.goats = goats
        return settings.sanitized()
    }

    @Test func theHouseChoosesHowManyGoatsRunFromFourToTwelve() throws {
        #expect(RaceSettings().rules.goats == 8)
        #expect(settings(goats: 1).rules.goats == 4)
        #expect(settings(goats: 40).rules.goats == 12)
        #expect(HouseRules.goatChoices == Array(4...12))
        #expect(Theme.goatColors.count == 12 && Theme.goatHex.count == 12)
        #expect(Set(Theme.goatHex).count == 12)
        let old = try JSONDecoder().decode(RaceSettings.self, from: Data(#"{"rules":{"raceSeconds":45}}"#.utf8))
        #expect(old.rules.goats == 8)

        var rng = SystemRandomNumberGenerator()
        for count in HouseRules.goatChoices {
            let lineup = Goat.lineup(settings: settings(goats: count), using: &rng)
            #expect(lineup.count == count)
            #expect(lineup.map(\.number) == Array(1...count))
            #expect(Set(lineup.map(\.name)).count == count)
            #expect(lineup.allSatisfy { !$0.tagline.isEmpty })
            #expect(lineup.enumerated().allSatisfy { $0.element.color == Theme.goatColors[$0.offset] })
            // The whole cast runs if there is room for it; in a small field some sit the race out.
            #expect(lineup.filter { !$0.character.isRandoms }.count == min(count, RaceSettings().cast.count))
        }
    }

    @Test func aRaceOfAnySizeIsRunCalledAndShownTheSameWay() throws {
        for count in [4, 9, 12] {
            var config = RaceConfig.standard
            config.goatCount = count
            var wins = Array(repeating: 0, count: count)
            for seed in 1...240 {
                var rng = SeededRNG(seed: UInt64(seed) &* 2_654_435_761)
                let result = RaceEngine(config: config).simulate(rng: &rng)
                wins[result.winnerIndex] += 1
                #expect(result.rolls.allSatisfy { (1...count).contains($0.face) })
                #expect(Set(result.finishOrder) == Set(0..<count))
                guard seed <= 12 else { continue }
                let timeline = RaceTimeline(result: result, courseLength: 240)
                #expect(timeline.goatCount == count)
                // The winner is on the line at the end and nobody else is; the die shown is the roll run.
                let finish = timeline.distances(at: timeline.duration)
                #expect(finish.indices.max { finish[$0] < finish[$1] } == result.winnerIndex)
                #expect(timeline.roll(at: timeline.duration / 2).map { result.rolls[$0].face <= count } == true)
                var random = SystemRandomNumberGenerator()
                var house = RaceSettings()
                house.rules.goats = count
                let goats = Goat.lineup(settings: house, using: &random)
                for pace in [1.0, 1.3] {
                    let call = RaceCallScript.plan(timeline: timeline, goats: goats, winner: result.winnerIndex, heckling: true, seed: result.seed, pace: pace)
                    #expect(call.first?.kind == .off && call.last?.kind == .finish)
                    #expect(call.last?.text.contains("Number \(result.winnerNumber)") == true)
                    #expect(call.allSatisfy { goats.indices.contains($0.goat) })
                    for (line, next) in zip(call, call.dropFirst()) where next.kind != .finish {
                        #expect(line.time + line.seconds <= next.time + 0.001)
                    }
                }
            }
            // Every number has its chance, whatever the size of the field.
            #expect(wins.allSatisfy { $0 > 0 })
            // A rigged race still ends with the chosen goat in front.
            #expect(Rigging.race(config: config, winner: count - 1).winnerIndex == count - 1)
        }
    }

    @Test func aPickOnANumberThatIsNoLongerRunningIsDropped() {
        var rng = SystemRandomNumberGenerator()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("picks-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let room = PickRoom(file: file)
        let first = String(format: "%032x", 1), second = String(format: "%032x", 2)
        room.open(with: Goat.lineup(settings: settings(goats: 12), using: &rng))
        #expect(room.pick(player: first, address: "10.0.0.1", number: 11, round: room.round) == nil)
        #expect(room.pick(player: second, address: "10.0.0.2", number: 3, round: room.round) == nil)
        #expect(room.backers(of: 11) == 1)
        room.show(Goat.lineup(settings: settings(goats: 8), using: &rng))
        #expect(room.picks == [second: 3])
    }
}

/// The public address: phones that can't join the TV's network reach it through a relay.
struct PublicAddressTests {
    private let phones = (1...3).map { String(format: "%032x", $0) }

    private func make(_ body: (SettingsStore, PickRoom, SettingsAPI) throws -> Void) rethrows {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        var settings = store.settings
        settings.rules.signup = .off
        store.settings = settings
        let room = PickRoom()
        var rng = SystemRandomNumberGenerator()
        room.open(with: Goat.lineup(settings: store.settings, using: &rng))
        try body(store, room, SettingsAPI(store: store, room: room))
    }

    private func request(_ method: String, _ path: String, player: String? = nil, code: String? = nil, body: String = "") -> HTTPRequest {
        var headers: [String: String] = [:]
        if let player { headers["x-player"] = player }
        if let code { headers["x-access-code"] = code }
        return HTTPRequest(method: method, path: path, headers: headers, body: Data(body.utf8))
    }

    private func json(_ response: HTTPResponse) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: response.body) as? [String: Any])
    }

    private func said(_ response: HTTPResponse) -> String { String(decoding: response.body, as: UTF8.self) }
    private func role(_ response: HTTPResponse) throws -> String? { try json(response)["role"] as? String }
    private func pass(in response: HTTPResponse) -> String? { response.extraHeaders.first { $0.0 == "X-Staff-Pass" }?.1 }

    /// A six-digit code that is neither of the real ones.
    private func wrongCode(_ store: SettingsStore) -> String {
        ["000000", "000001", "000002"].first { $0 != store.accessCode && $0 != store.staffCode }!
    }

    @Test func thePublicAddressIsReadFromWhateverStaffType() {
        #expect(RelayAddress("goats.example.com")?.base == "https://goats.example.com")
        #expect(RelayAddress("goats.example.com")?.socket?.absoluteString == "wss://goats.example.com/_tv")
        #expect(RelayAddress(" HTTPS://Goats.Example.com/play ")?.host == "goats.example.com")
        // Off this machine it is never plain HTTP, whatever was typed in front of it.
        #expect(RelayAddress("http://goats.example.com")?.base == "https://goats.example.com")
        // A relay on this machine, for development.
        #expect(RelayAddress("127.0.0.1:8787")?.base == "http://127.0.0.1:8787")
        #expect(RelayAddress("127.0.0.1:8787")?.socket?.absoluteString == "ws://127.0.0.1:8787/_tv")
        for junk in ["", "  ", "goats", "goats example.com", "a@b.com", ".example.com", "example.com.", "ex..ample.com",
                     "example.com:99999", "example.com:1:2", "-x.com", String(repeating: "a", count: 99) + ".com"] {
            #expect(RelayAddress(junk) == nil, "\(junk) is not an address")
        }

        // It is kept with this Apple TV, and so is how far the staff page opens from outside.
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        #expect(store.relay == nil && store.outsideStaff == .bartender)
        store.relayAddress = "goats.example.com"
        store.outsideStaff = .everything
        let again = SettingsStore(defaults: defaults)
        #expect(again.relay?.host == "goats.example.com" && again.outsideStaff == .everything)
    }

    @Test func theQRCodesLeadToThePublicAddressWhereThatDoorIsOpen() {
        let suite = "goat-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let server = SettingsServer(store: store)
        // Nothing is listening in a test, so there is no local address to fall back on.
        #expect(server.url == nil && server.publicURL == nil)

        store.relayAddress = "goats.example.com"
        #expect(server.url == "https://goats.example.com")
        // Staff: the bartender's door is public as it comes, the admin's is not.
        #expect(server.staffURL(admin: false) == "https://goats.example.com" && server.staffURL(admin: true) == nil)
        store.outsideStaff = .everything
        #expect(server.staffURL(admin: true) == "https://goats.example.com")
        store.outsideStaff = .nobody
        #expect(server.staffURL(admin: false) == nil && server.url == "https://goats.example.com")

        // Not an address, or phones switched off: no public address.
        store.relayAddress = "goats"
        #expect(server.url == nil)
        store.relayAddress = "goats.example.com"
        store.webEnabled = false
        #expect(server.url == nil)
    }

    @Test func aRequestFromTheRelayIsReadWholeAndJunkIsDropped() throws {
        let frame = #"{"id":"7f","method":"POST","path":"/api/pick","headers":{"host":"goats.example.com","X-Player":"abc","cookie":"x"},"client":"203.0.113.9","body":"eyJyb3VuZCI6MX0="}"#
        let asked = try #require(RelayExchange.request(from: frame))
        #expect(asked.id == "7f" && asked.client == "203.0.113.9")
        #expect(asked.request == HTTPRequest(method: "POST", path: "/api/pick", headers: ["host": "goats.example.com", "x-player": "abc"],
                                             body: Data(#"{"round":1}"#.utf8)))
        // No body, no headers, no address: still a request, from "outside".
        let bare = try #require(RelayExchange.request(from: #"{"id":"1","method":"GET","path":"/"}"#))
        #expect(bare.request == HTTPRequest(method: "GET", path: "/", headers: [:], body: Data()) && bare.client == "outside")

        let tooBig = String(repeating: "A", count: HTTPRequest.maxBody * 4 / 3 + 8)
        for junk in ["pong", "{}", #"{"id":"1","method":"DELETE","path":"/"}"#, #"{"id":"1","method":"GET","path":"api/game"}"#,
                     #"{"id":"1","method":"GET","path":"/api/game?x=1"}"#, #"{"id":"","method":"GET","path":"/"}"#,
                     #"{"id":"1","method":"POST","path":"/api/pick","body":"not base64!"}"#,
                     #"{"id":"1","method":"PUT","path":"/api/logo","body":"\#(tooBig)"}"#] {
            #expect(RelayExchange.request(from: junk) == nil, "\(junk.prefix(60)) should be dropped")
        }

        // The answer goes back with its status, type, headers and body.
        let reply = try #require(try JSONSerialization.jsonObject(with: Data(RelayExchange.reply(to: "7f", with: .html("<p>hi</p>")).utf8)) as? [String: Any])
        #expect(reply["id"] as? String == "7f" && reply["status"] as? Int == 200)
        #expect(reply["contentType"] as? String == "text/html; charset=utf-8")
        #expect((reply["headers"] as? [[String]])?.contains { $0.first == "Content-Security-Policy" } == true)
        #expect(Data(base64Encoded: reply["body"] as? String ?? "") == Data("<p>hi</p>".utf8))
    }

    @Test func throughThePublicAddressEveryPhoneOnTheBarsWifiCanPick() throws {
        try make { store, room, api in
            #expect(store.settings.onePickPerAddress)
            func pick(_ player: String, relayed: Bool) -> HTTPResponse {
                api.respond(to: request("POST", "/api/pick", player: player, body: #"{"round":\#(room.round),"number":1}"#), from: "203.0.113.9", relayed: relayed)
            }
            // On the TV's own network, one address is one phone.
            #expect(pick(phones[0], relayed: false).status == 200)
            let second = pick(phones[1], relayed: false)
            #expect(second.status == 403 && said(second).contains("One pick per phone"))
            // Through the relay, the whole bar's Wi-Fi is one address, so the rule is not applied.
            #expect(pick(phones[1], relayed: true).status == 200)
            #expect(pick(phones[2], relayed: true).status == 200)
            #expect(room.picks.count == 3)
        }
        // A winner's coupon code read off a phone that came by the public address leads back to it, over HTTPS.
        #expect(SettingsAPI.couponLink("K7WQ2M", host: "goats.example.com", secure: true) == "HTTPS://GOATS.EXAMPLE.COM/R/K7WQ2M")
    }

    @Test func fromOutsideTheStaffPageOpensOnlyAsFarAsTheVenueAllows() throws {
        try make { store, _, api in
            func ask(_ path: String, code: String, relayed: Bool = true) -> HTTPResponse {
                api.respond(to: request("GET", path, code: code), from: "203.0.113.9", relayed: relayed)
            }
            let admin = store.accessCode, bartender = store.staffCode

            // As it comes: the bartender's side works from outside, with either code, and nothing else does.
            #expect(store.outsideStaff == .bartender)
            let night = ask("/api/night", code: bartender)
            #expect(night.status == 200)
            #expect(try role(night) == "bartender")
            #expect(ask("/api/race", code: bartender).status == 200 && ask("/api/coupons", code: bartender).status == 200)
            let asAdmin = ask("/api/night", code: admin)
            #expect(asAdmin.status == 200)
            #expect(try role(asAdmin) == "bartender")
            for path in ["/api/settings", "/api/contacts", "/api/contacts.csv"] {
                let refused = ask(path, code: admin)
                #expect(refused.status == 403 && said(refused).contains("TV's own network"), "\(path) stays inside the building")
                #expect(pass(in: refused) == nil)
            }
            // The same codes on the TV's own network are what they always were.
            #expect(ask("/api/settings", code: admin, relayed: false).status == 200)
            #expect(try role(ask("/api/night", code: admin, relayed: false)) == "admin")

            // A right code typed from outside is swapped for a pass, which works from then on. Only from outside.
            let handed = try #require(pass(in: night))
            #expect(handed.count == 65 && handed.hasPrefix("P") && handed != pass(in: asAdmin))
            let withPass = ask("/api/night", code: handed)
            #expect(withPass.status == 200 && pass(in: withPass) == nil)
            #expect(ask("/api/night", code: handed, relayed: false).status == 401)
            #expect(pass(in: ask("/api/night", code: bartender, relayed: false)) == nil)
            #expect(ask("/api/night", code: handed.dropLast() + "0").status == 401 || handed.hasSuffix("0"))

            // Opened all the way, the admin code is the admin code from anywhere, and so is its pass.
            store.outsideStaff = .everything
            #expect(ask("/api/settings", code: admin).status == 200)
            let adminPass = try #require(pass(in: asAdmin))
            #expect(try role(ask("/api/night", code: adminPass)) == "admin")
            let stillBartender = ask("/api/settings", code: handed)
            #expect(stillBartender.status == 403 && said(stillBartender).contains("admin code"))

            // Shut, nothing on the staff side answers from outside, right code or not.
            store.outsideStaff = .nobody
            for code in [admin, bartender, handed] {
                let shut = ask("/api/night", code: code)
                #expect(shut.status == 403 && said(shut).contains("same network as the TV"))
            }
            #expect(ask("/api/night", code: bartender, relayed: false).status == 200)

            // A new bartender code makes every pass from the old one wrong.
            store.outsideStaff = .bartender
            #expect(ask("/api/night", code: handed).status == 200)
            store.newStaffCode()
            #expect(ask("/api/night", code: handed).status == 401)
        }
    }

    @Test func wrongCodesFromOutsideShutTheDoorToCodesButNotToPhonesAlreadyIn() throws {
        try make { store, _, api in
            let start = Date(timeIntervalSince1970: 1_800_000_000)
            func ask(_ code: String, from client: String = "203.0.113.9", relayed: Bool = true, after seconds: TimeInterval = 0) -> HTTPResponse {
                api.respond(to: request("GET", "/api/night", code: code), from: client, relayed: relayed, now: start.addingTimeInterval(seconds))
            }
            let bartender = store.staffCode, wrong = wrongCode(store)
            let handed = try #require(pass(in: ask(bartender)))

            // Six wrong codes from one address and that address is shut out; a right code from elsewhere still gets in.
            for _ in 0..<6 { #expect(ask(wrong).status == 401) }
            let locked = ask(bartender)
            #expect(locked.status == 429 && said(locked).contains("outside the building"))
            #expect(locked.extraHeaders.contains { $0.0 == "Retry-After" && $0.1 == "600" })
            #expect(ask(bartender, from: "198.51.100.7").status == 200)

            // Ten in all, from anywhere, and typed codes stop working from outside for a while.
            for n in 0..<4 { #expect(ask(wrong, from: "198.51.100.\(10 + n)").status == 401) }
            #expect(ask(bartender, from: "192.0.2.44").status == 429)
            // A phone that was already in holds a pass, and carries on.
            #expect(ask(handed).status == 200 && ask(handed, from: "192.0.2.44").status == 200)
            // The TV's own network is a different door, with its own count.
            #expect(ask(bartender, relayed: false).status == 200)
            // Twenty minutes on, codes work from outside again.
            #expect(ask(bartender, from: "192.0.2.44", after: 19 * 60).status == 429)
            #expect(ask(bartender, from: "192.0.2.44", after: 20 * 60 + 1).status == 200)
        }
    }
}
