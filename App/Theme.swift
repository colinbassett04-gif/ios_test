import SwiftUI
import UIKit

enum Theme {
    static let background = UIColor(red: 0.086, green: 0.071, blue: 0.122, alpha: 1)
    static let well = UIColor(red: 0.125, green: 0.106, blue: 0.176, alpha: 1)
    static let line = UIColor(red: 0.20, green: 0.175, blue: 0.27, alpha: 1)
    static let ember = UIColor(red: 1.0, green: 0.62, blue: 0.30, alpha: 1)
    static let cream = UIColor(red: 0.98, green: 0.94, blue: 0.88, alpha: 1)

    static func color(_ k: Kind) -> UIColor {
        switch k {
        case .i: return UIColor(red: 0.98, green: 0.42, blue: 0.38, alpha: 1)  // coral
        case .o: return UIColor(red: 0.62, green: 0.56, blue: 0.96, alpha: 1)  // lilac
        case .t: return UIColor(red: 0.36, green: 0.80, blue: 0.66, alpha: 1)  // mint
        case .s: return UIColor(red: 0.99, green: 0.76, blue: 0.36, alpha: 1)  // honey
        case .z: return UIColor(red: 0.40, green: 0.68, blue: 0.96, alpha: 1)  // sky
        case .j: return UIColor(red: 0.95, green: 0.52, blue: 0.74, alpha: 1)  // rose
        case .l: return UIColor(red: 0.72, green: 0.80, blue: 0.42, alpha: 1)  // moss
        }
    }

    /// Block artwork: a rounded tile with a lit top edge and a soft inner facet.
    static func blockImage(_ color: UIColor, side: CGFloat) -> UIImage {
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let r = CGRect(origin: .zero, size: size).insetBy(dx: side * 0.035, dy: side * 0.035)
            let outer = UIBezierPath(roundedRect: r, cornerRadius: side * 0.2)
            blend(color, .black, 0.28).setFill()
            outer.fill()
            outer.addClip()
            let face = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.89)
            color.setFill()
            UIBezierPath(roundedRect: face, cornerRadius: side * 0.2).fill()
            blend(color, .white, 0.28).setFill()
            UIBezierPath(roundedRect: face.insetBy(dx: side * 0.23, dy: side * 0.2),
                         cornerRadius: side * 0.11).fill()
        }
    }

    static func ghostImage(side: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            let r = CGRect(x: 0, y: 0, width: side, height: side)
                .insetBy(dx: side * 0.09, dy: side * 0.09)
            let p = UIBezierPath(roundedRect: r, cornerRadius: side * 0.16)
            UIColor.white.withAlphaComponent(0.10).setFill()
            p.fill()
            UIColor.white.withAlphaComponent(0.75).setStroke()
            p.lineWidth = max(1.2, side * 0.06)
            p.stroke()
        }
    }

    static func blend(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
        var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t,
                       blue: b1 + (b2 - b1) * t, alpha: 1)
    }
}

/// Screen measurements shared by the SwiftUI labels and the SpriteKit board.
struct BoardLayout: Equatable {
    var screen: CGSize
    var cell: CGFloat
    var board: CGRect      // top-left origin, in points
    var panel: CGRect
    var header: CGRect

    init(screen: CGSize, top: CGFloat, bottom: CGFloat) {
        self.screen = screen
        let gap: CGFloat = 12
        let panelW = min(130, max(80, screen.width * 0.215))
        let headerH: CGFloat = 66
        let usableH = screen.height - top - bottom - headerH - gap * 2
        let c = floor(min((screen.width - panelW - gap * 3) / 10, usableH / 20))
        cell = max(8, c)
        let w = cell * 10, h = cell * 20
        let left = (screen.width - w - gap - panelW) / 2
        let slack = max(0, usableH - h)
        let y = top + headerH + gap + slack * 0.4
        board = CGRect(x: left, y: y, width: w, height: h)
        panel = CGRect(x: left + w + gap, y: y, width: panelW, height: h)
        header = CGRect(x: left, y: y - headerH - 6, width: w + gap + panelW, height: headerH)
    }
}
