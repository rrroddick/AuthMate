import SwiftUI

/// Steps once per second. Deliberately not animated: a 1 s animation restarted every second
/// never ends, and kept half a CPU core busy redrawing every ring at full frame rate.
struct CircularProgressView: View {
    var progress: Double
    var color: Color
    
    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    color.opacity(0.3),
                    lineWidth: 3
                )
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    color,
                    style: StrokeStyle(
                        lineWidth: 3,
                        lineCap: .round
                    )
                )
                .rotationEffect(.degrees(-90))
        }
    }
}
