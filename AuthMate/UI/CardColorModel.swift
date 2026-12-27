import SwiftUI
import AppKit

struct CardColorModel {
    static let pastelColors: [Color] = [
        Color(red: 0.98, green: 0.73, blue: 0.79),  // Rosa
        Color(red: 1.0,  green: 0.75, blue: 0.60),  // Albicocca
        Color(red: 1.0,  green: 0.93, blue: 0.60),  // Giallo limone
        Color(red: 0.70, green: 0.84, blue: 0.59),  // Verde
        Color(red: 0.59, green: 0.83, blue: 0.70),  // Menta
        Color(red: 0.53, green: 0.79, blue: 0.81),  // Turchese
        Color(red: 0.66, green: 0.81, blue: 0.95),  // Azzurro
        Color(red: 0.70, green: 0.73, blue: 0.95),  // Pervinca
        Color(red: 0.84, green: 0.72, blue: 0.94),  // Lilla
    ]

    /// Vivid version of each pastel (same hue, more saturated, a bit darker):
    /// used for the glossy monogram orb and the countdown ring.
    static let accentColors: [Color] = pastelColors.map { vivid($0, saturation: 1.9, brightness: 0.86) }
    /// Lighter vivid tone for the orb's highlight
    static let accentHighlightColors: [Color] = pastelColors.map { vivid($0, saturation: 1.4, brightness: 1.0) }

    /// Dark tone of the same hue: text shadows and the "Copied!" capsule
    static let deepColors: [Color] = pastelColors.map { vivid($0, saturation: 2.6, brightness: 0.50) }
    /// Fuller pastel behind the text, for contrast. Lemon stays as it is: any darker and it turns honey
    static let fullerColors: [Color] = pastelColors.enumerated().map { index, color in
        index == lemonIndex ? color : vivid(color, saturation: 1.45, brightness: 0.95)
    }
    private static let lemonIndex = 2

    private static func vivid(_ color: Color, saturation: CGFloat, brightness: CGFloat) -> Color {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .gray
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ns.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: h, saturation: min(1, s * saturation), brightness: min(1, b * brightness))
    }

    static func color(for index: Int) -> Color {
        pastelColors[safe(index)]
    }

    static func accent(for index: Int) -> Color {
        accentColors[safe(index)]
    }

    static func accentHighlight(for index: Int) -> Color {
        accentHighlightColors[safe(index)]
    }

    static func deep(for index: Int) -> Color {
        deepColors[safe(index)]
    }

    static func fuller(for index: Int) -> Color {
        fullerColors[safe(index)]
    }

    private static func safe(_ index: Int) -> Int {
        index >= 0 && index < pastelColors.count ? index : 0
    }
}
