import UIKit

extension UIColor {
    /// Accepts "#RGB", "#RRGGBB" and "#RRGGBBAA". Invalid input falls back to black
    /// instead of crashing — design colors come from stored user data.
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var value: UInt64 = 0
        guard Scanner(string: s).scanHexInt64(&value) else {
            self.init(red: 0, green: 0, blue: 0, alpha: 1); return
        }
        switch s.count {
        case 3: // RGB (12-bit)
            self.init(red: CGFloat((value >> 8) & 0xF) / 15, green: CGFloat((value >> 4) & 0xF) / 15,
                      blue: CGFloat(value & 0xF) / 15, alpha: 1)
        case 6: // RRGGBB
            self.init(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                      blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        case 8: // RRGGBBAA
            self.init(red: CGFloat((value >> 24) & 0xFF) / 255, green: CGFloat((value >> 16) & 0xFF) / 255,
                      blue: CGFloat((value >> 8) & 0xFF) / 255, alpha: CGFloat(value & 0xFF) / 255)
        default:
            self.init(red: 0, green: 0, blue: 0, alpha: 1)
        }
    }

    /// True when the color is (nearly) fully transparent — e.g. a clear frame
    /// stored as "#00000000". Used instead of searching the hex string for "clear".
    var isEffectivelyClear: Bool {
        var alpha: CGFloat = 0
        getRed(nil, green: nil, blue: nil, alpha: &alpha)
        return alpha < 0.05
    }
}
