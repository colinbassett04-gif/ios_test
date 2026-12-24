import UIKit

/// One numbered tile. The view itself only ever changes position; pops and squashes happen on
/// `face`, so a tile can finish bouncing while it is already sliding somewhere else.
final class TileView: UIView {
    private let face = UIView()
    private let sheen = CAGradientLayer()
    private let label = UILabel()

    var power: Int { didSet { if power != oldValue { paint() } } }

    init(power: Int, side: CGFloat) {
        self.power = power
        super.init(frame: .zero)
        sheen.colors = [UIColor.white.withAlphaComponent(0.34).cgColor, UIColor.white.withAlphaComponent(0).cgColor]
        face.layer.addSublayer(sheen)
        face.layer.shadowOpacity = 0.3
        label.textAlignment = .center
        label.baselineAdjustment = .alignCenters
        face.addSubview(label)
        addSubview(face)
        resize(side)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func resize(_ side: CGFloat) {
        UIView.performWithoutAnimation {
            bounds = CGRect(x: 0, y: 0, width: side, height: side)
            face.frame = bounds
            label.frame = bounds
            let radius = side * 0.2
            face.layer.cornerRadius = radius
            face.layer.cornerCurve = .continuous
            face.layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
            face.layer.shadowRadius = side * 0.06
            face.layer.shadowOffset = CGSize(width: 0, height: side * 0.04)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            sheen.frame = bounds
            sheen.cornerRadius = radius
            sheen.cornerCurve = .continuous
            CATransaction.commit()
            paint()
        }
    }

    private func paint() {
        let color = Theme.tile(power)
        let text = String(1 << power)
        let scale: CGFloat = [0.46, 0.46, 0.38, 0.31, 0.26, 0.215][min(text.count, 6) - 1]
        face.backgroundColor = color
        face.layer.shadowColor = color.deepened(0.7).cgColor
        label.textColor = Theme.text(power)
        label.font = Theme.rounded(bounds.width * scale, .bold)
        label.adjustsFontSizeToFitWidth = text.count > 6
        label.text = text
    }

    // MARK: Movement

    func appear() {
        face.layer.add(keyframes("transform.scale", [0.2, 1.07, 1], [0, 0.65, 1], 0.22), forKey: "bounce")
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = 0.1
        face.layer.add(fade, forKey: "fade")
    }

    func pop(_ size: CGFloat) {
        face.layer.add(keyframes("transform.scale", [1, 1 + size, 1 - size * 0.22, 1], [0, 0.3, 0.68, 1], 0.28),
                       forKey: "bounce")
    }

    /// A slight give as the tile comes to rest, flattening it against the wall it slid into.
    func squash(horizontal: Bool, amount: CGFloat) {
        face.layer.add(keyframes(horizontal ? "transform.scale.x" : "transform.scale.y",
                                 [1, 1 - amount, 1 + amount * 0.3, 1], [0, 0.35, 0.7, 1], 0.22), forKey: "bounce")
    }

    func vanish(delay: Double = 0) {
        UIView.animate(withDuration: 0.16, delay: delay, options: [.curveEaseIn, .beginFromCurrentState]) {
            self.alpha = 0
            self.transform = CGAffineTransform(scaleX: 0.4, y: 0.4)
        } completion: { _ in self.removeFromSuperview() }
    }
}

func keyframes(_ path: String, _ values: [CGFloat], _ times: [Double], _ duration: Double) -> CAKeyframeAnimation {
    let a = CAKeyframeAnimation(keyPath: path)
    a.values = values
    a.keyTimes = times.map { NSNumber(value: $0) }
    a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: values.count - 1)
    a.duration = duration
    return a
}
