import SwiftUI
import Combine

struct AccountTileView: View {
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

    private var deep: Color { CardColorModel.deep(for: account.colorIndex) }
    
    /// Three rows fit and a fourth peeks out, so it's clear there is more to scroll
    static let height: CGFloat = 128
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
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                orb
                Spacer(minLength: 4)
                if showCopied {
                    Text("Copied!")
                        .font(.system(.caption, design: .rounded).bold())
                        .foregroundColor(deep)
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(.white))
                        .transition(.scale(scale: 0.6, anchor: .topTrailing).combined(with: .opacity))
                } else if isReturnTarget {
                    Image(systemName: "return")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(4)
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 0) {
                // Issuer shown first and larger (falls back to name if absent)
                if let issuer = account.issuer, !issuer.isEmpty {
                    Text(issuer)
                        .font(.system(size: 13, weight: .bold))
                        .lineLimit(1)
                    // Middle: both ends of an email tell accounts apart
                    Text(account.name)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(account.name)
                        .font(.system(size: 13, weight: .bold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text(formattedPin)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .kerning(0.5)
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.numericText())
                    .padding(.top, 2)
            }
            .foregroundColor(.white)
            // In the tile's own hue: keeps white text crisp without greying the colour
            .shadow(color: deep.opacity(0.55), radius: 1.5, x: 0, y: 1)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        .background(
            Self.cardShape
                .fill(CardColorModel.tileGradient(for: account.colorIndex))
                // Drop shadow from the card shape only (not from the text/orb above it)
                .shadow(color: .black.opacity(0.15), radius: 5, x: 0, y: 2)
                // Hover highlight: a plain overlay, no filters or animated shadow radius
                .overlay(Self.cardShape.fill(Color.white.opacity(isHovered ? 0.10 : 0)))
                // Behind the text, so the code stays readable while it passes
                .overlay { if wave > 0 { copyWave } }
                // Specular rim, brighter at the top
                .overlay(
                    Self.cardShape
                        .strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                            lineWidth: 1
                        )
                )
        )
        .scaleEffect(isHovered ? 1.015 : 1)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover { isHovered = $0 }
        .help(Text(verbatim: account.name))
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
    
    /// White glass orb circled by the countdown, as in the app icon
    private var orb: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.16)], startPoint: .top, endPoint: .bottom))
                .frame(width: 31, height: 31)
            // The monogram turns into a checkmark after a copy
            Group {
                if showCopied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .heavy))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                } else {
                    Monogram(letter: String((account.issuer ?? account.name).prefix(1)).uppercased())
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .foregroundColor(.white)
            .shadow(color: deep.opacity(0.4), radius: 1, x: 0, y: 1)

            CountdownRing()
        }
        .frame(width: 40, height: 40)
    }

    /// Ring of light spreading from the orb. Exists only while a copy animates.
    private var copyWave: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: .white.opacity(0.06), location: 0),
                            .init(color: .white.opacity(0.18), location: 0.62),
                            .init(color: .white.opacity(0.85), location: 0.86),
                            .init(color: .white.opacity(0), location: 1),
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 20
                    )
                )
                .frame(width: 40, height: 40)
                .modifier(WaveEffect(progress: wave))
                .padding(11)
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

private struct WaveEffect: ViewModifier, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(1 + progress * 10)
            .opacity(1 - progress * progress)
    }
}

/// Seconds left in the 30 s window. Views using it own the per-second state, so a tick
/// redraws only them and never the tile.
private enum Countdown {
    static func remaining() -> Double {
        30 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 30)
    }
}

/// Ring around the orb. White on every tile, so it can't clash with the tile's colour.
private struct CountdownRing: View {
    @Environment(\.isPopoverVisible) private var isPopoverVisible
    @State private var remaining = Countdown.remaining()

    var body: some View {
        CircularProgressView(progress: remaining / 30, color: .white)
            .padding(1.5)  // half the stroke, so it stays inside the frame
            .onReceive(AccountTileView.ticker) { _ in
                if isPopoverVisible { remaining = Countdown.remaining() }
            }
            .onChange(of: isPopoverVisible) { _, visible in
                if visible { remaining = Countdown.remaining() }
            }
    }
}

/// The account's initial, replaced by the seconds left when the code is about to change
private struct Monogram: View {
    let letter: String

    @Environment(\.isPopoverVisible) private var isPopoverVisible
    @State private var secondsLeft = Self.expiringSeconds()

    var body: some View {
        Text(secondsLeft.map(String.init) ?? letter)
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .onReceive(AccountTileView.ticker) { _ in
                if isPopoverVisible { update() }
            }
            .onChange(of: isPopoverVisible) { _, visible in
                if visible { update() }
            }
    }

    /// Written only when it changes: for 25 s out of 30 a tick costs nothing
    private func update() {
        let new = Self.expiringSeconds()
        if new != secondsLeft { secondsLeft = new }
    }

    private static func expiringSeconds() -> Int? {
        let remaining = Countdown.remaining()
        return remaining <= 5 ? max(1, Int(remaining.rounded(.up))) : nil
    }
}
