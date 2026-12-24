import SwiftUI
import UIKit

enum Theme {
    static let background = UIColor(hex: 0xEEF0F9)
    static let tray = UIColor(hex: 0xD9DDEF)
    static let well = UIColor(hex: 0xE6E9F6)
    static let ink = UIColor(hex: 0x46425F)
    static let quietInk = UIColor(hex: 0x666283)
    static let paper = UIColor(hex: 0xFFFFFF)

    /// One soft step round the colour wheel per doubling, from white (2) to deep plum (131072).
    private static let tiles: [UIColor] = [
        0xFFFFFF, 0xFFF0D2, 0xFFDDB5, 0xFFC8AC, 0xFFB5AF, 0xFBAAC6, 0xEBB2E6, 0xD0B8F7,
        0xB8C1FC, 0xA6D3FB, 0x97E2E3, 0x9FE8C6, 0xC0EAA4, 0xE5E78C, 0xF9D77E, 0x6A74C8, 0x46425F,
    ].map { UIColor(hex: $0) }

    static func tile(_ power: Int) -> UIColor {
        tiles[power <= tiles.count ? max(0, power - 1) : tiles.count - 1]
    }

    static func text(_ power: Int) -> UIColor { power >= 16 ? paper : ink }

    static func rounded(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
    }
}

extension UIColor {
    convenience init(hex: Int) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    /// The same colour, darker and richer. Used for shadows and glows so they never look grey.
    func deepened(_ amount: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        if s < 0.05 { h = 0.65; s = 0.12 }
        return UIColor(hue: h, saturation: min(1, s * (1 + amount)), brightness: b * (1 - amount * 0.5), alpha: a)
    }
}
