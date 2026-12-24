import Foundation

struct SaveFile: Codable {
    var game: Game
    /// Best score from finished games. The game in progress is counted separately, so undoing
    /// a move that set a record takes the record back too.
    var pastBest: Int
}

/// Keeps the current game on disk. It is written after every move, so nothing is lost even if
/// the app is force-quit or the phone dies.
final class Store {
    private let url: URL
    private let queue = DispatchQueue(label: "save", qos: .userInitiated)

    init(folder: URL? = nil) {
        let folder = folder ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appendingPathComponent("game.json")
    }

    func load() -> SaveFile? {
        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(SaveFile.self, from: data),
              file.game.isValid else { return nil }
        return file
    }

    func save(_ file: SaveFile) {
        queue.async { [url] in
            guard let data = try? JSONEncoder().encode(file) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Waits for any pending save to reach the disk.
    func flush() { queue.sync {} }
}
