import SwiftUI
import UIKit

/// Draws the board and plays every movement on it. It is told what happened (`Move`, `Undo`)
/// and never decides anything about the rules.
final class BoardView: UIView {
    static let slideTime = 0.14

    private let tray = UIView()     // everything, so the whole board can be nudged
    private let glows = UIView()
    private let tiles = UIView()
    private let sparks = UIView()
    private let wells = (0..<16).map { _ in UIView() }
    private var views: [Int: TileView] = [:]
    private var cells: [Int: Int] = [:]     // tile id -> cell
    private var laidOutWidth: CGFloat = 0

    /// What happens when the sliding tiles arrive: merges pop, the new tile appears.
    private var landing: (() -> Void)?
    private var landingTimer: DispatchWorkItem?

    private var calm: Bool { UIAccessibility.isReduceMotionEnabled }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(tray)
        tray.backgroundColor = Theme.tray
        tray.layer.cornerCurve = .continuous
        for well in wells {
            well.backgroundColor = Theme.well
            well.layer.cornerCurve = .continuous
            tray.addSubview(well)
        }
        for layer in [glows, tiles, sparks] { tray.addSubview(layer) }
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityIdentifier = "board"
        accessibilityLabel = "Game board"
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Layout

    private var gap: CGFloat { bounds.width * 0.03 }
    private var side: CGFloat { max(0, (bounds.width - gap * 5) / 4) }

    private func center(_ cell: Int) -> CGPoint {
        CGPoint(x: gap + side / 2 + CGFloat(cell % 4) * (side + gap),
                y: gap + side / 2 + CGFloat(cell / 4) * (side + gap))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.width != laidOutWidth else { return }
        laidOutWidth = bounds.width
        UIView.performWithoutAnimation {
            tray.frame = bounds
            tray.layer.cornerRadius = side * 0.2 + gap
            for v in [glows, tiles, sparks] { v.frame = bounds }
            for (i, well) in wells.enumerated() {
                well.bounds = CGRect(x: 0, y: 0, width: side, height: side)
                well.center = center(i)
                well.layer.cornerRadius = side * 0.2
            }
            for (id, view) in views {
                view.resize(side)
                if let cell = cells[id] { view.center = center(cell) }
            }
        }
    }

    // MARK: Tiles

    @discardableResult
    private func add(_ tile: Tile, at cell: Int? = nil) -> TileView {
        let view = TileView(power: tile.power, side: side)
        view.center = center(cell ?? tile.cell)
        tiles.addSubview(view)
        views[tile.id] = view
        cells[tile.id] = tile.cell
        return view
    }

    private func remove(_ id: Int) -> TileView? {
        cells[id] = nil
        return views.removeValue(forKey: id)
    }

    private func slide(_ duration: Double, _ curve: UIView.AnimationOptions, _ changes: @escaping () -> Void) {
        UIView.animate(withDuration: duration, delay: 0, options: [curve, .beginFromCurrentState], animations: changes)
    }

    /// Shows a different game: the old tiles shrink away and the new ones pop in.
    func show(_ game: Game) {
        settle()
        for (i, id) in views.keys.sorted(by: { cells[$0]! < cells[$1]! }).enumerated() {
            remove(id)?.vanish(delay: Double(i) * 0.012)
        }
        for tile in game.tiles { add(tile).appear() }
        describe()
    }

    func play(_ move: Move, landed: @escaping () -> Void) {
        settle()
        for merge in move.merges {
            if let v = views[merge.consumed] { tiles.sendSubviewToBack(v) }
        }
        slide(Self.slideTime, .curveEaseOut) {
            for s in move.slides {
                self.views[s.id]?.center = self.center(s.to)
                self.cells[s.id] = s.to
            }
        }
        landing = { [unowned self] in
            land(move)
            landed()
        }
        // Slightly before the slide ends, while the tiles are easing to a stop, so the pop
        // carries on from the movement instead of waiting for it.
        let timer = DispatchWorkItem { [weak self] in self?.settle() }
        landingTimer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.slideTime * 0.82, execute: timer)
    }

    /// Finishes the current move right now. A quick second swipe calls this so it never has to wait.
    private func settle() {
        landingTimer?.cancel()
        landingTimer = nil
        let action = landing
        landing = nil
        action?()
    }

    private func land(_ move: Move) {
        let merged = Set(move.merges.flatMap { [$0.survivor, $0.consumed] })
        let horizontal = move.direction == .left || move.direction == .right
        for merge in move.merges {
            remove(merge.consumed)?.removeFromSuperview()
            guard let view = views[merge.survivor] else { continue }
            view.power = merge.power
            tiles.bringSubviewToFront(view)
            view.pop(calm ? 0.04 : min(0.24, 0.11 + CGFloat(merge.power) * 0.011))
            if !calm {
                glow(merge)
                if merge.power >= 7 { burst(merge, count: 4 + merge.power, reach: 1) }
            }
        }
        if !calm {
            for s in move.slides where !merged.contains(s.id) {
                let distance = max(abs(s.from % 4 - s.to % 4), abs(s.from / 4 - s.to / 4))
                views[s.id]?.squash(horizontal: horizontal, amount: 0.006 + 0.005 * CGFloat(distance))
            }
            // Barely there, only when something merged, and with no rebound: any more reads as a shake.
            if !move.merges.isEmpty {
                let push = min(1.2, 0.5 + CGFloat(move.merges.count) * 0.2)
                nudge(move.direction, [0, push, push * 0.4, 0], 0.26)
            }
        }
        if let tile = move.spawned { add(tile).appear() }
        if let top = move.milestone, !calm { burst(top, count: 34, reach: 2.6) }
        describe()
    }

    /// Slides tiles back to where they were and splits merged pairs apart again.
    func play(_ undo: Undo) {
        settle()
        let keep = Set(undo.tiles.map(\.id))
        for id in views.keys where !keep.contains(id) { remove(id)?.vanish() }
        for tile in undo.tiles {
            if let view = views[tile.id] {
                cells[tile.id] = tile.cell
                if view.power != tile.power {
                    view.power = tile.power
                    view.pop(0.06)
                }
            } else {
                tiles.sendSubviewToBack(add(tile, at: undo.splits[tile.id]))
            }
        }
        slide(0.2, .curveEaseInOut) {
            for tile in undo.tiles { self.views[tile.id]?.center = self.center(tile.cell) }
        }
        describe()
    }

    /// Nothing can move that way: the board leans over and comes back.
    func refuse(_ direction: Direction) {
        nudge(direction, calm ? [0, 2, 0, 0] : [0, 4, -0.8, 0], 0.28)
    }

    // MARK: Effects

    private func nudge(_ direction: Direction, _ offsets: [CGFloat], _ duration: Double) {
        let horizontal = direction == .left || direction == .right
        let sign: CGFloat = direction == .right || direction == .down ? 1 : -1
        tray.layer.add(keyframes(horizontal ? "transform.translation.x" : "transform.translation.y",
                                 offsets.map { $0 * sign }, [0, 0.3, 0.7, 1], duration), forKey: "nudge")
    }

    /// A soft halo in the new tile's colour, spreading out from under it.
    private func glow(_ merge: Move.Merge) {
        let halo = UIView(frame: CGRect(x: 0, y: 0, width: side, height: side))
        halo.center = center(merge.cell)
        halo.backgroundColor = Theme.tile(merge.power).deepened(0.35)
        halo.layer.cornerRadius = side * 0.2
        halo.layer.cornerCurve = .continuous
        halo.alpha = 0.6
        glows.addSubview(halo)
        let spread = min(1.6, 1.26 + CGFloat(merge.power) * 0.025)
        UIView.animate(withDuration: 0.42, delay: 0, options: .curveEaseOut) {
            halo.transform = CGAffineTransform(scaleX: spread, y: spread)
            halo.alpha = 0
        } completion: { _ in halo.removeFromSuperview() }
    }

    private func burst(_ merge: Move.Merge, count: Int, reach: CGFloat) {
        let origin = center(merge.cell)
        for i in 0..<count {
            let size = side * .random(in: 0.06...0.13)
            let dot = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
            dot.layer.cornerRadius = size / 2
            dot.backgroundColor = reach > 1 ? Theme.tile(3 + i % 12).deepened(0.3) : Theme.tile(merge.power).deepened(0.3)
            let angle = (CGFloat(i) + .random(in: -0.35...0.35)) / CGFloat(count) * 2 * .pi
            let start = side * .random(in: 0.55...0.68), end = side * .random(in: 0.85...1.15) * reach
            dot.center = CGPoint(x: origin.x + cos(angle) * start, y: origin.y + sin(angle) * start)
            sparks.addSubview(dot)
            UIView.animate(withDuration: .random(in: 0.4...0.6) * Double(1 + (reach - 1) * 0.4), delay: 0,
                           options: .curveEaseOut) {
                dot.center = CGPoint(x: origin.x + cos(angle) * end, y: origin.y + sin(angle) * end)
                dot.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
                dot.alpha = 0
            } completion: { _ in dot.removeFromSuperview() }
        }
    }

    // MARK: VoiceOver

    var onSwipe: ((Direction) -> Void)? {
        didSet {
            let names: [(String, Direction)] = [("Up", .up), ("Down", .down), ("Left", .left), ("Right", .right)]
            accessibilityCustomActions = names.map { name, direction in
                UIAccessibilityCustomAction(name: "Swipe \(name.lowercased())") { [weak self] _ in
                    self?.onSwipe?(direction)
                    return true
                }
            }
        }
    }

    private func describe() {
        var grid = Array(repeating: "empty", count: 16)
        for (id, cell) in cells { if let v = views[id] { grid[cell] = String(1 << v.power) } }
        accessibilityValue = (0..<4)
            .map { r in "Row \(r + 1): " + grid[r * 4..<r * 4 + 4].joined(separator: ", ") }
            .joined(separator: ". ")
    }
}

struct Board: UIViewRepresentable {
    let view: BoardView
    func makeUIView(context: Context) -> BoardView { view }
    func updateUIView(_ uiView: BoardView, context: Context) {}
}
