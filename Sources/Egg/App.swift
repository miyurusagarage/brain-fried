import AppKit

@MainActor
final class App: NSObject, NSApplicationDelegate {
    // Agents are sampled this often, and it is also how slowly a calm egg checks in.
    private static let calm = 5.0
    private static let quiet = 12.0
    // Locking the screen is not a hop.
    private static let notApps: Set = ["com.apple.loginwindow", "com.apple.ScreenSaver.Engine", "com.apple.UserNotificationCenter", Guide.dialog]

    private var pan = Pan(at: App.now)
    private var trace = Trace(at: App.now)
    private var senses = Senses()
    private let link = Link()
    /// The other computers with this egg.
    private var others: [Update.Other] = []
    /// Where they were last seen on this computer, and the same as the rules know it.
    private var seen: Place?
    private var here: Place?
    private let spots = Spots()
    /// Waiting for a yes in System Settings, since when, and whether the way there has opened.
    private var isWaiting = false
    private var asking = -Double.infinity
    private var isShown = false
    private var front: NSRunningApplication?
    /// The last app used that has chats. They get their names after a while, in front or not.
    private var chatty: NSRunningApplication?
    private var typed = -Double.infinity
    private var agents = Agents()
    private var working = 0
    private var sampled = -Double.infinity
    private var ticked = -Double.infinity
    private var spoke = -Double.infinity
    private var timer: Timer?
    private let smoke = Smoke()
    private let kitchen = Kitchen()
    private let card = Drop()
    private let speech = Drop()
    private let guide = Guide()
    private var spoken: Timer?
    private let saved = UserDefaults.standard

    private let item = NSStatusBar.system.statusItem(withLength: 33)
    private var looks: [String: AppLook] = [:]
    private var watchers: [Any] = []
    private var opened = -Double.infinity
    private var closed = -Double.infinity
    private var leaning = false
    private var icon: [Int] = []

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_: Notification) {
        layOut()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        link.egg = { [weak self] in self?.pan ?? Pan(at: Self.now) }
        link.onUpdate = { [weak self] in self?.hear($0, unheard: $1) }
        link.connect()
        if let app = NSWorkspace.shared.frontmostApplication { hop(to: app) }
        if spotState == .waiting {
            isWaiting = true
            // The card says hello and asks, once ever. After that there is only the dot.
            // The icon needs a moment to find its place in the menu bar.
            if !saved.bool(forKey: "met") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.open(byHand: false) }
            }
        }
        tick()
    }

    // MARK: Signals

    @objc private func appChanged(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        // Whatever was typed until now was typed in the app being left.
        let hands = feel()
        if hands.keys > 0, let seen { see(seen, keys: hands.keys) }
        hop(to: app)
        tick()
    }

    private func hop(to app: NSRunningApplication) {
        guard app != .current, let name = app.localizedName, !Self.notApps.contains(app.bundleIdentifier ?? "") else { return }
        if looks[name] == nil, let icon = app.icon { looks[name] = AppLook(icon: icon, tint: Art.tint(icon), hasSpots: Spots.kind(of: app) != nil) }
        front = app
        if Spots.kind(of: app) == .chats { chatty = app }
        look(at: app, named: name)
    }

    private func feel() -> Hands {
        let hands = senses.hands()
        if hands.keys > 0 { typed = Self.now }
        trace.add(Senses.idle < 60 ? here : nil, hands, at: Self.now)
        return hands
    }

    /// Goes to wherever the person is in the front app. `hands` is what they did since the
    /// last look, or nothing if they only just got here.
    private func look(at app: NSRunningApplication, named name: String, hands: Hands? = nil) {
        var place = Place(app: name, window: Senses.window(of: app))
        let keys = hands?.keys ?? 0
        guard spotState == .on, let kind = Spots.kind(of: app) else { return see(place, keys: keys) }
        let id = app.processIdentifier
        let byHand = hands?.couldSwitch ?? true
        Task {
            switch kind {
            case .chats: place.agent = await spots.chat(in: id, byHand: byHand)
            case .tabs: place.tab = await spots.tab(in: id, at: Self.now)
            }
            // They may have left while the app was thinking.
            if front == app { see(place, keys: keys) }
        }
    }

    /// Once a second while there is heat, and every five when there is none.
    private func tick() {
        let now = Self.now
        let hands = feel()
        // Only hands can change the window or tab, so there is no need to look otherwise.
        if hands != Hands(), let front, let name = front.localizedName { look(at: front, named: name, hands: hands) } else {
            // Moving the mouse is not a step, but it is somebody.
            if Senses.idle < now - ticked { link.send(idle: Senses.idle) }
            if spotState == .on, let chatty, !chatty.isTerminated {
                let id = chatty.processIdentifier
                Task { await spots.chat(in: id, byHand: false) }
            }
        }
        ticked = now
        if isWaiting, Spots.allowed {
            isWaiting = false
            say("Got it. Now I’ll notice.")
        }
        coach()
        if now - sampled >= Self.calm - 0.5 {
            working = agents.working(at: now)
            sampled = now
            // An agent inside the front app that wakes as you type is the one you are talking to.
            // Agents only count when you talk to them. Working on their own, they are free.
            // Two at once could be either, so neither counts.
            if now - typed < Self.calm * 2, let front {
                let woken = agents.woken.filter { Agents.runs($0, inside: front.processIdentifier) }
                if woken.count == 1, let seen { act(.talk(to: woken[0], at: seen)) }
            }
        }
        leaning.toggle()
        change { $0.tick(idle: idle, at: now) }

        timer?.invalidate()
        let wait = isAsking ? 0.5 : pan.isCalm && !card.isOpen ? Self.calm : 1
        let next = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        next.tolerance = wait / 5
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    // MARK: One egg, several computers

    /// Seconds since any of their computers was touched, and whether this was the last one.
    private var idle: Double { others.reduce(Senses.idle) { min($0, Self.now - $1.touched) } }
    private var isHere: Bool { Senses.idle <= idle }

    private func see(_ place: Place, keys: Int) {
        seen = place
        act(.look(at: place, keys: keys))
    }

    /// Something they did on this computer. It counts at once, and the others hear of it.
    private func act(_ step: Step) {
        let hidden = link.hide(step)
        link.send(hidden, idle: Senses.idle)
        change {
            $0.tick(idle: idle, at: Self.now)
            $0.take(hidden, at: Self.now)
        }
        guard step != .poke else { return }
        here = pan.place
        if let seen { here?.app = seen.app }
    }

    /// The service knows best, except about what it has not heard yet.
    private func hear(_ update: Update, unheard: [Step]) {
        let wasCalm = pan.isCalm
        others = update.others
        change { pan in
            pan = update.pan
            for step in unheard { pan.take(step, at: Self.now) }
        }
        if wasCalm, !pan.isCalm { tick() }
    }

    @objc private func woke() { link.connect() }

    /// Someone opened an invite. A page could do that too, so it always asks.
    func application(_: NSApplication, open urls: [URL]) {
        guard let invite = urls.lazy.compactMap(Invite.init).first else { return }
        shut()
        let alert = NSAlert()
        alert.messageText = "Share one egg?"
        alert.informativeText = "All your computers heat the same egg, through \(invite.host). It hears when you type and switch. Never what or where."
        alert.addButton(withTitle: "Share")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        link.join(invite)
        say("Every kitchen. One egg.")
    }

    private func pressShare() {
        let on = link.state == .off
        link.turn(on: on)
        if !on { others = [] }
        say(on ? "Every kitchen. One egg." : "Just this one, then.")
        draw()
    }

    // MARK: Reactions

    private func change(_ step: (inout Pan) -> Void) {
        let before = pan
        step(&pan)
        if pan.fried && !before.fried { burn() }
        // Only the computer they are at talks to them.
        if !isHere {} else if before.fried && !pan.fried {
            say(pan.heat == 0 ? "Fresh egg. Be nice." : "Window’s open. Behave.")
        } else if pan.stage > before.stage, let line = [.warm: "Bit warm in here.", .sizzling: "I can hear myself.", .crispy: "I SMELL TOAST"][pan.stage] {
            say(line)
        } else if pan.hops > before.hops, pan.heat > before.heat, !pan.fried, Self.now - spoke > Self.quiet {
            let lines = [
                pan.agents >= 3 ? "\(pan.agents) agents. One you." : "\(here?.app ?? "That")? Really?",
                pan.lasted < 20 ? "That lasted \(max(1, Int(pan.lasted))) seconds." : "You were doing something.",
                "\(pan.inPlay) things on the go.", "Pick one. Any one.",
            ]
            say(lines[pan.hops % lines.count])
        }
        draw()
        smoke.show(pan, burnt: burntToday, now: Self.now)
    }

    private func draw() {
        if card.isOpen {
            kitchen.pan = pan
            kitchen.burnt = burntToday
            kitchen.trace = trace
            kitchen.looks = looks
            kitchen.spots = spotState
            kitchen.share = link.state
            kitchen.others = others.count
            kitchen.working = working
            kitchen.pattern = trace.pattern(pan, at: Self.now)
            // The egg has left the menu bar and is in the card.
            if icon != [-1] { item.button?.image = NSImage(systemSymbolName: "chevron.up", accessibilityDescription: "Close") }
            icon = [-1]
            return
        }
        // It fidgets once a second when it is hot, and holds still when it is not.
        let lean = pan.stage == .sizzling || pan.stage == .crispy ? (leaning ? 1 : -1) : 0
        let dot = spotState == .waiting
        let look = [Int(pan.heat / 2), pan.stage.rawValue, lean, dot ? 1 : 0]
        guard look != icon else { return }
        icon = look
        item.button?.image = Art.icon(pan.heat / 100, pan.stage, lean: lean, dot: dot)
        item.button?.setAccessibilityLabel("Egg, \(pan.stage)" + (dot ? ", needs your help" : ""))
    }

    /// In the card if it is open, else in a bubble under the icon.
    private func say(_ line: String) {
        spoke = Self.now
        spoken?.invalidate()
        if card.isOpen {
            kitchen.line = line
        } else if let icon = item.button?.window?.frame {
            speech.open(CGSize(width: Speech.width(line), height: Speech.height), from: icon) { landing, motion in
                Speech(line: line, landing: landing, motion: motion)
            }
            speech.ignoreMouse()
        }
        spoken = .scheduledTimer(withTimeInterval: card.isOpen ? 1.6 : 4, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.kitchen.line = nil
                self?.speech.close()
            }
        }
    }

    private var burntToday: Int {
        saved.string(forKey: "burntOn") == today ? saved.integer(forKey: "burnt") : 0
    }
    private var today: String { Date().formatted(.iso8601.year().month().day()) }

    private func burn() {
        saved.set(burntToday + 1, forKey: "burnt")
        saved.set(today, forKey: "burntOn")
        speech.close()
        shut()
        if isHere { Alarm.chirp() }
    }

    private func poke() {
        let fried = pan.fried
        if !fried { say("Ow.") }
        kitchen.pokes += 1
        act(.poke)
        tick()
    }

    // MARK: Chats and tabs

    private var spotState: Spots.State {
        saved.bool(forKey: "spotsOff") ? .off : Spots.allowed ? .on : .waiting
    }

    private func pressSpots() {
        switch spotState {
        case .on:
            saved.set(true, forKey: "spotsOff")
            say("Chats look alike now.")
        case .waiting:
            // Out of the way of the question.
            shut()
            isWaiting = true
            asking = Self.now
            isShown = false
            Spots.ask()
        case .off:
            saved.set(false, forKey: "spotsOff")
            isWaiting = true
        }
        tick()
    }

    private func skipSpots() {
        saved.set(true, forKey: "spotsOff")
        isWaiting = false
        say("Fine. I’ll guess.")
        tick()
    }

    /// Nobody takes longer than this to find a switch, and it must not hang around.
    private var isAsking: Bool { isWaiting && Self.now - asking < 180 }

    /// Points at the thing to press, for as long as it is in front.
    private func coach() {
        guard isAsking else { return guide.close() }
        let front = NSWorkspace.shared.frontmostApplication
        // The password window is not an app of its own.
        let isThere = front?.bundleIdentifier == Guide.settings || front?.activationPolicy != .regular
        if let dialog = Senses.frame(of: Guide.dialog) {
            isShown = true
            guide.show(.question, beside: dialog)
        } else if isThere, let settings = Senses.frame(of: Guide.settings) {
            isShown = true
            guide.show(.list, beside: settings)
        } else {
            guide.close()
            // macOS does not always ask twice, so go straight to the switch.
            if !isShown, Self.now - asking > 2 {
                isShown = true
                Spots.openSettings()
            }
        }
    }

    // MARK: The menu bar

    /// Opens or closes the card, or opens a window when it is burning.
    @objc private func press() {
        if pan.fried { return poke() }
        // The same click may already have closed it from outside.
        if card.isOpen || Self.now - closed < 0.3 { return shut() }
        open(byHand: true)
    }

    private func open(byHand: Bool) {
        guard !card.isOpen, !pan.fried, let icon = item.button?.window?.frame else { return }
        opened = Self.now
        speech.close()
        kitchen.line = nil
        card.open(Card.size, from: icon) { landing, motion in
            Card(
                kitchen: kitchen, landing: landing, motion: motion, onPoke: { [weak self] in self?.poke() },
                onSpots: { [weak self] in self?.pressSpots() }, onSkip: { [weak self] in self?.skipSpots() },
                onShare: { [weak self] in self?.pressShare() },
                onQuit: { NSApp.terminate(nil) })
        }
        guard card.isOpen else { return }
        saved.set(true, forKey: "met")
        // Never while they are typing somewhere else.
        if byHand { card.takeKeys { [weak self] in self?.shut() } }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        watchers = [
            NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
                // Not the click that opened it.
                MainActor.assumeIsolated { if let self, Self.now - self.opened > 0.2 { self.shut() } }
            },
            NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
                MainActor.assumeIsolated { if let self, self.card.missed(event), event.window !== self.item.button?.window { self.shut() } }
                return event
            },
        ].compactMap { $0 }
        tick()
    }

    private func shut() {
        guard card.isOpen else { return }
        closed = Self.now
        watchers.forEach(NSEvent.removeMonitor)
        watchers = []
        // The icon returns as the egg lands back in the menu bar.
        card.close { [weak self] in self?.draw() }
    }

    private func layOut() {
        // Remembers its place if it is moved with ⌘-drag.
        item.autosaveName = "egg"
        item.button?.target = self
        item.button?.action = #selector(press)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }
}

/// Three quiet smoke-alarm chirps, made on the spot.
@MainActor
private enum Alarm {
    private static let sound: NSSound? = {
        let rate = 22_050
        let samples = (0..<rate * 6 / 10).map { i -> UInt8 in
            let t = Double(i) / Double(rate)
            let on = t.truncatingRemainder(dividingBy: 0.22) < 0.12
            return on ? (Int(t * 6200) % 2 == 0 ? 134 : 122) : 128
        }
        func bytes(_ value: Int, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(value >> ($0 * 8) & 255) } }
        let format = bytes(16, 4) + bytes(1, 2) + bytes(1, 2) + bytes(rate, 4) + bytes(rate, 4) + bytes(1, 2) + bytes(8, 2)
        let head = Array("RIFF".utf8) + bytes(36 + samples.count, 4) + Array("WAVEfmt ".utf8)
        return NSSound(data: Data(head + format + Array("data".utf8) + bytes(samples.count, 4) + samples))
    }()

    static func chirp() { sound?.play() }
}
