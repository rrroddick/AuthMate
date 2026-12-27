import SwiftUI
import Combine

struct AccountRowView: View {
    let account: OTPAccount
    /// Shows the ⏎ hint: Return in the search field copies this account
    var isReturnTarget = false
    /// Copies whenever it changes to a new non-zero value
    var copyTrigger = 0
    
    @State private var pin: String = "------"
    @State private var showCopied: Bool = false
    /// Copy wave, 0...1 (0 = no wave on screen)
    @State private var wave: Double = 0
    /// Identifies the latest copy, so an earlier one's timer can't end its feedback
    @State private var copyID = 0
    @State private var lastCounter: UInt64 = 0
    @State private var isHovered: Bool = false
    /// A reference, so tracking visibility while scrolling never redraws the card
    @State private var visibility = Visibility()
    @Environment(\.isPopoverVisible) private var isPopoverVisible
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accent: Color { CardColorModel.accent(for: account.colorIndex) }
    private var deep: Color { CardColorModel.deep(for: account.colorIndex) }
    
    /// Natural height of a card with both issuer and name
    private static let cardHeight: CGFloat = 91
    /// Concentric with the window: its 28 pt radius minus the list's 10 pt margin
    private static let cardShape = RoundedRectangle(cornerRadius: 18)

    /// One clock shared by every row. A per-instance publisher was rebuilt on every
    /// struct init and resubscribed each time.
    fileprivate static let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// Current code per account for its 30 s window (only the 6-digit code, never the secret).
    private static var pinCache: [UUID: (counter: UInt64, pin: String)] = [:]
    
    var formattedPin: String {
        guard pin.count == 6 else { return pin }
        let index = pin.index(pin.startIndex, offsetBy: 3)
        return "\(pin[..<index]) \(pin[index...])"
    }

    var body: some View {
        HStack(spacing: 13) {
            orb

            VStack(alignment: .leading, spacing: 3) {
                // Identifiers
                VStack(alignment: .leading, spacing: 1) {
                    // Issuer shown first and larger (falls back to name if absent)
                    if let issuer = account.issuer, !issuer.isEmpty {
                        Text(issuer)
                            .font(.headline)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(account.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.95))
                            .lineLimit(1)
                    } else {
                        Text(account.name)
                            .font(.headline)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }
                }
                
                .modifier(LegibleShadow(color: deep))

                // Code, with the copy confirmation beside it
                HStack(alignment: .center) {
                    Text(formattedPin)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .kerning(1.5)
                        .lineLimit(1)
                        .fixedSize()
                        // Never dimmed near expiry: that is when it has to be read fastest
                        .foregroundColor(.white)
                        .contentTransition(.numericText())
                        .modifier(LegibleShadow(color: deep))
                    
                    Spacer(minLength: 4)

                    if showCopied {
                        Text("Copied!")
                            .font(.system(.caption, design: .rounded).bold())
                            .foregroundColor(.white)
                            .fixedSize()
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(deep.opacity(0.75)))
                            .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
                    } else if isReturnTarget {
                        Image(systemName: "return")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .modifier(LegibleShadow(color: deep))
                    }
                }
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 13)
        // Same height with or without an issuer line (content stays centred)
        .frame(minHeight: Self.cardHeight)
        .background(
            Self.cardShape
                .fill(
                    LinearGradient(
                        colors: [CardColorModel.fuller(for: account.colorIndex), CardColorModel.color(for: account.colorIndex)],
                        startPoint: .bottomLeading,
                        endPoint: .topTrailing
                    )
                )
                // Drop shadow from the card shape only (not from the text/orb above it)
                .shadow(color: .black.opacity(0.14), radius: 5, x: 0, y: 2)
                // Hover highlight: a plain overlay, no filters or animated shadow radius
                .overlay(Self.cardShape.fill(Color.white.opacity(isHovered ? 0.10 : 0)))
                // Glass sheen: light from the top, fading out by mid-card
                .overlay(
                    Self.cardShape
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.15), location: 0),
                                    .init(color: .white.opacity(0.0), location: 0.5),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
                // Behind the text, so the code stays readable while it passes
                .overlay { if wave > 0 { copyWave } }
                // Specular rim, brighter on the top-left edge
                .overlay(
                    Self.cardShape
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.85), .white.opacity(0.2)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
        )
        .scaleEffect(isHovered ? 1.015 : 1)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover { isHovered = $0 }
        .onTapGesture {
            copyToClipboard()
        }
        .onScrollVisibilityChange(threshold: 0.01) { visibility.isOnScreen = $0 }
        .onChange(of: copyTrigger) { _, trigger in
            if trigger > 0 { copyToClipboard() }
        }
        .onReceive(Self.ticker) { _ in
            // The popover's views stay alive after it closes: do nothing until it reopens
            if isPopoverVisible { updateTOTP() }
        }
        .onChange(of: isPopoverVisible) { _, visible in
            if visible { updateTOTP(animated: false) }
        }
        .onAppear {
            updateTOTP()
        }
    }
    
    /// Glossy orb in the vivid version of the card's pastel, circled by the countdown
    private var orb: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [CardColorModel.accentHighlight(for: account.colorIndex), accent],
                        center: UnitPoint(x: 0.35, y: 0.3),
                        startRadius: 2,
                        endRadius: 30
                    )
                )
                // Shadow on the shape alone: far cheaper than shadowing the composited ZStack
                .shadow(color: accent.opacity(0.4), radius: 4, x: 0, y: 2)
                .frame(width: 44, height: 44)
            // Specular highlight
            Ellipse()
                .fill(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: 28, height: 15)
                .offset(y: -11)
            // The monogram turns into a checkmark after a copy
            Group {
                if showCopied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 19, weight: .heavy))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                } else {
                    Text(String((account.issuer ?? account.name).prefix(1)).uppercased())
                        .font(.title2.weight(.bold))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.18), radius: 1, x: 0, y: 1)

            CountdownRing(accent: accent)
        }
        .frame(width: 56, height: 56)
    }

    /// Ring of light spreading from the orb. Exists only while a copy animates.
    private var copyWave: some View {
        ZStack(alignment: .leading) {
            Color.clear
            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: accent.opacity(0.10), location: 0),
                            .init(color: accent.opacity(0.35), location: 0.62),
                            .init(color: .white.opacity(0.95), location: 0.86),
                            .init(color: .white.opacity(0), location: 1),
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 28
                    )
                )
                .frame(width: 56, height: 56)
                .modifier(WaveEffect(progress: wave))
                .padding(.leading, 13)
        }
        .clipShape(Self.cardShape)
    }

    private func updateTOTP(animated: Bool = true) {
        let now = Date().timeIntervalSince1970
        let interval = 30.0
        let counter = UInt64(now / interval)

        // Counter-based refresh: immune to timer jitter, App Nap, and popover reopen.
        // timeRemaining > 29 would miss rollovers on a delayed tick; counter change never does.
        if pin == "------" || pin == "N/A" || counter != lastCounter {
            lastCounter = counter
            // Searching removes and recreates rows (fresh @State):
            // reuse the code already computed for this 30 s window instead of hitting
            // the Keychain on the main thread for every re-appearing row.
            if let cached = Self.pinCache[account.id], cached.counter == counter {
                pin = cached.pin
                return
            }
            if let secret = try? KeychainManager.getSecret(for: account.secretReference) {
                if let newPin = try? TOTPGenerator.generatePIN(secret: secret) {
                    Self.pinCache[account.id] = (counter, newPin)
                    // Animate only real rollovers, not the first fill from "------", and only on
                    // screen: every code changes at once, and animating them all drops frames
                    if pin == "------" || !animated || !visibility.isOnScreen {
                        pin = newPin
                    } else {
                        withAnimation(.snappy) { pin = newPin }
                    }
                } else {
                    pin = "ERR"
                }
            } else {
                pin = "N/A"
            }
        }
    }
    
    private func copyToClipboard() {
        updateTOTP()  // never copy a code from a previous window
        guard pin != "------" && pin != "ERR" && pin != "N/A" else { return }
        
        let pasteboard = NSPasteboard.general
        pasteboard.declareTypes([.string], owner: nil)
        pasteboard.setString(pin.replacingOccurrences(of: " ", with: ""), forType: .string)
        
        copyID += 1
        let id = copyID
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            showCopied = true
        }
        if !reduceMotion {
            wave = 0.001  // inserts the wave; it can only animate once it's on screen
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.7)) {
                    wave = 1
                } completion: {
                    if copyID == id { wave = 0 }
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            guard copyID == id else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                showCopied = false
            }
        }
    }
}

private final class Visibility {
    var isOnScreen = true
}

/// Tight edge that outlines the glyphs plus a soft halo, both in the card's hue:
/// keeps white text readable on the pastels
private struct LegibleShadow: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        content
            .shadow(color: color.opacity(0.75), radius: 0.6, x: 0, y: 0.5)
            .shadow(color: color.opacity(0.45), radius: 3, x: 0, y: 1)
    }
}

private struct WaveEffect: ViewModifier, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(1 + progress * 11)
            .opacity(1 - progress * progress)
    }
}

/// Ring around the orb. Owns the per-second state, so each tick redraws only this small view.
private struct CountdownRing: View {
    let accent: Color

    @Environment(\.isPopoverVisible) private var isPopoverVisible
    @State private var timeRemaining = Self.currentTimeRemaining()

    /// Deep red that still reads on every pastel (plain `.red` washes out on pink/peach)
    private static let expiringColor = Color(red: 0.78, green: 0.08, blue: 0.16)

    var body: some View {
        CircularProgressView(progress: timeRemaining / 30, color: timeRemaining <= 5 ? Self.expiringColor : accent)
            .padding(1.5)  // half the stroke, so it stays inside the frame
            .onReceive(AccountRowView.ticker) { _ in
                if isPopoverVisible { tick() }
            }
            .onChange(of: isPopoverVisible) { _, visible in
                if visible { tick() }
            }
    }

    private func tick() {
        timeRemaining = Self.currentTimeRemaining()
    }

    private static func currentTimeRemaining() -> Double {
        30 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 30)
    }
}
