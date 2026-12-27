import SwiftUI
import AppKit

extension EnvironmentValues {
    /// False while the menu bar window is closed: its views stay alive, so timers and
    /// animations must check this to avoid burning CPU in the background.
    @Entry var isPopoverVisible: Bool = true
}

struct WindowConfigurator: NSViewRepresentable {
    @Binding var isVisible: Bool

    func makeNSView(context: Context) -> NSView {
        let view = ConfiguratorView()
        view.onVisibilityChange = { isVisible = $0 }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// NSView subclass so styling runs in viewDidMoveToWindow, which fires deterministically
// when the view enters the window hierarchy — unlike DispatchQueue.main.async, which
// has no guarantee that view.window is non-nil by the next runloop tick for MenuBarExtra.
private final class ConfiguratorView: NSView {
    var onVisibilityChange: ((Bool) -> Void)?

    @objc private func occlusionChanged(_ notification: Notification) {
        guard let window else { return }
        onVisibilityChange?(window.occlusionState.contains(.visible))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: window)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.styleMask = .borderless
        window.hasShadow = false
        if let contentView = window.contentView {
            contentView.wantsLayer = true
            // Concentric with the cards: 18 pt radius + 10 pt margin
            contentView.layer?.cornerRadius = 28
            contentView.layer?.cornerCurve = .continuous
            contentView.layer?.masksToBounds = true
        }
    }
}
