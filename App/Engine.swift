import Foundation

/// Pure game rules. No UI code, so it can be tested on its own.
/// Coordinates: x grows right, y grows up, (0, 0) is the bottom-left cell.
struct Cell: Equatable {
    var x: Int
    var y: Int
}

enum Kind: Int, CaseIterable {
    case i, o, t, s, z, j, l

    var box: Int { self == .i ? 4 : (self == .o ? 2 : 3) }

    var baseCells: [Cell] {
        let p: [(Int, Int)]
        switch self {
        case .i: p = [(0, 2), (1, 2), (2, 2), (3, 2)]
        case .o: p = [(0, 0), (1, 0), (0, 1), (1, 1)]
        case .t: p = [(1, 2), (0, 1), (1, 1), (2, 1)]
        case .s: p = [(1, 2), (2, 2), (0, 1), (1, 1)]
        case .z: p = [(0, 2), (1, 2), (1, 1), (2, 1)]
        case .j: p = [(0, 2), (0, 1), (1, 1), (2, 1)]
        case .l: p = [(2, 2), (0, 1), (1, 1), (2, 1)]
        }
        return p.map { Cell(x: $0.0, y: $0.1) }
    }

    func cells(rotation: Int) -> [Cell] {
        var c = baseCells
        let n = box
        for _ in 0..<(rotation % 4) {
            c = c.map { Cell(x: $0.y, y: n - 1 - $0.x) }   // clockwise
        }
        return c
    }

    /// Offsets to try when a clockwise turn is blocked.
    func kicks(from rotation: Int) -> [(Int, Int)] {
        switch self {
        case .o:
            return [(0, 0)]
        case .i:
            switch rotation {
            case 0: return [(0, 0), (-2, 0), (1, 0), (-2, -1), (1, 2)]
            case 1: return [(0, 0), (-1, 0), (2, 0), (-1, 2), (2, -1)]
            case 2: return [(0, 0), (2, 0), (-1, 0), (2, 1), (-1, -2)]
            default: return [(0, 0), (1, 0), (-2, 0), (1, -2), (-2, 1)]
            }
        default:
            switch rotation {
            case 0: return [(0, 0), (-1, 0), (-1, 1), (0, -2), (-1, -2)]
            case 1: return [(0, 0), (1, 0), (1, -1), (0, 2), (1, 2)]
            case 2: return [(0, 0), (1, 0), (1, 1), (0, -2), (1, -2)]
            default: return [(0, 0), (-1, 0), (-1, -1), (0, 2), (-1, 2)]
            }
        }
    }
}

struct Piece {
    var kind: Kind
    var rotation = 0
    var x = 0
    var y = 0

    var cells: [Cell] {
        kind.cells(rotation: rotation).map { Cell(x: $0.x + x, y: $0.y + y) }
    }
}

enum GameEvent {
    case moved
    case rotated
    case landed(cells: [Cell], dropped: Int)
    case burst(rows: [Int], cells: [(cell: Cell, kind: Kind)], points: Int)
    case collapsed(rows: [Int])
    case levelUp
    case gameOver
}

final class Engine {
    static let cols = 10
    static let rows = 20
    static let totalRows = 24
    static let clearDuration = 0.38
    static let lockDelay = 0.5

    enum Phase { case falling, clearing, over }

    private(set) var grid: [[Kind?]] = []
    private(set) var current: Piece?
    private(set) var next: Kind = .t
    private(set) var phase: Phase = .over
    private(set) var score = 0
    private(set) var lines = 0
    private(set) var level = 1
    private(set) var clearingRows: [Int] = []
    private(set) var clearElapsed = 0.0

    var onEvent: ((GameEvent) -> Void)?

    private var bag: [Kind] = []
    private var fallTimer = 0.0
    private var lockTimer = 0.0
    private var lockResets = 0

    init() { grid = Engine.emptyGrid() }

    private static func emptyGrid() -> [[Kind?]] {
        Array(repeating: Array(repeating: nil, count: cols), count: totalRows)
    }

    // MARK: Game flow

    func start() {
        grid = Engine.emptyGrid()
        score = 0
        lines = 0
        level = 1
        clearingRows = []
        bag = []
        next = draw()
        phase = .falling
        spawn()
    }

    /// Seconds per row at the current level.
    var fallInterval: Double {
        let l = Double(min(level, 20) - 1)
        return max(0.02, pow(0.8 - l * 0.007, l))
    }

    func tick(_ dt: Double) {
        switch phase {
        case .over:
            return
        case .clearing:
            clearElapsed += dt
            if clearElapsed >= Engine.clearDuration { finishClear() }
        case .falling:
            guard let p = current else { return }
            if !fits(p, dy: -1) {
                fallTimer = 0
                lockTimer += dt
                if lockTimer >= Engine.lockDelay { lock(dropped: 0) }
                return
            }
            fallTimer += dt
            while fallTimer >= fallInterval, let q = current, fits(q, dy: -1) {
                fallTimer -= fallInterval
                current?.y -= 1
                lockTimer = 0
            }
        }
    }

    // MARK: Player input

    @discardableResult
    func move(_ dx: Int) -> Bool {
        guard phase == .falling, let p = current, fits(p, dx: dx) else { return false }
        current?.x += dx
        refreshLock()
        onEvent?(.moved)
        return true
    }

    @discardableResult
    func rotate() -> Bool {
        guard phase == .falling, let p = current else { return false }
        var turned = p
        turned.rotation = (p.rotation + 1) % 4
        for (dx, dy) in p.kind.kicks(from: p.rotation) where fits(turned, dx: dx, dy: dy) {
            turned.x += dx
            turned.y += dy
            current = turned
            refreshLock()
            onEvent?(.rotated)
            return true
        }
        return false
    }

    func hardDrop() {
        guard phase == .falling, let p = current else { return }
        let distance = dropDistance(p)
        current?.y -= distance
        score += distance * 2
        lock(dropped: distance)
    }

    /// Where the current piece would land.
    var ghost: Piece? {
        guard var p = current else { return nil }
        p.y -= dropDistance(p)
        return p
    }

    // MARK: Internals

    private func refreshLock() {
        guard lockResets < 15 else { return }
        lockTimer = 0
        lockResets += 1
    }

    private func dropDistance(_ p: Piece) -> Int {
        var d = 0
        while fits(p, dy: -(d + 1)) { d += 1 }
        return d
    }

    func fits(_ p: Piece, dx: Int = 0, dy: Int = 0) -> Bool {
        for c in p.cells {
            let x = c.x + dx, y = c.y + dy
            if x < 0 || x >= Engine.cols || y < 0 || y >= Engine.totalRows { return false }
            if grid[y][x] != nil { return false }
        }
        return true
    }

    /// Deals all seven shapes in random order before repeating any.
    private func draw() -> Kind {
        if bag.isEmpty { bag = Kind.allCases.shuffled() }
        return bag.removeLast()
    }

    private func spawn() {
        var p = Piece(kind: next)
        p.x = (Engine.cols - p.kind.box) / 2
        let top = p.kind.baseCells.map(\.y).max()!
        p.y = Engine.rows - 1 - top
        fallTimer = 0
        lockTimer = 0
        lockResets = 0
        for lift in 0...2 where fits(p, dy: lift) {
            p.y += lift
            current = p
            next = draw()
            return
        }
        end()
    }

    private func end() {
        current = nil
        phase = .over
        onEvent?(.gameOver)
    }

    private func lock(dropped: Int) {
        guard let p = current else { return }
        for c in p.cells { grid[c.y][c.x] = p.kind }
        current = nil
        onEvent?(.landed(cells: p.cells, dropped: dropped))

        if p.cells.allSatisfy({ $0.y >= Engine.rows }) {
            end()
            return
        }

        let full = (0..<Engine.totalRows).filter { r in grid[r].allSatisfy { $0 != nil } }
        guard !full.isEmpty else {
            spawn()
            return
        }

        let points = [0, 100, 300, 500, 800][full.count] * level
        score += points
        lines += full.count
        clearingRows = full
        clearElapsed = 0
        phase = .clearing
        var burst: [(cell: Cell, kind: Kind)] = []
        for r in full {
            for c in 0..<Engine.cols {
                if let k = grid[r][c] { burst.append((cell: Cell(x: c, y: r), kind: k)) }
            }
        }
        onEvent?(.burst(rows: full, cells: burst, points: points))

        let newLevel = lines / 10 + 1
        if newLevel > level {
            level = newLevel
            onEvent?(.levelUp)
        }
    }

    private func finishClear() {
        let cleared = clearingRows
        var kept: [[Kind?]] = []
        for r in 0..<Engine.totalRows where !cleared.contains(r) { kept.append(grid[r]) }
        while kept.count < Engine.totalRows {
            kept.append(Array(repeating: nil, count: Engine.cols))
        }
        grid = kept
        clearingRows = []
        phase = .falling
        onEvent?(.collapsed(rows: cleared))
        spawn()
    }

    #if DEBUG
    func debugSet(grid g: [[Kind?]], piece: Piece) {
        grid = g + Array(repeating: Array(repeating: nil, count: Engine.cols),
                         count: Engine.totalRows - g.count)
        current = piece
        phase = .falling
        fallTimer = 0
        lockTimer = 0
        lockResets = 0
    }
    #endif
}
