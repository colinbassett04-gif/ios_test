import SwiftUI

@main
struct MellowApp: App {
    var body: some Scene {
        WindowGroup { GameView() }
    }
}

struct GameView: View {
    @StateObject private var model = GameModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var swipeStart: CGPoint?     // where the current touch began
    @State private var swiped = false           // one move per touch
    @State private var confirming = false

    var body: some View {
        GeometryReader { geo in
            let side = max(200, min(geo.size.width - 32, geo.size.height - 250, 560))
            VStack(spacing: 0) {
                Spacer(minLength: 8)
                scores
                Spacer(minLength: 12).frame(maxHeight: 28)
                Board(view: model.board)
                    .frame(width: side, height: side)
                    .overlay { if model.isOver { gameOver(side) } }
                    .overlay(alignment: .top) { milestone }
                Spacer(minLength: 12).frame(maxHeight: 28)
                controls
                Spacer(minLength: 8)
            }
            .frame(width: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(swipe)
        }
        .background(Color(Theme.background).ignoresSafeArea())
        .defersSystemGestures(on: .vertical)
        .onChange(of: scenePhase) { if $0 != .active { model.flush() } }
        .confirmationDialog("Start a new game? This one will be lost.", isPresented: $confirming,
                            titleVisibility: .visible) {
            Button("New game", role: .destructive, action: model.newGame)
            Button("Keep playing", role: .cancel) {}
        }
        #if DEBUG
        .task { await Debug.autoplay(model) }
        #endif
    }

    // MARK: Swiping, anywhere on the screen

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                if swipeStart != v.startLocation {
                    swipeStart = v.startLocation
                    swiped = false
                    model.prepareFeedback()
                }
                // Move as soon as the direction is clear, without waiting for the finger to lift.
                act(v.translation, threshold: 20)
            }
            .onEnded { v in
                // A quick flick can lift off before it has travelled far.
                act(v.predictedEndTranslation, threshold: 30)
                swipeStart = nil
                swiped = false
            }
    }

    private func act(_ travel: CGSize, threshold: Double) {
        guard !swiped, let direction = Direction(dx: travel.width, dy: travel.height, threshold: threshold)
        else { return }
        swiped = true
        model.swipe(direction)
    }

    // MARK: Scores

    private var scores: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    caption("Score")
                    // Takes no room itself, so the points can drift freely beside the caption.
                    Color.clear.frame(width: 1, height: 1).overlay(alignment: .leading) {
                        if let gain = model.gain {
                            FloatingGain(amount: gain.amount).id(gain.id)
                        }
                    }
                }
                number(model.score, size: 46, color: Theme.ink)
                    .accessibilityIdentifier("score")
            }
            Spacer(minLength: 24)
            VStack(alignment: .trailing, spacing: 0) {
                caption("Best")
                number(model.best, size: 26, color: Theme.quietInk)
            }
        }
        .padding(.horizontal, 6)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundColor(Color(Theme.quietInk))
    }

    private func number(_ value: Int, size: CGFloat, color: UIColor) -> some View {
        Text(value.formatted())
            .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundColor(Color(color))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
            .frame(height: size * 1.2)      // a long score shrinks to fit without moving the board
    }

    // MARK: Buttons

    private var controls: some View {
        HStack(spacing: 12) {
            Button(action: model.undo) { Label("Undo", systemImage: "arrow.uturn.backward") }
                .buttonStyle(SoftButton(fill: Theme.ink, text: Theme.paper))
                .disabled(!model.canUndo)
            Button {
                if model.canUndo, !model.isOver { confirming = true } else { model.newGame() }
            } label: { Text("New game") }
                .buttonStyle(SoftButton(fill: Theme.tray, text: Theme.ink))
        }
    }

    // MARK: Messages over the board

    @ViewBuilder private var milestone: some View {
        if let value = model.milestone {
            Text("\(value.formatted(.number.grouping(.never)))! Keep going")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Color(Theme.paper))
                .padding(.horizontal, 20)
                .padding(.vertical, 9)
                .background(Color(Theme.ink), in: Capsule())
                .offset(y: -33)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
                .allowsHitTesting(false)
        }
    }

    private func gameOver(_ side: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text("No moves left")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundColor(Color(Theme.ink))
            Text("Undo to try another way, or start fresh.")
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundColor(Color(Theme.ink))
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 22)
        .frame(width: side * 0.86)
        .background(Color(Theme.paper), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color(Theme.ink).opacity(0.18), radius: 18, y: 8)
        .frame(width: side, height: side)
        .background(Color(Theme.background).opacity(0.5),
                    in: RoundedRectangle(cornerRadius: side * 0.075, style: .continuous))
        .transition(.opacity)
    }
}

/// "+16" drifting up from the score and fading.
private struct FloatingGain: View {
    let amount: Int
    @State private var gone = false

    var body: some View {
        Text("+\(amount.formatted())")
            .font(.system(size: 20, weight: .bold, design: .rounded))
            .foregroundColor(Color(Theme.quietInk))
            .fixedSize()
            .offset(y: gone ? -20 : 2)
            .opacity(gone ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 0.8)) { gone = true } }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

private struct SoftButton: ButtonStyle {
    let fill: UIColor
    let text: UIColor
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold, design: .rounded))
            .foregroundColor(Color(text))
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color(fill), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .opacity(enabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.2), value: enabled)
    }
}
