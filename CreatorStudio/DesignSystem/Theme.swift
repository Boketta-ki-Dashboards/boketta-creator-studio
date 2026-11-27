import SwiftUI
import UIKit

/// Design tokens derived from the Boketta web reference (`Reference/index.html`,
/// `.boketta` and `.boketta[data-theme=dark]` rules). Every token adapts to dark mode.
enum Theme {
    // Surfaces
    static let background = Color(light: 0xEDF3F0, dark: 0x101917)
    static let ink = Color(light: 0x092B25, dark: 0xE1ECE7)
    static let headline = Color(light: 0x101413, dark: 0xF7FAF9)
    static let sub = Color(light: 0x69736F, dark: 0xA5B9AE)
    static let label = Color(light: 0x4C6259, dark: 0xA5B9AE)
    static let eyebrow = Color(light: 0x648173, dark: 0xA1BEAC)
    static let micro = Color(light: 0x859286, dark: 0xA1BEAC)

    // Brand
    static let mint = Color(light: 0x00674F, dark: 0xA2DDC5)
    static let mintBright = Color(light: 0x079B70, dark: 0x6FD1A9)
    static let mintSoft = Color(light: 0xBAF0DE, dark: 0x91C6AB, lightAlpha: 0.55, darkAlpha: 0.19)
    static let selectedText = Color(light: 0x075C47, dark: 0xBEE6D4)
    static let selectedBorder = Color(light: 0x80CEB5, dark: 0xAFDCBE, lightAlpha: 1, darkAlpha: 0.31)
    static let primaryTop = Color(light: 0x08765E, dark: 0x397C64)
    static let primaryBottom = Color(light: 0x00513F, dark: 0x24614D)
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0xF2FFF8)

    // Glass
    static let glassTop = Color(light: 0xFFFFFF, dark: 0x557466, lightAlpha: 0.69, darkAlpha: 0.16)
    static let glassMid = Color(light: 0xFFFFFF, dark: 0x6F8D7E, lightAlpha: 0.33, darkAlpha: 0.04)
    static let glassBottom = Color(light: 0xFFFFFF, dark: 0x80958D, lightAlpha: 0.44, darkAlpha: 0.13)
    static let glassBorder = Color(light: 0xFFFFFF, dark: 0xB8D6CA, lightAlpha: 0.88, darkAlpha: 0.21)
    static let glassHighlight = Color(light: 0xFFFFFF, dark: 0xE0F4E7, lightAlpha: 1, darkAlpha: 0.17)
    static let shadow = Color(light: 0x294D3B, dark: 0x000000, lightAlpha: 0.10, darkAlpha: 0.45)
    static let line = Color(light: 0x8A9A91, dark: 0xB8D6CA, lightAlpha: 0.19, darkAlpha: 0.21)

    // Controls
    static let fieldBackground = Color(light: 0xFFFFFF, dark: 0x14271D, lightAlpha: 0.52, darkAlpha: 0.55)
    static let fieldBorder = Color(light: 0xD4E0D9, dark: 0xB9D7C8, lightAlpha: 1, darkAlpha: 0.17)
    static let buttonTop = Color(light: 0xFFFFFF, dark: 0xABC8B7, lightAlpha: 0.71, darkAlpha: 0.11)
    static let buttonBottom = Color(light: 0xFFFFFF, dark: 0x6A8D79, lightAlpha: 0.40, darkAlpha: 0.06)
    static let buttonBorder = Color(light: 0xFFFFFF, dark: 0xACC9B7, lightAlpha: 0.83, darkAlpha: 0.17)
    static let segmentBackground = Color(light: 0xEDF2ED, dark: 0x557560, lightAlpha: 0.5, darkAlpha: 0.08)

    // Feedback
    static let noticeBackground = Color(light: 0xF6EFD6, dark: 0xAE914D, lightAlpha: 0.55, darkAlpha: 0.09)
    static let noticeBorder = Color(light: 0xEEE0B7, dark: 0xBDA46C, lightAlpha: 1, darkAlpha: 0.29)
    static let noticeText = Color(light: 0x7A6944, dark: 0xE3CF9C)
    static let warning = Color(light: 0x9A783D, dark: 0xD1BA83)
    static let danger = Color(light: 0xC2413F, dark: 0xF08A87)
    static let success = Color(light: 0x168568, dark: 0xA4DCBF)
    static let info = Color(light: 0x4A64A8, dark: 0xAFC0EE)

    // Ambient blobs (.ambient-one/-two/-three)
    static let ambientMint = Color(hex: 0xBCE7D4)
    static let ambientLavender = Color(hex: 0xD9DEF1)
    static let ambientSand = Color(hex: 0xE9E6C8)

    static var primaryGradient: LinearGradient {
        LinearGradient(colors: [primaryTop, primaryBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var glassGradient: LinearGradient {
        LinearGradient(stops: [.init(color: glassTop, location: 0), .init(color: glassMid, location: 0.6),
                               .init(color: glassBottom, location: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Curated, accessible palette for user-defined colours (accounts, formats, categories).
    static let palette: [String] = [
        "#00674F", "#079B70", "#2BB38A", "#3C8C74", "#5DBB9C", "#1F7A8C", "#2D6CDF", "#4A64A8",
        "#7A5AC8", "#A64FB0", "#D1477A", "#E25A58", "#E07A3F", "#D9A13B", "#B8A13A", "#7D8B3A",
        "#5B6770", "#8A9A91", "#2E3B36", "#C9A7EB"
    ]

    enum Radius {
        static let card: CGFloat = 24
        static let tile: CGFloat = 18
        static let control: CGFloat = 14
        static let field: CGFloat = 12
        static let chip: CGFloat = 100
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 22
        static let xxl: CGFloat = 30
        static let page: CGFloat = 16
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }

    init(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }

    /// Parses "#RRGGBB" / "RRGGBB"; falls back to the brand mint.
    init(hexString: String) {
        self.init(uiColor: UIColor(hexString: hexString) ?? UIColor(hex: 0x00674F, alpha: 1))
    }

    /// "#RRGGBB" representation (sRGB).
    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else { return "#00674F" }
        func clamp(_ v: CGFloat) -> Int { max(0, min(255, Int((v * 255).rounded()))) }
        return String(format: "#%02X%02X%02X", clamp(r), clamp(g), clamp(b))
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }

    convenience init?(hexString: String) {
        var text = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(hex: value, alpha: 1)
    }
}

extension View {
    /// Readable foreground on top of a user-chosen colour.
    func contrastingForeground(for hex: String) -> some View {
        foregroundStyle(Color.isLight(hex: hex) ? Color.black.opacity(0.78) : Color.white)
    }
}

extension Color {
    static func isLight(hex: String) -> Bool {
        guard let ui = UIColor(hexString: hex) else { return false }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance > 0.62
    }
}
