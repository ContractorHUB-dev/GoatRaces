import AVFoundation
import Foundation

/// How much of a recording is silence at its start and at its end.
///
/// A line comes back from the voice service with a quarter of a second of nothing after the last
/// word. Left in, every line is followed by that much dead air, which is most of the gap between
/// two lines of a call. Knowing it, the next line can start on the last word instead.
enum VoiceTrim {
    struct Silence: Equatable {
        var lead = 0.0
        var tail = 0.0
    }

    /// `floor` is the level below which it counts as silence (about -38 dB).
    /// `type` is the kind of file `audio` is.
    static func silence(in audio: Data, type: String = "mp3", floor: Float = 0.0125) -> Silence {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("trim-\(UUID().uuidString).\(type)")
        defer { try? FileManager.default.removeItem(at: url) }
        guard (try? audio.write(to: url)) != nil, let file = try? AVAudioFile(forReading: url), file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let samples = buffer.floatChannelData?[0] else { return Silence() }
        let count = Int(buffer.frameLength)
        let rate = file.processingFormat.sampleRate
        guard count > 0, rate > 0 else { return Silence() }
        var first = 0
        while first < count, abs(samples[first]) < floor { first += 1 }
        guard first < count else { return Silence() }    // nothing but silence: leave it alone
        var last = count - 1
        while last > first, abs(samples[last]) < floor { last -= 1 }
        // Never more than a recording plausibly has: a quiet word is not silence.
        return Silence(lead: min(Double(first) / rate, 0.3), tail: min(Double(count - 1 - last) / rate, 0.6))
    }
}
