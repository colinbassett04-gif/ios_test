import SpriteKit
import UIKit

final class GameScene: SKScene {
    weak var model: GameModel?

    private let world = SKNode()
    private let board = SKNode()
    private let effects = SKNode()
    private var layout: BoardLayout?
    private var tiles: [[SKSpriteNode]] = []
    private var pieceTiles: [SKSpriteNode] = []
    private var ghostTiles: [SKSpriteNode] = []
    private var textures: [Kind: SKTexture] = [:]
    private var glow = SKTexture()
    private var lastTime: TimeInterval = 0
    private var shake: CGFloat = 0

    private struct Shard {
        let node: SKSpriteNode
        var velocity: CGVector
        var spin: CGFloat
        var delay: Double
        var age = 0.0
        let life: Double
    }
    private var shards: [Shard] = []

    override init() {
        super.init(size: CGSize(width: 390, height: 844))
        scaleMode = .resizeFill
        backgroundColor = Theme.background
        addChild(world)
        world.addChild(board)
        effects.zPosition = 20
        board.addChild(effects)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Setup

    func apply(_ l: BoardLayout) {
        guard l != layout, l.screen.width > 0 else { return }
        layout = l
        let c = l.cell

        for child in board.children where child !== effects { child.removeFromParent() }
        board.position = CGPoint(x: l.board.minX, y: l.screen.height - l.board.maxY)

        let frame = CGRect(x: 0, y: 0, width: c * 10, height: c * 20)
        let well = SKShapeNode(rect: frame.insetBy(dx: -4, dy: -4), cornerRadius: 10)
        well.fillColor = Theme.well
        well.strokeColor = Theme.line
        well.lineWidth = 2
        well.zPosition = 0
        board.addChild(well)

        let path = CGMutablePath()
        for x in 1..<10 {
            path.move(to: CGPoint(x: CGFloat(x) * c, y: 0))
            path.addLine(to: CGPoint(x: CGFloat(x) * c, y: frame.height))
        }
        for y in 1..<20 {
            path.move(to: CGPoint(x: 0, y: CGFloat(y) * c))
            path.addLine(to: CGPoint(x: frame.width, y: CGFloat(y) * c))
        }
        let lines = SKShapeNode(path: path)
        lines.strokeColor = Theme.line.withAlphaComponent(0.45)
        lines.lineWidth = 1
        lines.zPosition = 1
        board.addChild(lines)

        for k in Kind.allCases {
            textures[k] = SKTexture(image: Theme.blockImage(Theme.color(k), side: c))
        }
        glow = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { ctx in
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [UIColor.white.cgColor,
                                        UIColor.white.withAlphaComponent(0).cgColor] as CFArray,
                               locations: [0, 1])!
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 16, y: 16), startRadius: 0,
                                             endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
        })

        let side = CGSize(width: c, height: c)
        tiles = (0..<Engine.totalRows).map { r in
            (0..<Engine.cols).map { col in
                let n = SKSpriteNode(texture: nil, size: side)
                n.position = point(Cell(x: col, y: r))
                n.zPosition = 3
                n.isHidden = true
                board.addChild(n)
                return n
            }
        }
        let ghostTexture = SKTexture(image: Theme.ghostImage(side: c))
        ghostTiles = (0..<4).map { _ in
            let n = SKSpriteNode(texture: ghostTexture, size: side)
            n.zPosition = 2
            n.isHidden = true
            board.addChild(n)
            return n
        }
        pieceTiles = (0..<4).map { _ in
            let n = SKSpriteNode(texture: nil, size: side)
            n.zPosition = 4
            n.isHidden = true
            board.addChild(n)
            return n
        }
    }

    private func point(_ c: Cell) -> CGPoint {
        let s = layout?.cell ?? 0
        return CGPoint(x: (CGFloat(c.x) + 0.5) * s, y: (CGFloat(c.y) + 0.5) * s)
    }

    func resetEffects() {
        effects.removeAllChildren()
        shards = []
        shake = 0
        world.position = .zero
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 0 : min(0.1, currentTime - lastTime)
        lastTime = currentTime
        model?.tick(dt)
        draw()
        updateShards(dt)

        if shake > 0.3 {
            world.position = CGPoint(x: .random(in: -shake...shake), y: .random(in: -shake...shake))
            shake *= CGFloat(pow(0.002, dt))
        } else if shake != 0 {
            shake = 0
            world.position = .zero
        }
    }

    private func rippleDelay(_ x: Int) -> Double { abs(Double(x) - 4.5) * 0.022 }

    private func draw() {
        guard let engine = model?.engine, !tiles.isEmpty else { return }
        for r in 0..<Engine.totalRows {
            let bursting = engine.clearingRows.contains(r)
            for c in 0..<Engine.cols {
                let node = tiles[r][c]
                if let k = engine.grid[r][c], r < Engine.rows,
                   !(bursting && engine.clearElapsed >= rippleDelay(c)) {
                    node.texture = textures[k]
                    node.isHidden = false
                } else {
                    node.isHidden = true
                }
            }
        }
        place(pieceTiles, engine.current, texture: engine.current.flatMap { textures[$0.kind] })
        place(ghostTiles, engine.ghost, texture: nil)
        if let k = engine.current?.kind {
            for n in ghostTiles {
                n.color = Theme.color(k)
                n.colorBlendFactor = 0.8
            }
        }
    }

    private func place(_ nodes: [SKSpriteNode], _ piece: Piece?, texture: SKTexture?) {
        let cells = piece?.cells ?? []
        for (i, n) in nodes.enumerated() {
            guard i < cells.count, cells[i].y < Engine.rows else {
                n.isHidden = true
                continue
            }
            n.isHidden = false
            n.position = point(cells[i])
            if let texture { n.texture = texture }
        }
    }

    // MARK: Effects

    func handle(_ event: GameEvent) {
        guard layout != nil else { return }
        switch event {
        case .landed(let cells, let dropped):
            if dropped > 1 { dropTrail(cells, dropped) }
        case .burst(let rows, let cells, let points):
            explode(rows: rows, cells: cells, points: points)
        case .collapsed(let rows):
            settle(rows)
        case .levelUp:
            banner("LEVEL UP", at: CGPoint(x: 5, y: 15.5), size: 0.95, color: Theme.cream)
        case .moved, .rotated, .gameOver:
            break
        }
    }

    private func dropTrail(_ cells: [Cell], _ dropped: Int) {
        guard let c = layout?.cell else { return }
        for x in Set(cells.map(\.x)) {
            let top = cells.filter { $0.x == x }.map(\.y).max()! + 1
            let height = min(dropped, Engine.rows - top)
            guard height > 0 else { continue }
            let streak = SKSpriteNode(color: Theme.cream, size: CGSize(width: c * 0.8, height: CGFloat(height) * c))
            streak.anchorPoint = CGPoint(x: 0.5, y: 0)
            streak.position = CGPoint(x: (CGFloat(x) + 0.5) * c, y: CGFloat(top) * c)
            streak.alpha = 0.2
            effects.addChild(streak)
            streak.run(.sequence([.group([.fadeOut(withDuration: 0.2), .scaleX(to: 0.2, duration: 0.2)]),
                                  .removeFromParent()]))
        }
    }

    private func explode(rows: [Int], cells: [(cell: Cell, kind: Kind)], points: Int) {
        guard let c = layout?.cell else { return }
        let power = CGFloat(rows.count)
        let calm = UIAccessibility.isReduceMotionEnabled
        let middle = (CGFloat(rows.reduce(0, +)) / power + 0.5) * c

        for item in cells {
            let origin = point(item.cell)
            let delay = rippleDelay(item.cell.x)
            for _ in 0..<(calm ? 2 : 6) {
                let node = SKSpriteNode(texture: textures[item.kind])
                let s = c * .random(in: 0.16...0.42)
                node.size = CGSize(width: s, height: s)
                node.position = CGPoint(x: origin.x + .random(in: -0.35...0.35) * c,
                                        y: origin.y + .random(in: -0.35...0.35) * c)
                node.isHidden = true
                effects.addChild(node)
                let outward = (CGFloat(item.cell.x) - 4.5) / 4.5
                let vx = outward * .random(in: 2...9) * c + .random(in: -4...4) * c
                let vy = .random(in: -2...(11 + power * 2.5)) * c
                shards.append(Shard(node: node, velocity: CGVector(dx: vx, dy: vy),
                                    spin: .random(in: -14...14), delay: delay,
                                    life: .random(in: 0.55...1.05)))
            }
        }

        for r in rows {
            let y = (CGFloat(r) + 0.5) * c
            let flash = SKSpriteNode(color: Theme.cream, size: CGSize(width: c * 10, height: c))
            flash.position = CGPoint(x: c * 5, y: y)
            flash.alpha = calm ? 0.35 : 0.9
            flash.blendMode = .add
            flash.xScale = 0.1
            flash.zPosition = 2
            effects.addChild(flash)
            flash.run(.sequence([.scaleX(to: 1, duration: 0.09),
                                 .group([.scaleY(to: 0.05, duration: 0.22), .fadeOut(withDuration: 0.22)]),
                                 .removeFromParent()]))
            if !calm { effects.addChild(sparks(y: y)) }
        }

        if !calm {
            let ring = SKShapeNode(circleOfRadius: c * 2)
            ring.position = CGPoint(x: c * 5, y: middle)
            ring.strokeColor = Theme.ember
            ring.fillColor = .clear
            ring.lineWidth = 3
            ring.blendMode = .add
            ring.setScale(0.3)
            effects.addChild(ring)
            let grow = SKAction.scale(to: 1.8 + power * 0.7, duration: 0.45)
            grow.timingMode = .easeOut
            ring.run(.sequence([.group([grow, .fadeOut(withDuration: 0.45)]), .removeFromParent()]))
            shake = 2 + power * 2.5
        }

        let words = ["", "", "DOUBLE", "TRIPLE", "ROWBURST!"]
        let height = min(17, middle / c + 1.6)
        if rows.count > 1 {
            banner(words[rows.count], at: CGPoint(x: 5, y: height + 1.3),
                   size: rows.count == 4 ? 1.5 : 1.15, color: Theme.ember)
        }
        banner("+\(points)", at: CGPoint(x: 5, y: height), size: 0.95, color: Theme.cream)
    }

    private func sparks(y: CGFloat) -> SKEmitterNode {
        let c = layout?.cell ?? 20
        let e = SKEmitterNode()
        e.particleTexture = glow
        e.position = CGPoint(x: c * 5, y: y)
        e.particlePositionRange = CGVector(dx: c * 10, dy: c * 0.6)
        e.particleBirthRate = 900
        e.numParticlesToEmit = 90
        e.particleLifetime = 0.6
        e.particleLifetimeRange = 0.4
        e.emissionAngle = .pi / 2
        e.emissionAngleRange = .pi * 2
        e.particleSpeed = c * 6
        e.particleSpeedRange = c * 8
        e.yAcceleration = -c * 10
        e.particleScale = c / 32 * 0.5
        e.particleScaleRange = c / 32 * 0.4
        e.particleScaleSpeed = -c / 32 * 0.6
        e.particleAlphaSpeed = -1.5
        e.particleColor = Theme.ember
        e.particleColorBlendFactor = 1
        e.particleBlendMode = .add
        e.run(.sequence([.wait(forDuration: 1.4), .removeFromParent()]))
        return e
    }

    private func banner(_ text: String, at cell: CGPoint, size: CGFloat, color: UIColor) {
        guard let c = layout?.cell else { return }
        let label = SKLabelNode(text: text)
        label.fontName = UIFont.systemFont(ofSize: 10, weight: .black).fontName
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: c * size, weight: .black),
            .foregroundColor: color,
            .strokeColor: Theme.background,
            .strokeWidth: -5
        ])
        label.position = CGPoint(x: cell.x * c, y: cell.y * c)
        label.verticalAlignmentMode = .center
        label.zPosition = 10
        label.setScale(0.5)
        effects.addChild(label)
        let pop = SKAction.scale(to: 1, duration: 0.14)
        pop.timingMode = .easeOut
        label.run(.sequence([pop, .wait(forDuration: 0.45),
                             .group([.moveBy(x: 0, y: c, duration: 0.3), .fadeOut(withDuration: 0.3)]),
                             .removeFromParent()]))
    }

    private func updateShards(_ dt: Double) {
        guard !shards.isEmpty, let c = layout?.cell else { return }
        let t = CGFloat(dt)
        for i in shards.indices {
            if shards[i].delay > 0 {
                shards[i].delay -= dt
                continue
            }
            let n = shards[i].node
            n.isHidden = false
            shards[i].age += dt
            shards[i].velocity.dy -= c * 34 * t
            n.position.x += shards[i].velocity.dx * t
            n.position.y += shards[i].velocity.dy * t
            n.zRotation += shards[i].spin * t
            n.alpha = CGFloat(max(0, min(1, (1 - shards[i].age / shards[i].life) * 2)))
        }
        shards.removeAll { s in
            guard s.age >= s.life else { return false }
            s.node.removeFromParent()
            return true
        }
    }

    /// Rows above a cleared line drop into place instead of jumping.
    private func settle(_ cleared: [Int]) {
        let kept = (0..<Engine.totalRows).filter { !cleared.contains($0) }
        for (new, old) in kept.enumerated() where new != old {
            for c in 0..<Engine.cols {
                let n = tiles[new][c]
                let home = point(Cell(x: c, y: new))
                n.removeAllActions()
                n.position = point(Cell(x: c, y: old))
                let fall = SKAction.move(to: home, duration: 0.13)
                fall.timingMode = .easeIn
                n.run(fall)
            }
        }
    }
}
