import SwiftUI

/// Static version of the cards' orb and ring, for the empty states
struct PastelOrb: View {
    let colorIndex: Int, size: CGFloat, progress: Double
    var symbol: String?
    var body: some View {
        let accent = CardColorModel.accent(for: colorIndex), d = size * 0.79
        ZStack {
            Circle().fill(RadialGradient(colors: [CardColorModel.accentHighlight(for: colorIndex), accent],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 2, endRadius: d * 0.68))
                .shadow(color: accent.opacity(0.4), radius: size * 0.08, y: size * 0.04)
                .frame(width: d, height: d)
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: d * 0.64, height: d * 0.34).offset(y: -d * 0.25)
            if let symbol {
                Image(systemName: symbol).font(.system(size: size * 0.3, weight: .bold)).foregroundColor(.white)
                    .shadow(color: .black.opacity(0.18), radius: 1, y: 1)
            }
            CircularProgressView(progress: progress, color: accent).padding(1.5)
        }
        .frame(width: size, height: size)
    }
}
