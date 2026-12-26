import AVFoundation
import Foundation
import Observation

/// Everything the race sounds like: the fanfare, the bell, hooves and crowd, and the caller.
///
/// `RaceView` tells it where the race is; it plays the bed, and says each line of the call
/// (`RaceCallScript`) when its moment comes. With the voice service, the lines are fetched while
/// the goats walk to the start, earliest first; a line that is not back in time is left unsaid
/// and only shown as a caption.
@MainActor
@Observable
final class RaceAudio: NSObject {
    static let shared = RaceAudio()

    /// What went wrong the last time the voice service was asked for something, for the Back Office.
    private(set) var lastProblem: String?
    /// Why somebody other than the chosen voice is calling, when that is so. For the Back Office.
    private(set) var notice: String?
    /// Voices the account's plan turned down, and who calls in their place until the app is restarted
    /// or a sample is asked for.
    @ObservationIgnored private var standIns: [String: ServiceVoice] = [:]
    /// The voice service cannot call this race at all: the Apple TV's own voice does, rather than nobody.
    @ObservationIgnored private var serviceDown = false

    @ObservationIgnored private var settings = RaceCallSettings()
    @ObservationIgnored private var lines: [RaceCallLine] = []
    @ObservationIgnored private var next = 0
    /// Spoken lines that have arrived, by what they say.
    @ObservationIgnored private var clips: [String: Data] = [:] {
        didSet { lengths = lengths.filter { clips[$0.key] != nil } }
    }
    /// How long each arrived line really takes to say, at the speed it will be played.
    @ObservationIgnored private var lengths: [String: Double] = [:]
    /// The silence at each end of a recording, so one line can follow straight on the last word of another.
    @ObservationIgnored private var trims: [String: VoiceTrim.Silence] = [:]
    /// The caller's own clock between reports from the race, what the race last reported, and a
    /// line that started between two reports (handed over at the next one, for the caption).
    @ObservationIgnored private var pulse: Timer?
    @ObservationIgnored private var reported: (elapsed: Double, progress: Double, at: Date)?
    @ObservationIgnored private var startedBetween: RaceCallLine?
    /// Short lines for wherever there would be silence, and when each line was last said (race seconds).
    @ObservationIgnored private var spares: [RaceCallSpare] = []
    @ObservationIgnored private var lastSaid: [String: Double] = [:]
    /// How worked up the caller is for each line: the call builds from the off to the line.
    @ObservationIgnored private var dramas: [String: RaceCallLine.Drama] = [:]
    /// How far the race has built when each line is said, 0 to 1: how fast and how loud it is played.
    @ObservationIgnored private var heats: [String: Double] = [:]
    @ObservationIgnored private var fetching: Task<Void, Never>?
    @ObservationIgnored private var loops: [String: AVAudioPlayer] = [:]
    @ObservationIgnored private var shots: [String: AVAudioPlayer] = [:]
    @ObservationIgnored private var voice: AVAudioPlayer?
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var voiceBusyUntil = Date.distantPast
    @ObservationIgnored private var sessionReady = false

    /// Set once this Apple TV has looked for the account's own Racecaller voice.
    private static let ownCallerChecked = "voice.ownCallerChecked"

    /// How late a line may start and still be worth saying.
    private static let patience = 1.6
    /// How early the running order or a roast may start, when the caller got through the last
    /// line quicker than the script allowed for. Lines about something happening wait for it.
    private static let eagerness = 2.0

    private var master: Float { Float(settings.volume) / 100 }

    // MARK: The race

    /// Gets ready for one race: remembers the call and starts collecting its lines.
    /// `afterwards` are lines for the Winner screen, fetched last.
    /// `spares` are thrown in wherever the call would otherwise leave a silence.
    func prepare(call: [RaceCallLine], spares: [RaceCallSpare] = [], intro: [RaceIntroLine] = [], afterwards: [String] = [], settings: RaceCallSettings) {
        stop()
        self.settings = settings
        lines = call.sorted { $0.time < $1.time }
        self.spares = spares
        lastSaid = [:]
        next = 0
        clips = [:]
        trims = [:]
        dramas = [:]
        heats = [:]
        for line in lines + spares.map(\.line) {
            dramas[line.text] = max(line.drama, dramas[line.text] ?? .settled)
            heats[line.text] = max(line.excitement, heats[line.text] ?? 0)
        }
        for line in intro {
            dramas[line.text] = line.drama
            heats[line.text] = line.excitement
        }
        activateSession()
        guard settings.voice == .service else { return }
        // The first words and the finish matter most; then in the order they are needed.
        let urgent = lines.filter { $0.kind == .off || $0.kind == .breakaway || $0.kind == .finish }.map(\.text)
        var seen: Set<String> = []
        let wanted = (intro.map(\.text) + urgent + lines.map(\.text) + spares.map(\.line.text) + afterwards).filter { seen.insert($0).inserted }
        fetching = Task { await self.collect(wanted, voice: settings.voiceID) }
    }

    /// The call to the post, while the goats stand at the start. Returns how long it runs, so the
    /// off can wait for it; 0 if the sounds are off.
    @discardableResult
    func fanfare() -> Double {
        guard settings.sounds else { return 0 }
        play("fanfare", volume: 0.9)
        return shots["fanfare"]?.duration ?? 0
    }

    /// The second bugle call, "Assembly": picking is over and the field is going in. A different
    /// call from the first, so the room can tell "pick now" from "too late, watch". Returns how
    /// long it runs, so the caller can wait for it; 0 if the sounds are off.
    @discardableResult
    func assembly() -> Double {
        guard settings.sounds else { return 0 }
        // A race sent off while the first call is still sounding: that one makes way.
        if let first = shots["fanfare"], first.isPlaying {
            first.setVolume(0, fadeDuration: 0.15)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { first.stop() }
        }
        play("assembly", volume: 0.9)
        return shots["assembly"]?.duration ?? 0
    }

    /// The call to the post, on the start screen: the bugle, then what the caller has to say
    /// about it. Ends early if the race starts (or the screen goes) while it is still talking.
    func callToPost(_ lines: [RaceIntroLine], settings: RaceCallSettings) async {
        prepare(call: [], intro: lines, settings: settings)
        let bugle = fanfare()
        guard !lines.isEmpty else { return }
        try? await Task.sleep(nanoseconds: UInt64((bugle + 0.3) * 1_000_000_000))
        for line in lines {
            if Task.isCancelled { return }
            let seconds = await introduce(line.text)
            if Task.isCancelled { return }
            if seconds > 0 { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
        }
    }

    /// Says one line of the introduction, between the call to the post and the off, and returns
    /// how long to leave for it: 0 if there is no voice to say it.
    func introduce(_ text: String) async -> Double {
        let about = RaceCallScript.seconds(toSay: text, pace: settings.energy.pace)
        switch settings.voice {
        case .off:
            return 0
        case .builtIn:
            say(text, about: about)
        case .service:
            // The recording was asked for when the race screen opened; give it a moment more.
            var waited = 0.0
            while clips[text] == nil, !serviceDown, fetching != nil, waited < 4 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return 0 }
                waited += 0.1
            }
            guard clips[text] != nil || serviceDown else { return 0 }
            say(text, about: about)
        }
        return max(0, voiceBusyUntil.timeIntervalSinceNow) + 0.3
    }

    /// The off: the bell, and the hooves and crowd start up under it.
    func off() {
        if settings.sounds {
            play("bell", volume: 1.0)
            loop("hooves", volume: 0.2)
            // The crowd is already there (`gather`); it goes up with the bell.
            if let crowd = loops["crowd"] {
                crowd.setVolume(master * Float(Self.crowd(run: 0, elapsed: 0)), fadeDuration: 0.3)
            } else {
                loop("crowd", volume: Float(Self.crowd(run: 0, elapsed: 0)))
            }
        }
    }

    /// The field is in the gate: the crowd is in and buzzing before the bell.
    func gather() {
        if settings.sounds, loops["crowd"] == nil { loop("crowd", volume: Float(Self.gateCrowd)) }
    }

    /// How loud the crowd is while the field stands in the gate.
    nonisolated static let gateCrowd = 0.32

    /// How loud the crowd is (0 to 1), `run` of the way down the course and `elapsed` seconds
    /// after the off. It cheers the break, settles into a steady noise, builds all the way down
    /// the course, comes to its feet in the stretch, and in the last furlong is as loud as it gets.
    nonisolated static func crowd(run: Double, elapsed: Double) -> Double {
        let run = min(max(run, 0), 1)
        let breakaway = min(max(1 - elapsed / 5, 0), 1)
        let stretch = min(max((run - 0.74) / 0.2, 0), 1)
        let wire = min(max((run - 0.88) / 0.1, 0), 1)
        return min(1, 0.42 + 0.28 * breakaway + 0.18 * pow(run, 1.5) + 0.22 * stretch + 0.18 * wire)
    }

    /// Call this as the race runs. Says whatever is due, keeps the crowd in step with the race,
    /// and returns a line that started just now, for the caption.
    func tick(elapsed: Double, progress: Double) -> RaceCallLine? {
        // The race reports in a few times a second. Between reports the caller keeps his own
        // time, thirty times a second, so the next line starts on the last word of this one
        // and not a fifth of a second later.
        reported = (elapsed, progress, Date())
        if pulse == nil {
            pulse = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.beat() }
            }
        }
        let line = advance(elapsed: elapsed, progress: progress) ?? startedBetween
        startedBetween = nil
        return line
    }

    /// Between two reports from the race: says whatever has come due since.
    private func beat() {
        guard let reported else { return }
        let since = Date().timeIntervalSince(reported.at)
        guard since < 0.6 else { return }   // the race has stopped reporting: so has the caller
        if let line = advance(elapsed: reported.elapsed + since, progress: reported.progress) { startedBetween = line }
    }

    private func advance(elapsed: Double, progress: Double) -> RaceCallLine? {
        let speaking = Date() < voiceBusyUntil
        let wasBusyUntil = voiceBusyUntil
        if settings.sounds {
            // The crowd follows the race (`crowd`), and ducks under the caller, less so in the
            // stretch, where he is shouting over it.
            let run = min(max(progress, 0), 1)
            let stretch = min(max((run - 0.74) / 0.2, 0), 1)
            let swell = Float(Self.crowd(run: run, elapsed: elapsed))
            loops["crowd"]?.setVolume(master * swell * (speaking ? 0.6 + 0.15 * Float(stretch) : 1), fadeDuration: 0.25)
            loops["hooves"]?.setVolume(master * 0.2 * (speaking ? 0.7 : 1), fadeDuration: 0.25)
        }
        var started: RaceCallLine?
        while next < lines.count, started == nil {
            let line = lines[next]
            if line.kind == .finish { break }   // called by `finish()`, on the line itself
            let colour = line.kind == .roast || line.kind == .filler
            if line.time > elapsed {
                // Not due yet. Colour can come early to keep the caller talking; late in the race
                // so can anything else, by a little.
                guard !speaking, line.time - elapsed <= (colour ? Self.eagerness : Self.anticipation(line.excitement)),
                      !colour || leavesRoom(next, from: elapsed) else { break }
            } else if elapsed - line.time > Self.patience {
                next += 1                       // its moment has gone
                continue
            } else if speaking {
                break                           // let the line before it finish
            } else if colour, !leavesRoom(next, from: elapsed) {
                next += 1                       // it would talk over something that matters more
                continue
            }
            next += 1
            say(line.text, about: line.seconds)
            lastSaid[line.text] = elapsed
            started = line
        }
        // Nothing is due and nobody is talking: a short line fills the silence. The further the
        // race has built, the less silence it takes, until down the stretch the call never stops.
        if started == nil, !speaking, next < lines.count, !spares.isEmpty, settings.voice != .off {
            let upcoming = lines[next]
            let colour = upcoming.kind == .roast || upcoming.kind == .filler
            let deadline = upcoming.time + (upcoming.kind == .finish ? -0.15 : colour ? 0.8 : 0.3)
            let recorded = settings.voice != .service || serviceDown
            if let spare = RaceCallScript.spare(among: spares, at: elapsed, deadline: deadline, lengths: lengths, lastSaid: lastSaid,
                                                ready: { recorded || self.clips[$0] != nil }),
               Date().timeIntervalSince(voiceBusyUntil) >= Self.quiet(spare.line.excitement) {
                say(spare.line.text, about: spare.line.seconds)
                lastSaid[spare.line.text] = elapsed
                started = spare.line
            }
        }
        #if DEBUG
        // With `-printCall`, what was actually said and when, and how long the voice had been quiet.
        if let started, ProcessInfo.processInfo.arguments.contains("-printCall") {
            let quiet = min(max(Date().timeIntervalSince(wasBusyUntil), 0), 99)
            print(String(format: "SAID %5.1fs after %.2fs quiet, %.2fs long, %@  %@", elapsed, quiet, lengths[started.text] ?? started.seconds,
                         started.id >= 10_000 ? "spare" : started.kind.rawValue, started.text))
        }
        #endif
        return started
    }

    /// How long a recording is heard for, once the silence at each end is left out.
    nonisolated static func heard(_ duration: Double, _ trim: VoiceTrim.Silence, rate: Float) -> Double {
        max(0.2, duration - trim.lead - trim.tail) / Double(max(rate, 0.5))
    }

    /// The breath between one line and the next: a short one early, none at all at the finish.
    nonisolated static func breath(_ excitement: Double) -> Double { 0.12 * (1 - min(max(excitement, 0), 1)) }

    /// How far ahead of its moment a line about the race (a new leader, the stretch) may be called
    /// once the caller is free: not at all before halfway, about a second in the last strides.
    /// A caller in full cry is always a stride ahead of the picture.
    nonisolated static func anticipation(_ excitement: Double) -> Double { max(0, 1.2 * (min(max(excitement, 0), 1) - 0.3) / 0.7) }

    /// How long a silence the caller lets go by before filling it: most of a second at halfway,
    /// next to nothing in the last strides.
    nonisolated static func quiet(_ excitement: Double) -> Double { max(0.05, 0.9 - 0.9 * min(max(excitement, 0), 1)) }

    /// Whether the line at `index`, started now, is over before the next line that is about
    /// something happening in the race (a new leader, the stretch, the finish).
    private func leavesRoom(_ index: Int, from elapsed: Double) -> Bool {
        guard let event = lines[(index + 1)...].first(where: { $0.kind != .roast && $0.kind != .filler }) else { return true }
        let length = lengths[lines[index].text] ?? lines[index].seconds
        return elapsed + length <= event.time + (event.kind == .finish ? 0 : 0.5)
    }

    /// The winner hits the line: the crowd goes up and the caller calls it over anything else.
    func finish() -> RaceCallLine? {
        pulse?.invalidate()
        pulse = nil
        reported = nil
        if settings.sounds {
            play("roar", volume: 0.8)
            loops["crowd"]?.setVolume(0, fadeDuration: 3.5)
            loops["hooves"]?.setVolume(0, fadeDuration: 2.2)
        }
        guard let line = lines.last(where: { $0.kind == .finish }) else { return nil }
        next = lines.count
        say(line.text, about: line.seconds, interrupting: true)
        return line
    }

    /// A line outside the race itself (the roast on the Winner screen), once the caller is free.
    func afterwards(_ text: String) {
        guard settings.voice != .off, !text.isEmpty else { return }
        Task {
            let wait = voiceBusyUntil.timeIntervalSinceNow + 0.5
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
            if !Task.isCancelled, settings.voice != .off { say(text, about: RaceCallScript.seconds(toSay: text)) }
        }
    }

    /// Back to silence, quickly but not abruptly.
    func stop() {
        fetching?.cancel()
        fetching = nil
        for player in Array(loops.values) + Array(shots.values) + [voice].compactMap({ $0 }) {
            player.setVolume(0, fadeDuration: 0.4)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { player.stop() }
        }
        loops = [:]
        shots = [:]
        voice = nil
        synthesizer.stopSpeaking(at: .immediate)
        voiceBusyUntil = .distantPast
        lines = []
        spares = []
        pulse?.invalidate()
        pulse = nil
        reported = nil
        startedBetween = nil
        next = 0
        serviceDown = false
    }

    // MARK: The Back Office

    /// Says a sample line with the settings given, and reports what went wrong, if anything.
    func test(_ settings: RaceCallSettings, line: String) async -> String? {
        stop()
        // A sample is always of the chosen voice itself, so this is also how to try it again
        // after changing the account's plan.
        standIns = [:]
        notice = nil
        self.settings = settings
        activateSession()
        if settings.sounds { play("bell", volume: 1.0) }
        switch settings.voice {
        case .off:
            return nil
        case .builtIn:
            say(line, about: RaceCallScript.seconds(toSay: line))
            return nil
        case .service:
            do {
                dramas = [line: .driving]
                heats = [line: 0.8]
                let audio = try await speech(for: line, voice: settings.voiceID)
                clips[line] = audio
                say(line, about: RaceCallScript.seconds(toSay: line))
                lastProblem = nil
                return nil
            } catch {
                let problem = (error as? VoiceError)?.message ?? "Something went wrong."
                lastProblem = problem
                return problem
            }
        }
    }

    #if DEBUG
    /// Says one of the comparison takes in the chosen voice, and returns how long it lasts.
    /// A take is recorded once and kept.
    func hear(_ take: ElevenLabs.Take, settings: RaceCallSettings) async throws -> Double {
        stop()
        self.settings = settings
        activateSession()
        let style = "take-" + take.id
        var audio = VoiceClips.shared.cached(take.text, voice: settings.voiceID, style: style)
        if audio == nil {
            guard let key = VoiceKey.read() else { throw VoiceError.noKey }
            let fetched = try await ElevenLabs(key: key).speech(take, voice: settings.voiceID, speed: settings.energy.speed)
            VoiceClips.shared.keep(fetched, for: take.text, voice: settings.voiceID, style: style)
            audio = fetched
        }
        guard let audio, let player = try? AVAudioPlayer(data: audio) else { throw VoiceError.offline }
        let rate = settings.energy.playback(0.8)
        player.enableRate = true
        player.rate = rate
        player.volume = master
        player.play()
        voice = player
        return player.duration / Double(rate)
    }
    #endif

    /// Plays a library voice's own recording, to judge it before adding it to the account.
    func preview(_ voice: LibraryVoice, volume: Int) async -> String? {
        stop()
        settings.volume = volume
        activateSession()
        guard let audio = try? await ElevenLabs.sample(of: voice), let player = try? AVAudioPlayer(data: audio) else {
            return "Couldn't play a sample of \(voice.name)."
        }
        player.volume = master
        player.play()
        self.voice = player
        return nil
    }

    // MARK: Voice

    /// `seconds` is about how long the line takes: when there is nothing to play, the caption
    /// still gets that long before the next one.
    private func say(_ text: String, about seconds: Double, interrupting: Bool = false) {
        switch settings.voice {
        case .off:
            return
        case .builtIn:
            speak(text, interrupting: interrupting)
        case .service:
            guard let audio = clips[text], let player = try? AVAudioPlayer(data: audio) else {
                // No key, no credit, no usable voice: a race is never called by nobody.
                if serviceDown { speak(text, interrupting: interrupting) }
                else if !interrupting { voiceBusyUntil = Date().addingTimeInterval(seconds) }
                return
            }
            if interrupting { voice?.stop() }
            // Quicker than the service will record it, at the same pitch.
            let rate = playback(for: text)
            let trim = trims[text] ?? VoiceTrim.Silence()
            player.enableRate = true
            player.rate = rate
            player.volume = master * settings.energy.loudness(heat(for: text))
            if trim.lead > 0.03 { player.currentTime = trim.lead }
            player.play()
            voice = player
            // Free again on the last word, not at the end of the silence after it: the next
            // line follows a breath later early on, and straight on top of it at the finish.
            voiceBusyUntil = Date().addingTimeInterval(Self.heard(player.duration, trim, rate: rate) + Self.breath(heat(for: text)))
        }
    }

    /// The Apple TV's own voice.
    private func speak(_ text: String, interrupting: Bool) {
        if interrupting { synthesizer.stopSpeaking(at: .immediate) }
        let utterance = AVSpeechUtterance(string: RaceCallScript.cadence(text, drama: dramas[text] ?? .settled))
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        let heat = heat(for: text)
        let pace = dramas[text] == .climax ? RaceCallLine.finishPace : heat
        utterance.rate = settings.energy.speechRate(pace)
        utterance.pitchMultiplier = settings.energy.pitch(heat)
        utterance.volume = master * settings.energy.loudness(heat)
        synthesizer.speak(utterance)
        voiceBusyUntil = Date().addingTimeInterval(RaceCallScript.seconds(toSay: text, pace: settings.energy.pace(pace)))
    }

    /// How far the race has built when this line is said.
    private func heat(for text: String) -> Double {
        heats[text] ?? RaceCallLine.usual(dramas[text] ?? .settled)
    }

    /// How fast this line's recording is played. The finish is the loudest line, not the quickest.
    private func playback(for text: String) -> Float {
        settings.energy.playback(dramas[text] == .climax ? RaceCallLine.finishPace : heat(for: text))
    }

    /// Fetches lines two at a time, in the order given, until told to stop or the service refuses
    /// for a reason that will not get better by asking again.
    private func collect(_ texts: [String], voice: String) async {
        var voiceID = voice
        var voiceName = settings.voiceName
        if voiceID.isEmpty {
            // Nobody has chosen a voice yet: the house announcer, or the most caller-like the account has.
            guard let key = VoiceKey.read() else { lastProblem = VoiceError.noKey.message; serviceDown = true; return }
            guard let starter = await ElevenLabs(key: key).startingVoice() else {
                lastProblem = VoiceError.noVoice.message
                serviceDown = true
                return
            }
            voiceID = starter.id
            voiceName = starter.name
            SettingsStore.shared.settings.call.voiceID = starter.id
            SettingsStore.shared.settings.call.voiceName = starter.name
        }
        // A venue still on the announcer it was started with moves, once, to the account's own
        // Racecaller if it has one. After that the voice is whatever the venue picks.
        if voiceID == ElevenLabs.houseVoice.id, !UserDefaults.standard.bool(forKey: Self.ownCallerChecked), let key = VoiceKey.read(),
           let found = try? await ElevenLabs(key: key).voices() {
            UserDefaults.standard.set(true, forKey: Self.ownCallerChecked)
            if let own = ElevenLabs.ownCaller(among: found) {
                voiceID = own.id
                voiceName = own.name
                SettingsStore.shared.settings.call.voiceID = own.id
                SettingsStore.shared.settings.call.voiceName = own.name
            }
        }
        // A voice this account's plan cannot use: one of the service's stock voices calls instead,
        // and the chosen one stays chosen for when the plan allows it. The first line finds out.
        if let standIn = standIns[voiceID] {
            voiceID = standIn.id
        } else if let first = texts.first {
            do {
                clips[first] = try await speech(for: first, voice: voiceID)
                notice = nil
            } catch VoiceError.needsPlan {
                guard let key = VoiceKey.read(), let found = try? await ElevenLabs(key: key).voices(),
                      let standIn = ElevenLabs.standIn(among: found, for: voiceID) else {
                    lastProblem = VoiceError.needsPlan.message
                    serviceDown = true
                    return
                }
                standIns[voiceID] = standIn
                notice = "\(voiceName.isEmpty ? "The chosen voice" : voiceName) needs a paid ElevenLabs plan, so \(standIn.name) is calling the races for now."
                voiceID = standIn.id
            } catch VoiceError.noVoice {
                // The chosen voice is not on this account: a new key, most likely. Start again as
                // a venue that has not chosen, which puts the house voice on the account.
                guard let key = VoiceKey.read(), let starter = await ElevenLabs(key: key).startingVoice() else {
                    lastProblem = VoiceError.noVoice.message
                    serviceDown = true
                    return
                }
                voiceID = starter.id
                SettingsStore.shared.settings.call.voiceID = starter.id
                SettingsStore.shared.settings.call.voiceName = starter.name
            } catch {
                // Anything else is dealt with line by line below.
            }
        }
        if Task.isCancelled { return }
        var queue = texts[...]
        var stopped = false
        await withTaskGroup(of: (String, Result<Data, Error>).self) { group in
            func add() {
                guard !stopped, let text = queue.popFirst() else { return }
                group.addTask { [voiceID] in
                    do { return (text, .success(try await self.speech(for: text, voice: voiceID))) }
                    catch { return (text, .failure(error)) }
                }
            }
            add()
            add()
            for await (text, result) in group {
                if Task.isCancelled { stopped = true }
                switch result {
                case .success(let audio):
                    let trim = await Task.detached(priority: .userInitiated) { VoiceTrim.silence(in: audio) }.value
                    trims[text] = trim
                    clips[text] = audio
                    if let player = try? AVAudioPlayer(data: audio) {
                        lengths[text] = Self.heard(player.duration, trim, rate: playback(for: text)) + Self.breath(heat(for: text))
                    }
                    lastProblem = nil
                case .failure(let error):
                    let problem = error as? VoiceError ?? .offline
                    lastProblem = problem.message
                    if problem == .noKey || problem == .badKey || problem == .outOfCredit || problem == .noVoice || problem == .needsPlan {
                        stopped = true
                        serviceDown = true
                    }
                }
                add()
            }
        }
    }

    /// One line from the cache, or from the service (and then into the cache).
    private func speech(for text: String, voice: String) async throws -> Data {
        guard !voice.isEmpty else { throw VoiceError.noVoice }
        let energy = settings.energy
        let drama = dramas[text] ?? .settled
        let excitement = heat(for: text)
        let style = ElevenLabs.style(energy, drama: drama, excitement: excitement)
        if let kept = VoiceClips.shared.cached(text, voice: voice, style: style) { return kept }
        guard let key = VoiceKey.read() else { throw VoiceError.noKey }
        let audio = try await ElevenLabs(key: key).speech(text, voice: voice, energy: energy, drama: drama, excitement: excitement)
        VoiceClips.shared.keep(audio, for: text, voice: voice, style: style)
        return audio
    }

    // MARK: Sounds

    private func activateSession() {
        guard !sessionReady else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        sessionReady = true
    }

    private func player(_ name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        return try? AVAudioPlayer(contentsOf: url)
    }

    private func play(_ name: String, volume: Float) {
        guard let player = player(name) else { return }
        player.volume = master * volume
        player.play()
        shots[name] = player
    }

    private func loop(_ name: String, volume: Float) {
        guard let player = player(name) else { return }
        player.numberOfLoops = -1
        player.volume = 0
        player.play()
        player.setVolume(master * volume, fadeDuration: 0.8)
        loops[name] = player
    }
}
