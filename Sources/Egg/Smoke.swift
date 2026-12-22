import AppKit

/// Smoke over every screen. The windows exist only while there is smoke, and
/// clicks and typing go straight through them.
@MainActor
final class Smoke {
    private var screens: [SmokeScreen] = []
    private var clearing: Timer?

    func show(_ pan: Pan, burnt: Int, now: Double) {
        guard pan.haze > 0 else { return clear() }
        clearing?.invalidate()
        clearing = nil
        if screens.isEmpty { screens = NSScreen.screens.map(SmokeScreen.init) }
        for screen in screens { screen.show(pan, burnt: burnt, now: now) }
    }

    private func clear() {
        guard !screens.isEmpty, clearing == nil else { return }
        for screen in screens { screen.level(0, fried: false) }
        clearing = .scheduledTimer(withTimeInterval: 2.2, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.screens.forEach { $0.panel.orderOut(nil) }
                self?.screens = []
                self?.clearing = nil
            }
        }
    }
}

@MainActor
private final class SmokeScreen {
    let panel: NSPanel
    private let dark = CALayer(), cloud = CALayer()
    private let words = NSStackView()
    private let title, order, count, hint: NSTextField
    private var blame: String?
    private var shown = -1.0

    init(_ screen: NSScreen) {
        // Just under the menu bar, so the egg stays in sight and in reach.
        panel = NSPanel.floating(screen.frame, level: NSWindow.Level.mainMenu.rawValue - 1)
        panel.ignoresMouseEvents = true
        let size = screen.frame.size
        func text(_ size: Double, _ weight: NSFont.Weight) -> NSTextField {
            let label = NSTextField(labelWithString: "")
            label.font = .systemFont(ofSize: size, weight: weight)
            label.textColor = .white
            label.alignment = .center
            label.maximumNumberOfLines = 2
            return label
        }
        title = text(min(104, max(36, size.width * 0.062)), .heavy)
        order = text(min(26, max(17, size.width * 0.016)), .semibold)
        count = text(min(140, max(64, size.width * 0.09)), .heavy)
        hint = text(15, .regular)

        let view = NSView(frame: NSRect(origin: .zero, size: size))
        view.wantsLayer = true
        dark.frame = view.bounds
        dark.backgroundColor = CGColor(red: 0.15, green: 0.14, blue: 0.137, alpha: 1)
        dark.opacity = 0
        cloud.frame = view.bounds
        cloud.opacity = 0
        cloud.setAffineTransform(CGAffineTransform(translationX: 0, y: -size.height))
        for _ in 0..<40 { cloud.addSublayer(Self.puff(size)) }
        view.layer?.addSublayer(dark)
        view.layer?.addSublayer(cloud)

        words.orientation = .vertical
        words.setViews([title, order, count, hint], in: .center)
        words.setCustomSpacing(size.height * 0.04, after: title)
        words.alphaValue = 0
        words.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(words)
        words.centerXAnchor.constraint(equalTo: view.centerXAnchor).isActive = true
        words.centerYAnchor.constraint(equalTo: view.centerYAnchor).isActive = true
        panel.contentView = view
        panel.orderFrontRegardless()
    }

    func show(_ pan: Pan, burnt: Int, now: Double) {
        level(pan.haze, fried: pan.fried)
        guard pan.fried else { return blame = nil }
        // Fixed at the moment of frying, so it doesn't change mid-sentence.
        let cause = blame ?? (pan.agents >= 3 ? "on \(pan.agents) agents." : pan.hops >= 3 ? "on \(pan.hops) app switches." : "on being poked.")
        blame = cause
        title.stringValue = "This is your brain\n\(cause)"
        order.stringValue = now - pan.caught < 3 ? "I saw that." : "Hands off everything."
        count.stringValue = String(Int(max(0, Pan.handsOff - pan.idle).rounded(.up)))
        hint.stringValue = (burnt > 1 ? "Egg \(burnt) today. " : "") + "Emergency? Click the egg in the menu bar."
    }

    /// Thin smoke hugs the bottom of the screen; thick smoke covers it.
    func level(_ haze: Double, fried: Bool) {
        guard haze != shown else { return }
        shown = haze
        CATransaction.begin()
        CATransaction.setAnimationDuration(fried ? 2 : 1.6)
        dark.opacity = Float(fried ? 0.82 : haze * 0.3)
        cloud.opacity = Float(fried ? 1 : min(1, haze * 2.2))
        cloud.setAffineTransform(CGAffineTransform(translationX: 0, y: fried ? 0 : -cloud.bounds.height * (0.95 - haze)))
        CATransaction.commit()
        NSAnimationContext.runAnimationGroup {
            $0.duration = fried ? 1.4 : 0.6
            words.animator().alphaValue = fried ? 1 : 0
        }
    }

    /// A puff that drifts up and turns forever. Core Animation does the work.
    private static func puff(_ screen: CGSize) -> CALayer {
        let puff = CALayer()
        let side = max(screen.width, screen.height) * .random(in: 0.3...0.65)
        puff.contents = Art.puff
        puff.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        puff.opacity = .random(in: 0.6...0.95)
        // Where it rests is also what a still picture shows.
        puff.position = CGPoint(x: .random(in: 0...screen.width), y: .random(in: 0...screen.height))
        let rise = CABasicAnimation(keyPath: "position.y")
        rise.fromValue = -side / 2
        rise.toValue = screen.height + side / 2
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = 0
        turn.toValue = Bool.random() ? Double.pi : -Double.pi
        let drift = CAAnimationGroup()
        drift.animations = [rise, turn]
        drift.duration = .random(in: 16...34)
        drift.timeOffset = .random(in: 0...drift.duration)
        drift.repeatCount = .infinity
        drift.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        puff.add(drift, forKey: "drift")
        return puff
    }
}
