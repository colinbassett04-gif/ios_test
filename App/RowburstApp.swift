import SpriteKit
import SwiftUI

@main
struct RowburstApp: App {
    var body: some Scene {
        WindowGroup {
            GameView()
                .preferredColorScheme(.dark)
                .persistentSystemOverlays(.hidden)
        }
    }
}

struct GameView: View {
    @StateObject private var model = GameModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var touch = Touch()

    /// Tracks one finger from touch-down to lift.
    private struct Touch {
        var start: CGPoint?
        var anchor = CGPoint.zero
        var acted = false
        var dropped = false
    }

    var body: some View {
        GeometryReader { geo in
            let inset = geo.safeAreaInsets
            let full = CGSize(width: geo.size.width + inset.leading + inset.trailing,
                              height: geo.size.height + inset.top + inset.bottom)
            let layout = BoardLayout(screen: full, top: inset.top, bottom: inset.bottom)

            ZStack(alignment: .topLeading) {
                SpriteView(scene: model.scene, preferredFramesPerSecond: 60)
                    .allowsHitTesting(false)
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(controls(cell: layout.cell))
                header.place(layout.header)
                panel(layout).place(layout.panel)
                overlay.place(layout.board)
            }
            .frame(width: full.width, height: full.height)
            .ignoresSafeArea()
            .onAppear { model.scene.apply(layout) }
            .onChange(of: layout) { model.scene.apply($0) }
        }
        .background(Color(Theme.background).ignoresSafeArea())
        .defersSystemGestures(on: .bottom)
        .onChange(of: scenePhase) { if $0 != .active { model.pause() } }
    }

    // MARK: Touch controls

    private func controls(cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { v in
                if touch.start != v.startLocation {
                    touch = Touch(start: v.startLocation, anchor: v.startLocation)
                }
                guard !touch.dropped else { return }
                let step = max(18, cell * 0.95)
                let down = v.location.y - touch.anchor.y
                let across = v.location.x - touch.anchor.x
                if down > 48, down > abs(across) * 1.5 {
                    touch.dropped = true
                    touch.acted = true
                    model.drop()
                    return
                }
                while abs(v.location.x - touch.anchor.x) >= step {
                    let dir: CGFloat = v.location.x > touch.anchor.x ? 1 : -1
                    touch.anchor.x += dir * step
                    touch.anchor.y = v.location.y
                    touch.acted = true
                    model.move(Int(dir))
                }
            }
            .onEnded { v in
                let moved = hypot(v.translation.width, v.translation.height)
                if !touch.acted, moved < 14 { model.rotate() }
                touch = Touch()
            }
    }

    // MARK: Labels

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                caption("SCORE")
                Text("\(model.score)")
                    .font(.system(size: 36, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundColor(Color(Theme.cream))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer()
            if model.screen == .playing {
                Button(action: model.pause) {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Color(Theme.cream))
                        .frame(width: 48, height: 48)
                        .background(Color(Theme.well), in: Circle())
                }
                .accessibilityLabel("Pause")
            }
        }
    }

    private func panel(_ layout: BoardLayout) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(spacing: 8) {
                caption("NEXT")
                NextPiece(kind: model.next, cell: min(19, layout.panel.width / 5.2))
                    .frame(height: 48)
                    .opacity(model.screen == .playing || model.screen == .over ? 1 : 0)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(Color(Theme.well), in: RoundedRectangle(cornerRadius: 10))
            stat("LEVEL", model.level)
            stat("LINES", model.lines)
            stat("BEST", max(model.best, model.score))
            Spacer(minLength: 0)
        }
        .allowsHitTesting(false)
    }

    private func stat(_ name: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            caption(name)
            Text("\(value)")
                .font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundColor(Color(Theme.cream))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.leading, 4)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundColor(Color(Theme.cream).opacity(0.62))
    }

    // MARK: Title, pause and game-over cards

    @ViewBuilder private var overlay: some View {
        switch model.screen {
        case .playing:
            Color.clear.allowsHitTesting(false)
        case .title:
            card(title: "Rowburst", button: "Play", action: model.start) {
                VStack(alignment: .leading, spacing: 12) {
                    hint("hand.tap.fill", "Tap to rotate")
                    hint("arrow.left.and.right", "Swipe to move")
                    hint("arrow.down.to.line", "Swipe down to drop")
                }
            }
        case .paused:
            card(title: "Paused", button: "Resume", action: model.resume) {
                Button("Start over", action: model.start)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(Color(Theme.cream).opacity(0.8))
                    .padding(8)
            }
        case .over:
            card(title: "Game over", button: "Play again", action: model.start) {
                VStack(spacing: 4) {
                    Text("\(model.score)")
                        .font(.system(size: 44, weight: .black, design: .rounded))
                        .foregroundColor(Color(Theme.cream))
                    if model.newBest {
                        Text("New best!")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(Color(Theme.ember))
                    }
                }
            }
        }
    }

    private func hint(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).frame(width: 26).foregroundColor(Color(Theme.ember))
            Text(text).foregroundColor(Color(Theme.cream))
        }
        .font(.system(size: 16, weight: .semibold, design: .rounded))
    }

    private func card<Content: View>(title: String, button: String, action: @escaping () -> Void,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 26) {
            Text(title)
                .font(.system(size: 40, weight: .black, design: .rounded))
                .foregroundColor(Color(Theme.cream))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            content()
            Button(action: action) {
                Text(button)
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundColor(Color(Theme.background))
                    .padding(.horizontal, 34)
                    .padding(.vertical, 14)
                    .background(Color(Theme.ember), in: Capsule())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(Theme.background).opacity(0.86))
    }
}

struct NextPiece: View {
    let kind: Kind
    let cell: CGFloat

    var body: some View {
        let cells = kind.baseCells
        let minX = cells.map(\.x).min()!, maxX = cells.map(\.x).max()!
        let minY = cells.map(\.y).min()!, maxY = cells.map(\.y).max()!
        let image = Image(uiImage: Theme.blockImage(Theme.color(kind), side: cell))
        ZStack(alignment: .topLeading) {
            ForEach(0..<cells.count, id: \.self) { i in
                image.offset(x: CGFloat(cells[i].x - minX) * cell, y: CGFloat(maxY - cells[i].y) * cell)
            }
        }
        .frame(width: CGFloat(maxX - minX + 1) * cell, height: CGFloat(maxY - minY + 1) * cell,
               alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel("Next piece")
    }
}

private extension View {
    func place(_ r: CGRect) -> some View {
        frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
    }
}
