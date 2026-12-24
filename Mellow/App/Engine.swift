import Foundation

/// The rules of the game, with no UI. Cells are numbered 0-15, left to right, top to bottom.
/// A tile's `power` is its exponent: power 1 shows 2, power 11 shows 2048, and there is no upper limit.

enum Direction: Int, Codable, CaseIterable {
    case up, down, left, right

    /// The direction of a swipe, or nil while it is too short or too diagonal to be sure.
    init?(dx: Double, dy: Double, threshold: Double) {
        let along = max(abs(dx), abs(dy)), across = min(abs(dx), abs(dy))
        guard along >= threshold else { return nil }
        guard along >= across * 1.25 || along >= threshold * 2.5 else { return nil }
        if abs(dx) > abs(dy) {
            self = dx > 0 ? .right : .left
        } else {
            self = dy > 0 ? .down : .up
        }
    }

    /// The cell `depth` steps in from the wall the tiles slide towards.
    fileprivate func cell(lane: Int, depth: Int) -> Int {
        switch self {
        case .up: return depth * 4 + lane
        case .down: return (3 - depth) * 4 + lane
        case .left: return lane * 4 + depth
        case .right: return lane * 4 + (3 - depth)
        }
    }
}

struct Tile: Equatable, Codable {
    var id: Int
    var power: Int
    var cell: Int

    var value: Int { 1 << power }

    init(id: Int, power: Int, cell: Int) {
        self.id = id
        self.power = power
        self.cell = cell
    }

    // Stored as [id, power, cell] to keep the save file small.
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        id = try c.decode(Int.self)
        power = try c.decode(Int.self)
        cell = try c.decode(Int.self)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(id)
        try c.encode(power)
        try c.encode(cell)
    }
}

/// What one swipe did, in enough detail to animate it.
struct Move {
    struct Slide { let id: Int, from: Int, to: Int }
    struct Merge { let survivor: Int, consumed: Int, cell: Int, power: Int }

    let direction: Direction
    var slides: [Slide] = []
    var merges: [Merge] = []
    var gained = 0
    var spawned: Tile?
    /// Set the first time a game reaches 2048, and each higher tile after that.
    var milestone: Merge?
}

/// What an undo did: the tiles as they were, and where each un-merged tile splits off from.
struct Undo {
    let tiles: [Tile]
    let splits: [Int: Int]
}

struct Game: Codable, Equatable {
    struct Snapshot: Codable, Equatable {
        let tiles: [Tile]
        let score: Int
        let direction: Direction
    }

    static let undoLimit = 200

    private(set) var tiles: [Tile] = []
    private(set) var score = 0
    private(set) var history: [Snapshot] = []
    private var nextID = 0
    private var celebrated = 10

    init() {
        spawn()
        spawn()
    }

    /// A set position, given as 16 powers with 0 for empty cells.
    init(powers: [Int], score: Int = 0) {
        self.score = score
        for (cell, power) in powers.prefix(16).enumerated() where power > 0 {
            tiles.append(Tile(id: nextID, power: power, cell: cell))
            nextID += 1
        }
        celebrated = max(10, tiles.map(\.power).max() ?? 0)
    }

    var powers: [Int] {
        var grid = Array(repeating: 0, count: 16)
        for t in tiles { grid[t.cell] = t.power }
        return grid
    }

    var canUndo: Bool { !history.isEmpty }

    var isOver: Bool {
        guard tiles.count == 16 else { return false }
        let g = powers
        for i in 0..<16 {
            if i % 4 < 3, g[i] == g[i + 1] { return false }
            if i < 12, g[i] == g[i + 4] { return false }
        }
        return true
    }

    /// Plays one swipe. Returns nil, and changes nothing, if no tile can move that way.
    mutating func move(_ direction: Direction) -> Move? {
        guard var (after, move) = Game.slide(tiles, direction) else { return nil }
        history.append(Snapshot(tiles: tiles, score: score, direction: direction))
        if history.count > Game.undoLimit { history.removeFirst(history.count - Game.undoLimit) }
        swap(&tiles, &after)
        score += move.gained
        move.spawned = spawn()
        if let top = move.merges.max(by: { $0.power < $1.power }), top.power > celebrated {
            celebrated = top.power
            move.milestone = top
        }
        return move
    }

    mutating func undo() -> Undo? {
        guard let last = history.popLast() else { return nil }
        tiles = last.tiles
        score = last.score
        var splits: [Int: Int] = [:]
        for merge in Game.slide(last.tiles, last.direction)?.1.merges ?? [] {
            splits[merge.consumed] = merge.cell
        }
        return Undo(tiles: tiles, splits: splits)
    }

    @discardableResult
    private mutating func spawn() -> Tile? {
        let taken = Set(tiles.map(\.cell))
        guard let cell = (0..<16).filter({ !taken.contains($0) }).randomElement() else { return nil }
        let tile = Tile(id: nextID, power: Int.random(in: 0..<10) == 0 ? 2 : 1, cell: cell)
        nextID += 1
        tiles.append(tile)
        return tile
    }

    private static func slide(_ tiles: [Tile], _ direction: Direction) -> ([Tile], Move)? {
        var grid = [Tile?](repeating: nil, count: 16)
        for t in tiles { grid[t.cell] = t }

        var move = Move(direction: direction)
        var result: [Tile] = []
        for lane in 0..<4 {
            var filled = 0
            var mergeable: Int?     // index in `result` of the last tile, if it hasn't merged yet
            for depth in 0..<4 {
                guard var tile = grid[direction.cell(lane: lane, depth: depth)] else { continue }
                let from = tile.cell
                if let i = mergeable, result[i].power == tile.power {
                    result[i].power += 1
                    let into = result[i]
                    move.merges.append(.init(survivor: into.id, consumed: tile.id,
                                             cell: into.cell, power: into.power))
                    move.slides.append(.init(id: tile.id, from: from, to: into.cell))
                    move.gained += into.value
                    mergeable = nil
                } else {
                    tile.cell = direction.cell(lane: lane, depth: filled)
                    filled += 1
                    if tile.cell != from {
                        move.slides.append(.init(id: tile.id, from: from, to: tile.cell))
                    }
                    mergeable = result.count
                    result.append(tile)
                }
            }
        }
        return move.slides.isEmpty ? nil : (result, move)
    }

    // MARK: Checking a loaded save

    /// False if a save file holds an impossible position, which would otherwise crash the board.
    var isValid: Bool {
        guard score >= 0, Game.isValid(tiles, below: nextID) else { return false }
        return history.allSatisfy { $0.score >= 0 && Game.isValid($0.tiles, below: nextID) }
    }

    private static func isValid(_ tiles: [Tile], below nextID: Int) -> Bool {
        !tiles.isEmpty
            && Set(tiles.map(\.cell)).count == tiles.count
            && Set(tiles.map(\.id)).count == tiles.count
            && tiles.allSatisfy { (0..<16).contains($0.cell) && (1...40).contains($0.power)
                                  && (0..<nextID).contains($0.id) }
    }
}
