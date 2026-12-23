import Foundation

/// How the egg cooks. Every rule lives here, with no windows and no clock of its own.
struct Pan {
    enum Stage: Int, Comparable {
        case fresh, warm, sizzling, crispy, fried
        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
    }

    static let handsOff = 30.0
    private static let recent = 120.0
    private static let hopMemory = 600.0
    private static let away = 15.0
    /// Keys in one place before it counts as working there. A shortcut isn't work.
    private static let working = 5
    /// Heat per hop, by how many different places were worked in in the last two minutes.
    /// Bouncing between two is one job. Five is a stir-fry.
    private static let hopHeat = [0.0, 0, 1, 9, 14, 18]

    private(set) var heat = 0.0
    private(set) var fried = false
    /// Where they are looking. Looking is free.
    private(set) var place: Place?
    /// Where they last typed, and since when.
    private(set) var desk: Place?
    private(set) var arrived: Double
    /// How long the desk before this one lasted.
    private(set) var lasted = 0.0
    private(set) var idle = 0.0
    /// When hands were last caught moving while fried.
    private(set) var caught = -Double.infinity
    private var keys = 0
    private var worked: [Place: Double] = [:]
    private var talked: [Int32: Double] = [:]
    /// The agent last seen in each window, and the tab.
    private var threads: [Int: Int32] = [:]
    private var tabs: [Int: Int] = [:]
    private var hopTimes: [Double] = []
    private var now: Double

    init(at now: Double, heat: Double = 0) {
        self.now = now
        self.heat = heat
        arrived = now
    }

    var hops: Int { hopTimes.count }
    /// Places worked in in the last two minutes.
    var inPlay: Int { worked.count }
    /// Agents talked to in the last ten.
    var agents: Int { talked.count }
    func jumps(at now: Double) -> Int { hopTimes.count { now - $0 < Self.recent } }

    var stage: Stage {
        if fried { return .fried }
        return heat >= 75 ? .crispy : heat >= 50 ? .sizzling : heat >= 25 ? .warm : .fresh
    }

    /// How thick the smoke on the screen is, from 0 to 1.
    var haze: Double { fried ? 1 : max(0, (heat - 75) / 25) * 0.4 }

    /// Nothing will change until the next hop, so there is nothing to keep checking.
    var isCalm: Bool { !fried && heat == 0 }

    /// Going somewhere is free. `keys` were typed since the last look, and count only if
    /// they are still in the same place, or it could have been either.
    mutating func look(at next: Place, keys typed: Int = 0, at now: Double) {
        var next = next
        if next.window == 0 { next.tab = 0 } else {
            if next.agent == 0 { next.agent = threads[next.window] ?? 0 } else { threads[next.window] = next.agent }
            if next.tab == 0 { next.tab = tabs[next.window] ?? 0 } else { tabs[next.window] = next.tab }
        }
        if let last = place, next == last || next.refines(last) {
            if next != last {
                if desk == last { desk = next }
                if let time = worked.removeValue(forKey: last) { worked[next] = time }
                place = next
            }
            return type(typed, at: now)
        }
        (place, keys) = (next, 0)
    }

    mutating func type(_ typed: Int, at now: Double) {
        guard typed > 0 else { return }
        keys += typed
        if keys >= Self.working { work(at: now) }
    }

    /// An agent here just got something to do, however little was typed. `agent` is its
    /// process, which only matters when there is no telling the chats apart.
    mutating func talk(to agent: Int32, at now: Double) {
        guard var next = place, next.window != 0 else { return }
        if next.agent >= 0 {
            next.agent = agent
            look(at: next, at: now)
        }
        work(at: now)
    }

    /// Something was done here. If the last thing was done elsewhere, that is a hop.
    private mutating func work(at now: Double) {
        guard let place else { return }
        forget(before: now)
        worked[place] = now
        if place.agent != 0 { talked[place.agent] = now }
        guard place != desk else { return }
        guard let last = desk else { return (desk, arrived) = (place, now) }
        (desk, lasted, arrived) = (place, now - arrived, now)
        if fried { return }
        hopTimes.append(now)
        // A glance costs more than leaving something you stuck with. Another window of the
        // same app costs less than another app, and another tab less still.
        let pace = lasted < 10 ? 1.3 : lasted < 60 ? 1 : 0.6
        let near = last.app != place.app || last.agent != place.agent ? 1 : last.window != place.window ? 0.5 : 0.35
        cook(Self.hopHeat[min(inPlay, Self.hopHeat.count - 1)] * pace * near)
    }

    mutating func tick(idle: Double, at now: Double) {
        let seconds = max(0, now - self.now)
        let before = self.idle
        (self.now, self.idle) = (now, idle)
        if fried {
            if idle >= Self.handsOff {
                let (place, threads, tabs) = (place, threads, tabs)
                self = Pan(at: now)
                (self.place, self.threads, self.tabs, self.idle) = (place, threads, tabs, idle)
            } else if before >= 3, idle < before {
                caught = now
            }
            return
        }
        forget(before: now)
        // Staying put cools it, and staying longer cools it faster.
        let cooling = idle >= Self.away ? 1.2 : now - arrived >= 60 ? 0.6 : 0.25
        heat = max(0, heat - cooling * seconds)
    }

    /// Poking the egg heats it. Poking a burnt one opens a window.
    mutating func poke() {
        if fried { (fried, heat) = (false, 55) } else { cook(12) }
    }

    private mutating func cook(_ amount: Double) {
        heat = min(100, heat + amount)
        fried = heat >= 100
    }

    private mutating func forget(before now: Double) {
        worked = worked.filter { now - $0.value < Self.recent }
        talked = talked.filter { now - $0.value < Self.hopMemory }
        hopTimes.removeAll { now - $0 >= Self.hopMemory }
    }
}
