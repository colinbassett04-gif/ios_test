import SwiftUI
import UIKit

@MainActor
final class GameModel: ObservableObject {
    enum Screen { case title, playing, paused, over }

    @Published private(set) var screen: Screen = .title
    @Published private(set) var score = 0
    @Published private(set) var lines = 0
    @Published private(set) var level = 1
    @Published private(set) var next: Kind = .t
    @Published private(set) var best = UserDefaults.standard.integer(forKey: "best")
    @Published private(set) var newBest = false

    let engine = Engine()
    let scene = GameScene()

    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)

    init() {
        scene.model = self
        engine.onEvent = { [weak self] event in self?.handle(event) }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { runDemo() }
        #endif
    }

    func start() {
        newBest = false
        scene.resetEffects()
        engine.start()
        screen = .playing
        sync()
        medium.prepare()
    }

    func pause() { if screen == .playing { screen = .paused } }
    func resume() { if screen == .paused { screen = .playing } }

    func tick(_ dt: Double) {
        guard screen == .playing else { return }
        engine.tick(dt)
        sync()
    }

    func move(_ dx: Int) { if screen == .playing { engine.move(dx) } }
    func rotate() { if screen == .playing { engine.rotate() } }
    func drop() {
        guard screen == .playing else { return }
        engine.hardDrop()
        sync()
    }

    /// Publish only real changes, so SwiftUI isn't redrawn every frame.
    private func sync() {
        if score != engine.score { score = engine.score }
        if lines != engine.lines { lines = engine.lines }
        if level != engine.level { level = engine.level }
        if next != engine.next { next = engine.next }
    }

    private func handle(_ event: GameEvent) {
        scene.handle(event)
        switch event {
        case .moved, .rotated:
            light.impactOccurred(intensity: 0.5)
        case .landed(_, let dropped):
            if dropped > 0 { medium.impactOccurred() }
        case .burst(let rows, _, _):
            heavy.impactOccurred()
            if rows.count >= 4 {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        case .gameOver:
            sync()
            if score > best {
                best = score
                newBest = true
                UserDefaults.standard.set(best, forKey: "best")
            }
            screen = .over
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .collapsed, .levelUp:
            break
        }
    }

    #if DEBUG
    /// Used by the automatic build to film the game: clears four rows on a loop.
    private func runDemo() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            start()
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            while true {
                var g: [[Kind?]] = []
                for r in 0..<4 {
                    var row: [Kind?] = []
                    for c in 0..<9 { row.append(Kind.allCases[(c / 2 + r * 3) % 7]) }
                    row.append(nil)
                    g.append(row)
                }
                var above: [Kind?] = Array(repeating: nil, count: 10)
                for c in [0, 1, 2, 5, 6] { above[c] = .j }
                g.append(above)
                engine.debugSet(grid: g, piece: Piece(kind: .i, rotation: 1, x: 7, y: 14))
                try? await Task.sleep(nanoseconds: 700_000_000)
                drop()
                try? await Task.sleep(nanoseconds: 1_800_000_000)
            }
        }
    }
    #endif
}
