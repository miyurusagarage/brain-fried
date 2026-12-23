import AppKit

/// Everything the egg can feel. None of it needs a permission, and none of it says what
/// was typed or what is on the screen.
@MainActor
struct Senses {
    private var counted: Hands?

    /// Seconds since the keyboard or mouse was last touched.
    static var idle: Double {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// What the hands did since this was last asked.
    mutating func hands() -> Hands {
        func count(_ type: CGEventType) -> Int { Int(CGEventSource.counterForEventType(.hidSystemState, eventType: type)) }
        let total = Hands(keys: count(.keyDown), clicks: count(.leftMouseDown), scrolls: count(.scrollWheel))
        defer { counted = total }
        guard let counted else { return Hands() }
        return Hands(
            keys: max(0, total.keys - counted.keys), clicks: max(0, total.clicks - counted.clicks),
            scrolls: max(0, total.scrolls - counted.scrolls))
    }

    /// The number of an app's front window. Dialogs and palettes are not places.
    static func window(of app: NSRunningApplication) -> Int {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        for window in list where window[kCGWindowOwnerPID] as? pid_t == app.processIdentifier && window[kCGWindowLayer] as? Int == 0 {
            guard let box = window[kCGWindowBounds] as? [String: Double], box["Width"] ?? 0 >= 500, box["Height"] ?? 0 >= 350 else { continue }
            return window[kCGWindowNumber] as? Int ?? 0
        }
        return 0
    }

    /// Where an app's biggest window is, if it is on screen.
    static func frame(of bundle: String) -> CGRect? {
        let ids = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).map(\.processIdentifier)
        guard !ids.isEmpty, let top = NSScreen.screens.first?.frame.maxY else { return nil }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        let frames = list.filter { ids.contains($0[kCGWindowOwnerPID] as? pid_t ?? 0) }.compactMap {
            ($0[kCGWindowBounds] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
        }
        guard let frame = frames.max(by: { $0.width * $0.height < $1.width * $1.height }), frame.height >= 100 else { return nil }
        // That was measured from the top.
        return CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
    }
}
