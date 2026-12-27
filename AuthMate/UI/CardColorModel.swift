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

    /// Full-strength tile gradient, same order and hues as `pastelColors`
    private static let vividTopColors: [Color] = [
        Color(red: 1.00, green: 0.55, blue: 0.68),
        Color(red: 1.00, green: 0.63, blue: 0.42),
        Color(red: 1.00, green: 0.86, blue: 0.30),
        Color(red: 0.58, green: 0.80, blue: 0.36),
        Color(red: 0.28, green: 0.79, blue: 0.60),
        Color(red: 0.25, green: 0.74, blue: 0.80),
        Color(red: 0.38, green: 0.69, blue: 1.00),
        Color(red: 0.54, green: 0.57, blue: 1.00),
        Color(red: 0.77, green: 0.54, blue: 0.98),
    ]
    private static let vividBottomColors: [Color] = [
        Color(red: 0.90, green: 0.30, blue: 0.50),
        Color(red: 0.94, green: 0.42, blue: 0.22),
        Color(red: 0.97, green: 0.73, blue: 0.08),  // sunny, not honey
        Color(red: 0.36, green: 0.64, blue: 0.20),
        Color(red: 0.10, green: 0.60, blue: 0.44),
        Color(red: 0.08, green: 0.54, blue: 0.64),
        Color(red: 0.16, green: 0.47, blue: 0.90),
        Color(red: 0.35, green: 0.36, blue: 0.86),
        Color(red: 0.57, green: 0.33, blue: 0.84),
    ]
    /// What tiles actually use: softened towards the pastel, restful with six side by side.
    /// Much more than this and white text gets weak again.
    private static let softness = 0.35
    static let tileTopColors = zip(vividTopColors, pastelColors).map { $0.mix(with: $1, by: softness) }
    static let tileBottomColors = zip(vividBottomColors, pastelColors).map { $0.mix(with: $1, by: softness) }

    /// Dark tone of the same hue: text shadows and the "Copied!" label
    static let deepColors: [Color] = vividBottomColors.map { vivid($0, saturation: 1.2, brightness: 0.55) }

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

    static func tileGradient(for index: Int) -> LinearGradient {
        LinearGradient(colors: [tileTopColors[safe(index)], tileBottomColors[safe(index)]],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private static func safe(_ index: Int) -> Int {
        index >= 0 && index < pastelColors.count ? index : 0
    }
}
