import AppKit
import SwiftUI

/// Where a drop starts and lands, measured from the top left of its window.
struct Landing {
    let icon: CGPoint
    let card: CGRect
}

/// A window that springs out of the menu bar icon and shrinks back into it. It exists
/// only while open, so a closed one costs nothing.
@MainActor
final class Drop {
    @MainActor @Observable final class Motion { var isOpen = false }

    private static let margin = 44.0
    private static let gap = 6.0

    private(set) var isOpen = false
    private var panel: NSPanel?
    private var motion = Motion()
    private var landing = Landing(icon: .zero, card: .zero)

    func open(_ size: CGSize, from icon: NSRect, content: (Landing, Motion) -> some View) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(icon) }) else { return }
        panel?.orderOut(nil)
        let bar = screen.frame.maxY - icon.minY
        let left = min(max(icon.midX - size.width / 2, screen.frame.minX + 8), screen.frame.maxX - size.width - 8)
        // Reaches up over the menu bar, so things can fly out of it.
        let frame = NSRect(
            x: left - Self.margin, y: icon.minY - Self.gap - size.height - Self.margin,
            width: size.width + Self.margin * 2, height: bar + Self.gap + size.height + Self.margin)
        landing = Landing(
            icon: CGPoint(x: icon.midX - frame.minX, y: screen.frame.maxY - icon.midY),
            card: CGRect(origin: CGPoint(x: Self.margin, y: bar + Self.gap), size: size))
        motion = Motion()
        let panel = KeyPanel.floating(frame, level: NSWindow.Level.popUpMenu.rawValue)
        let host = NSHostingView(rootView: content(landing, motion).environment(\.colorScheme, .dark))
        panel.contentView = host
        panel.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        self.panel = panel
        isOpen = true
        // Only once the closed state is on screen, or there is nothing to spring from and
        // it just appears.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.035) { [motion, weak self] in
            if self?.isOpen == true, self?.motion === motion { motion.isOpen = true }
        }
    }

    func close(then done: @escaping @MainActor () -> Void = {}) {
        guard isOpen, let panel else { return }
        isOpen = false
        motion.isOpen = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            panel.orderOut(nil)
            panel.contentView = nil
            if self?.panel === panel { self?.panel = nil }
            done()
        }
    }

    /// Takes the keyboard, so Escape closes it. The app in front stays in front.
    func takeKeys(onEscape: @escaping @MainActor () -> Void) {
        (panel as? KeyPanel)?.onEscape = onEscape
        panel?.makeKey()
    }

    func ignoreMouse() { panel?.ignoresMouseEvents = true }

    /// Whether a click in this window missed the card.
    func missed(_ event: NSEvent) -> Bool {
        guard let panel, event.window === panel else { return true }
        let at = CGPoint(x: event.locationInWindow.x, y: panel.frame.height - event.locationInWindow.y)
        return !landing.card.contains(at)
    }
}

final class KeyPanel: NSPanel {
    var onEscape: @MainActor () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_: Any?) { onEscape() }
}

extension NSPanel {
    /// A see-through panel that floats over everything and never activates the app.
    static func floating(_ frame: NSRect, level: Int) -> Self {
        let panel = Self(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(level)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        return panel
    }
}
