import SwiftUI
import Combine

struct AccountRowView: View {
    let account: OTPAccount
    
    @State private var pin: String = "------"
    @State private var isExpiring: Bool = false
    @State private var showCopied: Bool = false
    @State private var lastCounter: UInt64 = 0
    @State private var isHovered: Bool = false
    @Environment(\.isPopoverVisible) private var isPopoverVisible

    private var accent: Color { CardColorModel.accent(for: account.colorIndex) }
    
    /// Natural height of a card with both issuer and name
    private static let cardHeight: CGFloat = 91

    /// One clock shared by every row. A per-instance publisher was rebuilt on every
    /// struct init (LazyVStack re-inits rows while scrolling) and resubscribed each time.
    fileprivate static let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// Current code per account for its 30 s window (only the 6-digit code, never the secret).
    private static var pinCache: [UUID: (counter: UInt64, pin: String)] = [:]
    
    var formattedPin: String {
        guard pin.count == 6 else { return pin }
        let index = pin.index(pin.startIndex, offsetBy: 3)
        return "\(pin[..<index]) \(pin[index...])"
    }

    var body: some View {
        HStack(spacing: 16) {
            // Glossy orb in the vivid version of the card's pastel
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
                    .shadow(color: accent.opacity(0.45), radius: 6, x: 0, y: 3)
                // Specular highlight
                Ellipse()
                    .fill(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 28, height: 15)
                    .offset(y: -11)
                Text(String((account.issuer ?? account.name).prefix(1)).uppercased())
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.18), radius: 1, x: 0, y: 1)
            }
            .frame(width: 44, height: 44)
            
            VStack(alignment: .leading, spacing: 6) {
                // Identifiers
                VStack(alignment: .leading, spacing: 2) {
                    // Issuer shown first and larger (falls back to name if absent)
                    if let issuer = account.issuer, !issuer.isEmpty {
                        Text(issuer)
                            .font(.headline)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(account.name)
                            .font(.caption.weight(.medium))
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
                
                .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)

                // Code and Timer directly underneath
                HStack(alignment: .center) {
                    Text(formattedPin)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .kerning(1.5)
                        // Dimmed in the last seconds: "this code is about to change". A plain colour:
                        // an animated .opacity() here made scrolling stutter until the rollover
                        .foregroundColor(.white.opacity(isExpiring ? 0.85 : 1))
                        .contentTransition(.numericText())
                        .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                    
                    Spacer()
                    
                    CountdownView(accent: accent)
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        // Same height with or without an issuer line (content stays centred)
        .frame(minHeight: Self.cardHeight)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(CardColorModel.color(for: account.colorIndex))
                // Drop shadow from the card shape only (not from the text/orb above it)
                .shadow(color: .black.opacity(0.14), radius: 5, x: 0, y: 2)
                // Hover highlight: a plain overlay, no filters or animated shadow radius
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color.white.opacity(isHovered ? 0.10 : 0))
                )
                // Glass sheen: light from the top, fading out by mid-card
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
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
                // Specular rim, brighter on the top-left edge
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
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
        .overlay {
            if showCopied {
                // Frosted veil tinted with the card colour
                RoundedRectangle(cornerRadius: 20)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .fill(CardColorModel.color(for: account.colorIndex).opacity(0.45))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .fill(Color.black.opacity(0.12))
                    )
                    .overlay {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Copied!")
                        }
                        .font(.system(.headline, design: .rounded))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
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
    
    private func updateTOTP(animated: Bool = true) {
        let now = Date().timeIntervalSince1970
        let interval = 30.0
        let counter = UInt64(now / interval)
        // Written only when it changes, so the whole card isn't re-evaluated every second
        let expiring = interval - now.truncatingRemainder(dividingBy: interval) <= 5
        if expiring != isExpiring { isExpiring = expiring }

        // Counter-based refresh: immune to timer jitter, App Nap, and popover reopen.
        // timeRemaining > 29 would miss rollovers on a delayed tick; counter change never does.
        if pin == "------" || pin == "N/A" || counter != lastCounter {
            lastCounter = counter
            // LazyVStack recreates rows (fresh @State) as they scroll back into view:
            // reuse the code already computed for this 30 s window instead of hitting
            // the Keychain on the main thread for every re-appearing row.
            if let cached = Self.pinCache[account.id], cached.counter == counter {
                pin = cached.pin
                return
            }
            if let secret = try? KeychainManager.getSecret(for: account.secretReference) {
                if let newPin = try? TOTPGenerator.generatePIN(secret: secret) {
                    Self.pinCache[account.id] = (counter, newPin)
                    // Animate only real rollovers, not the first fill from "------"
                    if pin == "------" || !animated {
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
        
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            showCopied = true
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.easeInOut(duration: 0.2)) {
                showCopied = false
            }
        }
    }
}

/// Seconds + ring. Owns the per-second state, so each tick redraws only this small view.
private struct CountdownView: View {
    let accent: Color

    @Environment(\.isPopoverVisible) private var isPopoverVisible
    @State private var timeRemaining = Self.currentTimeRemaining()

    /// Deep red that still reads on every pastel (plain `.red` washes out on pink/peach)
    private static let expiringColor = Color(red: 0.78, green: 0.08, blue: 0.16)

    private var isExpiring: Bool { timeRemaining <= 5 }

    var body: some View {
        HStack(spacing: 6) {
            // Seconds only near the end, left of the ring so the ring never moves
            if timeRemaining <= 10 {
                Text("\(Int(timeRemaining))s")
                    .font(.system(.caption2, design: .rounded).bold())
                    .foregroundColor(isExpiring ? Self.expiringColor : .white.opacity(0.9))
                    .monospacedDigit()
                    .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
            }
            CircularProgressView(progress: timeRemaining / 30, color: isExpiring ? Self.expiringColor : accent)
                .frame(width: 21, height: 21)
        }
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
