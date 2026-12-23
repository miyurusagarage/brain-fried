import AppKit
import SwiftUI

/// Sits beside the window macOS asks for permission with, and shows what to press in it.
@MainActor
final class Guide {
    enum Step { case question, list }

    static let size = CGSize(width: 304, height: 128)
    static let dialog = "com.apple.accessibility.universalAccessAuthWarn"
    static let settings = "com.apple.systempreferences"
    private static let gap = 10.0
    // Room for the shadow.
    private static let margin = 32.0

    private var panel: NSPanel?
    private var step: Step?

    func show(_ step: Step, beside window: CGRect) {
        let screens = NSScreen.screens
        let shared = { (screen: NSScreen) in screen.frame.intersection(window).width * screen.frame.intersection(window).height }
        guard let screen = screens.max(by: { shared($0) < shared($1) }) else { return }
        let spot = Self.spot(beside: window, in: screen.visibleFrame)
        let frame = NSRect(origin: spot, size: Self.size).insetBy(dx: -Self.margin, dy: -Self.margin)
        if step != self.step {
            self.step = step
            panel?.orderOut(nil)
            let panel = NSPanel.floating(frame, level: NSWindow.Level.popUpMenu.rawValue)
            panel.ignoresMouseEvents = true
            panel.contentView = NSHostingView(rootView: Pointer(step: step).padding(Self.margin).environment(\.colorScheme, .dark))
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            panel.animator().alphaValue = 1
            self.panel = panel
        } else if let panel, panel.frame != frame {
            panel.setFrame(frame, display: true, animate: true)
        }
    }

    func close() {
        guard let panel else { return }
        panel.orderOut(nil)
        panel.contentView = nil
        self.panel = nil
        step = nil
    }

    /// Under the window if it fits there, else to its right or left, else over its foot.
    static func spot(beside window: CGRect, in screen: CGRect) -> CGPoint {
        func inside(_ value: Double, _ low: Double, _ high: Double) -> Double { max(low, min(value, high)) }
        let x = inside(window.midX - size.width / 2, screen.minX, screen.maxX - size.width)
        let y = inside(window.midY - size.height / 2, screen.minY, screen.maxY - size.height)
        if window.minY - gap - size.height >= screen.minY { return CGPoint(x: x, y: window.minY - gap - size.height) }
        if window.maxX + gap + size.width <= screen.maxX { return CGPoint(x: window.maxX + gap, y: y) }
        if window.minX - gap - size.width >= screen.minX { return CGPoint(x: window.minX - gap - size.width, y: y) }
        return CGPoint(x: x, y: max(window.minY, screen.minY) + gap)
    }
}

/// A picture of the thing to press, and what it is called.
struct Pointer: View {
    let step: Guide.Step

    var body: some View {
        VStack(spacing: 10) {
            Text(step == .question ? "Find this button and press it" : "Find this switch and flip it on")
                .font(.system(size: 16, weight: .bold, design: .rounded))
            TimelineView(.periodic(from: .now, by: 0.9)) { time in
                let on = Int(time.date.timeIntervalSinceReferenceDate / 0.9) % 2 == 0
                Group {
                    if step == .question { button(on) } else { row(on) }
                }
                .animation(.spring(response: 0.32, dampingFraction: 0.75), value: on)
            }
            Text(step == .question ? "I only look at which chat is open." : "Your Mac may ask for your password.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(width: Guide.size.width, height: Guide.size.height)
        .background { Glass(corner: 22) }
        .accessibilityElement(children: .combine)
    }

    private func button(_ on: Bool) -> some View {
        Text("Open System Settings").font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 16).frame(height: 32)
            .background(.white.opacity(on ? 0.3 : 0.16), in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.yellow, lineWidth: 2).opacity(on ? 1 : 0.35) }
            .scaleEffect(on ? 1.03 : 1)
    }

    private func row(_ on: Bool) -> some View {
        HStack(spacing: 9) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 24, height: 24)
            Text("Brain Fried").font(.system(size: 13, weight: .semibold))
            Spacer()
            Capsule().fill(on ? AnyShapeStyle(.blue) : AnyShapeStyle(.white.opacity(0.25)))
                .frame(width: 38, height: 22)
                .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).padding(2) }
        }
        .padding(.horizontal, 11).frame(width: 232, height: 38)
        .background(.white.opacity(0.1), in: .rect(cornerRadius: 11, style: .continuous))
    }
}
