import Foundation

var failures = 0
func check(_ ok: Bool, _ name: String) {
    print((ok ? "ok    " : "FAIL  ") + name)
    if !ok { failures += 1 }
}
func filled(_ n: Int, gap: Int) -> [[Kind?]] {
    (0..<n).map { _ in (0..<10).map { $0 == gap ? nil : Kind.t } }
}
func key(_ c: [Cell]) -> [Int] { c.map { $0.y * 10 + $0.x }.sorted() }

for k in Kind.allCases {
    check(key(k.cells(rotation: 4)) == key(k.baseCells), "\(k): four turns return to start")
}

for rows in 1...4 {
    let e = Engine()
    e.start()
    // A vertical bar occupies box column 2, box rows 0...3
    e.debugSet(grid: filled(rows, gap: 9), piece: Piece(kind: .i, rotation: 1, x: 7, y: 15))
    e.hardDrop()
    check(e.phase == .clearing && e.clearingRows.count == rows, "\(rows) row(s) start clearing")
    check(e.lines == rows, "\(rows) row(s) counted")
    check(e.score == 30 + [0, 100, 300, 500, 800][rows], "\(rows) row(s) score = \(e.score)")
    e.tick(1)
    check(e.phase == .falling && e.current != nil, "play resumes after \(rows)")
    let left = e.grid.flatMap { $0 }.filter { $0 != nil }.count
    check(left == 4 - rows, "\(rows) row(s): \(left) blocks left")
}

do {
    let e = Engine(); e.start()
    // Vertical bar against the right wall must kick inward to turn
    e.debugSet(grid: [], piece: Piece(kind: .i, rotation: 1, x: 7, y: 10))
    check(e.rotate(), "bar turns against the wall")
    e.debugSet(grid: [], piece: Piece(kind: .t, rotation: 0, x: 0, y: 10))
    check(!e.move(-1), "wall blocks a move")
    check(e.move(1), "open space allows a move")
}

var worst = 0
for _ in 0..<300 {
    let e = Engine()
    var over = 0
    e.onEvent = { if case .gameOver = $0 { over += 1 } }
    e.start()
    var steps = 0
    while e.phase != .over && steps < 200_000 {
        switch Int.random(in: 0..<12) {
        case 0...2: e.move(-1)
        case 3...5: e.move(1)
        case 6, 7: e.rotate()
        case 8: e.hardDrop()
        default: e.tick(Double.random(in: 0...0.1))
        }
        if let p = e.current, !e.fits(p) { check(false, "piece overlaps the stack"); break }
        steps += 1
    }
    if over != 1 { check(false, "game over fired \(over) times") }
    worst = max(worst, steps)
}
check(worst < 200_000, "300 random games all finish (longest \(worst) steps)")

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
