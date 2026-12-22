import AppKit
import ApplicationServices

/// Which browser tab is in front. Off until it is asked for, because macOS only allows it
/// with the Accessibility permission. It can tell that the tab changed, and never looks at
/// its title, its address or the page. Browsers can be slow to answer, so it asks from
/// the background.
actor Tabs {
    enum State { case off, waiting, on }

    // Firefox slows down once anything looks at its tabs, so it is left alone.
    private static let browsers: Set = [
        "com.apple.Safari", "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary",
        "com.brave.Browser", "com.microsoft.edgemac", "com.vivaldi.Vivaldi", "org.chromium.Chromium",
    ]
    /// A browser that hangs must not take the egg with it.
    private static let patience: Float = 0.2
    /// Safari hides its tabs while there is only one, so look again now and then.
    private static let again = 15.0

    private var numbers: [AXUIElement: Int] = [:]
    private var window: AXUIElement?
    private var strip: AXUIElement?
    private var tab: AXUIElement?
    private var looked = -Double.infinity

    static var allowed: Bool { AXIsProcessTrusted() }

    /// Has macOS ask, and puts the app in the list in System Settings.
    static func ask() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    static func has(_ app: NSRunningApplication) -> Bool { browsers.contains(app.bundleIdentifier ?? "") }

    /// A number for the front tab that stays the same for as long as the tab is open, or 0.
    func front(of browser: pid_t, at now: Double) -> Int {
        let app = AXUIElementCreateApplication(browser)
        AXUIElementSetMessagingTimeout(app, Self.patience)
        guard let front: AXUIElement = Self.read(app, kAXFocusedWindowAttribute) else { return 0 }
        if front != window { (window, strip, tab, looked) = (front, nil, nil, -.infinity) }
        // Usually it is still the same tab, and asking that is quick.
        if let tab, Self.isPicked(tab) { return number(tab) }
        if strip == nil, now - looked >= Self.again {
            looked = now
            strip = Self.strip(in: front)
        }
        guard let strip else { return 0 }
        guard let tabs: [AXUIElement] = Self.read(strip, kAXChildrenAttribute) else {
            self.strip = nil
            return 0
        }
        tab = tabs.first(where: Self.isPicked)
        return tab.map { number($0) } ?? 0
    }

    private func number(_ tab: AXUIElement) -> Int {
        if let known = numbers[tab] { return known }
        numbers[tab] = numbers.count + 1
        return numbers.count
    }

    private static func isPicked(_ tab: AXUIElement) -> Bool {
        let role: String? = read(tab, kAXRoleAttribute)
        let value: NSNumber? = read(tab, kAXValueAttribute)
        return role == kAXRadioButtonRole && value?.boolValue == true
    }

    /// Whatever holds the tabs. Never looks inside a page.
    private static func strip(in window: AXUIElement) -> AXUIElement? {
        var queue = [(element: window, inTabs: false)]
        var next = 0
        while next < min(queue.count, 300) {
            let (element, inTabs) = queue[next]
            next += 1
            guard let role: String = read(element, kAXRoleAttribute) else { return nil }
            if role == "AXWebArea" { continue }
            let children: [AXUIElement] = read(element, kAXChildrenAttribute) ?? []
            let isTabs = inTabs || role == kAXTabGroupRole
            if isTabs, children.contains(where: isPicked) { return element }
            queue += children.map { ($0, isTabs) }
        }
        return nil
    }

    private static func read<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success, let value else { return nil }
        // Swift can't check the type of an AXUIElement by itself.
        if T.self == AXUIElement.self, CFGetTypeID(value) != AXUIElementGetTypeID() { return nil }
        return value as? T
    }
}
