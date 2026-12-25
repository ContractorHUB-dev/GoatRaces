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

    @ObservationIgnored private var settings = RaceCallSettings()
    @ObservationIgnored private var lines: [RaceCallLine] = []
    @ObservationIgnored private var next = 0
    /// Spoken lines that have arrived, by what they say.
    @ObservationIgnored private var clips: [String: Data] = [:] {
        didSet { lengths = lengths.filter { clips[$0.key] != nil } }
    }
    /// How long each arrived line really takes to say, at the speed it will be played.
    @ObservationIgnored private var lengths: [String: Double] = [:]
    /// How worked up the caller is for each line: the call builds from the off to the line.
    @ObservationIgnored private var dramas: [String: RaceCallLine.Drama] = [:]
    @ObservationIgnored private var fetching: Task<Void, Never>?
    @ObservationIgnored private var loops: [String: AVAudioPlayer] = [:]
    @ObservationIgnored private var shots: [String: AVAudioPlayer] = [:]
    @ObservationIgnored private var voice: AVAudioPlayer?
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var voiceBusyUntil = Date.distantPast
    @ObservationIgnored private var sessionReady = false

    /// How late a line may start and still be worth saying.
    private static let patience = 1.6
    /// How early the running order or a roast may start, when the caller got through the last
    /// line quicker than the script allowed for. Lines about something happening wait for it.
    private static let eagerness = 2.0

    private var master: Float { Float(settings.volume) / 100 }

    // MARK: The race

    /// Gets ready for one race: remembers the call and starts collecting its lines.
    /// `afterwards` are lines for the Winner screen, fetched last.
    func prepare(call: [RaceCallLine], afterwards: [String] = [], settings: RaceCallSettings) {
        stop()
        self.settings = settings
        lines = call.sorted { $0.time < $1.time }
        next = 0
        clips = [:]
        dramas = [:]
        for line in lines { dramas[line.text] = max(line.drama, dramas[line.text] ?? .settled) }
        activateSession()
        guard settings.voice == .service else { return }
        // The first words and the finish matter most; then in the order they are needed.
        let urgent = lines.filter { $0.kind == .off || $0.kind == .breakaway || $0.kind == .finish }.map(\.text)
        var seen: Set<String> = []
        let wanted = (urgent + lines.map(\.text) + afterwards).filter { seen.insert($0).inserted }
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

    /// The off: the bell, and the hooves and crowd start up under it.
    func off() {
        if settings.sounds {
            play("bell", volume: 0.6)
            loop("hooves", volume: 0.2)
            loop("crowd", volume: 0.1)
        }
    }

    /// Call this as the race runs. Says whatever is due, keeps the crowd in step with the race,
    /// and returns a line that started just now, for the caption.
    func tick(elapsed: Double, progress: Double) -> RaceCallLine? {
        let speaking = Date() < voiceBusyUntil
        if settings.sounds {
            // The crowd builds all the way down the course, comes to its feet in the stretch, and
            // ducks under the caller, who by then is shouting over it.
            let run = min(max(progress, 0), 1)
            let stretch = min(max((run - 0.74) / 0.2, 0), 1)
            let swell = Float(0.10 + 0.30 * pow(run, 1.5) + 0.26 * stretch)
            loops["crowd"]?.setVolume(master * swell * (speaking ? 0.6 + 0.15 * Float(stretch) : 1), fadeDuration: 0.25)
            loops["hooves"]?.setVolume(master * 0.2 * (speaking ? 0.7 : 1), fadeDuration: 0.25)
        }
        var started: RaceCallLine?
        while next < lines.count, started == nil {
            let line = lines[next]
            if line.kind == .finish { break }   // called by `finish()`, on the line itself
            let colour = line.kind == .roast || line.kind == .filler
            if line.time > elapsed {
                // Not due yet. Colour can come early to keep the caller talking.
                guard colour, !speaking, line.time - elapsed <= Self.eagerness, leavesRoom(next, from: elapsed) else { break }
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
            started = line
        }
        return started
    }

    /// Whether the line at `index`, started now, is over before the next line that is about
    /// something happening in the race (a new leader, the stretch, the finish).
    private func leavesRoom(_ index: Int, from elapsed: Double) -> Bool {
        guard let event = lines[(index + 1)...].first(where: { $0.kind != .roast && $0.kind != .filler }) else { return true }
        let length = lengths[lines[index].text] ?? lines[index].seconds
        return elapsed + length <= event.time + (event.kind == .finish ? 0 : 0.5)
    }

    /// The winner hits the line: the crowd goes up and the caller calls it over anything else.
    func finish() -> RaceCallLine? {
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
        next = 0
    }

    // MARK: The Back Office

    /// Says a sample line with the settings given, and reports what went wrong, if anything.
    func test(_ settings: RaceCallSettings, line: String) async -> String? {
        stop()
        self.settings = settings
        activateSession()
        if settings.sounds { play("bell", volume: 0.5) }
        switch settings.voice {
        case .off:
            return nil
        case .builtIn:
            say(line, about: RaceCallScript.seconds(toSay: line))
            return nil
        case .service:
            do {
                dramas = [line: .driving]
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
            if interrupting { synthesizer.stopSpeaking(at: .immediate) }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            let drama = dramas[text] ?? .settled
            utterance.rate = settings.energy.speechRate(drama)
            utterance.pitchMultiplier = settings.energy.pitch(drama)
            utterance.volume = master * settings.energy.loudness(drama)
            synthesizer.speak(utterance)
            voiceBusyUntil = Date().addingTimeInterval(RaceCallScript.seconds(toSay: text, pace: settings.energy.pace))
        case .service:
            guard let audio = clips[text], let player = try? AVAudioPlayer(data: audio) else {
                if !interrupting { voiceBusyUntil = Date().addingTimeInterval(seconds) }
                return
            }
            if interrupting { voice?.stop() }
            // Quicker than the service will record it, at the same pitch.
            let drama = dramas[text] ?? .settled
            let rate = settings.energy.playback(drama)
            player.enableRate = true
            player.rate = rate
            player.volume = master * settings.energy.loudness(drama)
            player.play()
            voice = player
            voiceBusyUntil = Date().addingTimeInterval(player.duration / Double(rate) + 0.1)
        }
    }

    /// Fetches lines two at a time, in the order given, until told to stop or the service refuses
    /// for a reason that will not get better by asking again.
    private func collect(_ texts: [String], voice: String) async {
        var voiceID = voice
        if voiceID.isEmpty {
            // Nobody has chosen a voice yet: take the one that sounds most like a race caller.
            guard let key = VoiceKey.read() else { lastProblem = VoiceError.noKey.message; return }
            guard let found = try? await ElevenLabs(key: key).voices(), let best = ElevenLabs.bestCaller(among: found) else {
                lastProblem = VoiceError.noVoice.message
                return
            }
            voiceID = best.id
            SettingsStore.shared.settings.call.voiceID = best.id
            SettingsStore.shared.settings.call.voiceName = best.name
        }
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
                    clips[text] = audio
                    if let player = try? AVAudioPlayer(data: audio) {
                        lengths[text] = player.duration / Double(settings.energy.playback(dramas[text] ?? .settled)) + 0.1
                    }
                    lastProblem = nil
                case .failure(let error):
                    let problem = error as? VoiceError ?? .offline
                    lastProblem = problem.message
                    if problem == .noKey || problem == .badKey || problem == .outOfCredit || problem == .noVoice { stopped = true }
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
        let style = ElevenLabs.style(energy, drama: drama)
        if let kept = VoiceClips.shared.cached(text, voice: voice, style: style) { return kept }
        guard let key = VoiceKey.read() else { throw VoiceError.noKey }
        let audio = try await ElevenLabs(key: key).speech(text, voice: voice, energy: energy, drama: drama)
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
