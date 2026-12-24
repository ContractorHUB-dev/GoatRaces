import Foundation

/// Append-only audit log of every race. Lives in Application Support as JSON.
/// Disputed outcome? Replay the seed through RaceEngine with the recorded config
/// and the rolls will match exactly.
final class RaceHistory {
    private let fileURL: URL
    private let queue = DispatchQueue(label: "goatraces.history", qos: .utility)

    init(filename: String = "race-history.json") {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        self.fileURL = base.appendingPathComponent(filename)
    }

    func record(_ result: RaceResult) {
        queue.async { [fileURL] in
            var entries = Self.load(from: fileURL)
            entries.append(result)
            guard let data = try? JSONEncoder().encode(entries) else { return }
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func all() -> [RaceResult] {
        Self.load(from: fileURL)
    }

    private static func load(from url: URL) -> [RaceResult] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([RaceResult].self, from: data)) ?? []
    }
}
