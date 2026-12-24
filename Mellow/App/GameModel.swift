import SwiftUI
import UIKit

@MainActor
final class GameModel: ObservableObject {
    struct Gain: Equatable { let id: Int, amount: Int }

    @Published private(set) var score = 0
    @Published private(set) var best = 0
    @Published private(set) var canUndo = false
    @Published private(set) var isOver = false
    @Published private(set) var gain: Gain?
    @Published private(set) var milestone: Int?

    let board = BoardView()

    private var game: Game
    private var pastBest: Int
    private let store: Store
    private var gains = 0
    private var milestoneTimer: Task<Void, Never>?

    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let firm = UIImpactFeedbackGenerator(style: .medium)
    private let dull = UIImpactFeedbackGenerator(style: .rigid)
    private let notice = UINotificationFeedbackGenerator()

    init() {
        let store = Store()
        self.store = store
        #if DEBUG
        let saved = Debug.start(store.load())
        #else
        let saved = store.load()
        #endif
        game = saved?.game ?? Game()
        pastBest = saved?.pastBest ?? 0
        isOver = game.isOver
        board.show(game)
        board.onSwipe = { [weak self] in self?.swipe($0) }
        sync()
        save()
    }

    // MARK: Playing

    func prepareFeedback() {
        soft.prepare()
        firm.prepare()
    }

    func swipe(_ direction: Direction) {
        guard !game.isOver else { return }
        guard let move = game.move(direction) else {
            board.refuse(direction)
            dull.impactOccurred(intensity: 0.4)
            return
        }
        save()
        board.play(move) { [weak self] in self?.landed(move) }
    }

    private func landed(_ move: Move) {
        sync()
        if let top = move.merges.map(\.power).max() {
            firm.impactOccurred(intensity: min(1, 0.45 + CGFloat(top) * 0.05))
            gains += 1
            gain = Gain(id: gains, amount: move.gained)
        } else {
            soft.impactOccurred(intensity: 0.55)
        }
        if let power = move.milestone?.power { celebrate(1 << power) }
        if game.isOver {
            // Leave a moment to see the final board before covering it.
            Task {
                try? await Task.sleep(nanoseconds: 700_000_000)
                guard game.isOver, !isOver else { return }
                notice.notificationOccurred(.warning)
                withAnimation(.easeOut(duration: 0.35)) { isOver = true }
            }
        }
    }

    func undo() {
        guard let undo = game.undo() else { return }
        save()
        board.play(undo)
        soft.impactOccurred(intensity: 0.8)
        gain = nil
        withAnimation(.easeOut(duration: 0.2)) {
            isOver = false
            milestone = nil
        }
        sync()
    }

    func newGame() {
        pastBest = max(pastBest, game.score)
        game = Game()
        save()
        board.show(game)
        firm.impactOccurred(intensity: 0.7)
        gain = nil
        withAnimation(.easeOut(duration: 0.2)) {
            isOver = false
            milestone = nil
        }
        sync()
    }

    private func celebrate(_ value: Int) {
        notice.notificationOccurred(.success)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.65)) { milestone = value }
        milestoneTimer?.cancel()
        milestoneTimer = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.3)) { milestone = nil }
        }
    }

    private func sync() {
        withAnimation(.easeOut(duration: 0.25)) {
            score = game.score
            best = max(pastBest, game.score)
        }
        canUndo = game.canUndo
    }

    // MARK: Saving

    private func save() { store.save(SaveFile(game: game, pastBest: pastBest)) }
    func flush() { store.flush() }
}

#if DEBUG
/// Launch arguments used by the automatic checks. None of this is in the released app.
enum Debug {
    static func start(_ saved: SaveFile?) -> SaveFile? {
        let args = ProcessInfo.processInfo.arguments
        func value(_ name: String) -> String? {
            args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        }
        if let powers = value("-board")?.split(separator: ",").compactMap({ Int($0) }) {
            return SaveFile(game: Game(powers: powers, score: value("-score").flatMap { Int($0) } ?? 0), pastBest: 0)
        }
        return args.contains("-fresh") ? nil : saved
    }

    /// "-play left,up,…" swipes by itself, so the movement can be filmed.
    @MainActor static func autoplay(_ model: GameModel) async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-play"), i + 1 < args.count else { return }
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        for step in args[i + 1].split(separator: ",") {
            switch step {
            case "left": model.swipe(.left)
            case "right": model.swipe(.right)
            case "up": model.swipe(.up)
            case "down": model.swipe(.down)
            default: model.undo()
            }
            try? await Task.sleep(nanoseconds: 700_000_000)
        }
    }
}
#endif
