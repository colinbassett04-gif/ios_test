import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "ok    \(what)" : "FAIL  \(what)")
    if !ok { failures += 1 }
}

/// Plays a move and returns the grid without the new tile.
func after(_ powers: [Int], _ d: Direction) -> [Int]? {
    var g = Game(powers: powers)
    guard let m = g.move(d) else { return nil }
    var out = g.powers
    out[m.spawned!.cell] = 0
    return out
}
func row(_ r: [Int]) -> [Int] { r + Array(repeating: 0, count: 12) }
func column(_ c: [Int]) -> [Int] { c.flatMap { [$0, 0, 0, 0] } }

// Sliding and merging
check(after(row([1, 0, 0, 1]), .left) == row([2, 0, 0, 0]), "equal tiles merge across a gap")
check(after(row([1, 1, 1, 1]), .left) == row([2, 2, 0, 0]), "four equal tiles make two pairs")
check(after(row([1, 1, 2, 0]), .left) == row([2, 2, 0, 0]), "a merged tile doesn't merge again")
check(after(row([1, 1, 1, 0]), .left) == row([2, 1, 0, 0]), "left merges the leftmost pair")
check(after(row([1, 1, 1, 0]), .right) == row([0, 0, 1, 2]), "right merges the rightmost pair")
check(after(column([1, 1, 1, 0]), .up) == column([2, 1, 0, 0]), "up merges the top pair")
check(after(column([1, 1, 1, 0]), .down) == column([0, 0, 1, 2]), "down merges the bottom pair")
check(after(row([1, 2, 3, 4]), .left) == nil, "a move that shifts nothing is refused")

// Beyond 2048
var big = Game(powers: row([11, 11, 0, 0]))
let m = big.move(.left)!
check(big.powers[0] == 12 && m.gained == 4096, "2048 + 2048 makes 4096")
check(m.milestone?.power == 12, "4096 is celebrated")
check(!big.isOver && Direction.allCases.contains { big.move($0) != nil }, "the game carries on after 2048")
check(after(row([17, 17, 0, 0]), .left) == row([18, 0, 0, 0]), "131072 isn't a ceiling")

// Game over
let stuck = [1, 2, 1, 2, 2, 1, 2, 1, 1, 2, 1, 2, 2, 1, 2, 1]
check(Game(powers: stuck).isOver, "a full board with no pairs is over")
var pair = stuck; pair[15] = 2
check(!Game(powers: pair).isOver, "a full board with a pair isn't over")

// Whole games: totals add up, every undo is exact, and saves survive a round trip
var steps = 0, exact = true, sums = true, saves = true, ended = true
for _ in 0..<300 {
    var g = Game()
    var trail: [Game] = []
    while let d = Direction.allCases.shuffled().first(where: { var c = g; return c.move($0) != nil }) {
        trail.append(g)
        let before = g.tiles.reduce(0) { $0 + $1.value }
        let move = g.move(d)!
        if g.tiles.reduce(0, { $0 + $1.value }) != before + move.spawned!.value { sums = false }
        if !g.isValid { saves = false }
        steps += 1
    }
    if !g.isOver { ended = false }
    let copy = try! JSONDecoder().decode(Game.self, from: JSONEncoder().encode(g))
    if copy != g || !copy.isValid { saves = false }
    g = copy
    var undone = 0
    while g.canUndo {
        let u = g.undo()!
        let past = trail.removeLast()
        if g.tiles != past.tiles || g.score != past.score || u.tiles != past.tiles { exact = false }
        undone += 1
    }
    if undone != min(Game.undoLimit, undone + trail.count) { exact = false }
}
check(sums, "tile totals add up over \(steps) moves")
check(ended, "games end only when no move is left")
check(exact, "undo steps back exactly, up to \(Game.undoLimit) moves")
check(saves, "a saved game loads back identical, undo history included")

// Undo tells the board where split tiles come from
var split = Game(powers: row([1, 0, 1, 0]))
let merge = split.move(.right)!.merges[0]
check(split.undo()!.splits == [merge.consumed: 3], "undo splits a merged tile apart")

// The save file on disk
let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let store = Store(folder: folder)
check(store.load() == nil, "no save on first launch")
store.save(SaveFile(game: big, pastBest: 99))
store.flush()
check(Store(folder: folder).load()?.game == big && Store(folder: folder).load()?.pastBest == 99, "the save file reloads")
try! Data("{\"game\":".utf8).write(to: folder.appendingPathComponent("game.json"))
check(store.load() == nil, "a damaged save is ignored")

// Swipes
check(Direction(dx: 30, dy: 4, threshold: 20) == .right, "swipe right")
check(Direction(dx: -3, dy: -25, threshold: 20) == .up, "swipe up")
check(Direction(dx: 10, dy: 3, threshold: 20) == nil, "a short drag waits")
check(Direction(dx: 25, dy: 24, threshold: 20) == nil, "an unclear diagonal waits")
check(Direction(dx: 60, dy: 55, threshold: 20) == .right, "a long diagonal picks its main direction")

print(failures == 0 ? "ALL TESTS PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
