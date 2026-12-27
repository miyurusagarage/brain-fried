import Foundation

/// How the egg cooks. Every rule lives here, with no windows and no clock of its own.
struct Pan: Codable, Sendable {
    enum Stage: Int, Comparable {
        case fresh, warm, sizzling, crispy, fried
        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
    }

    static let handsOff = 30.0
    private static let recent = 120.0
    /// How long something stays on your mind after you worked on it.
    private static let memory = 420.0
    private static let hopMemory = 600.0
    /// Staying this long is focus.
    private static let focus = 120.0
    /// Still hands for less than this are reading an answer.
    private static let away = 45.0
    /// Keys in one place before it counts as working there. A shortcut isn't work. "yes" is.
    private static let working = 4
    /// Heat per hop, by how many other things were worked on since this one. Going back and
    /// forth between two is one job, however often. Coming back after four others is a stir-fry.
    private static let hopHeat = [0.0, 0, 9, 17, 23]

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
    private(set) var now: Double

    init(at now: Double, heat: Double = 0) {
        self.now = now
        self.heat = heat
        arrived = now
    }

    var hops: Int { hopTimes.count }
    /// Places still on their mind.
    var inPlay: Int { worked.count }
    /// Places worked in in the last two minutes.
    func places(at now: Double) -> Int { worked.count { now - $0.value < Self.recent } }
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
            // Windows close without a word, so now and then only the ones on their mind stay.
            if threads.count + tabs.count > 100 {
                let open = Set(worked.keys.map(\.window) + [next.window])
                threads = threads.filter { open.contains($0.key) }
                tabs = tabs.filter { open.contains($0.key) }
            }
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
        let since = worked[place] ?? -.infinity
        let others = worked.count { $0.key != place && $0.value > since }
        worked[place] = now
        if place.agent != 0 { talked[place.agent] = now }
        guard place != desk else { return }
        guard let last = desk else { return (desk, arrived) = (place, now) }
        (desk, lasted, arrived) = (place, now - arrived, now)
        if fried { return }
        hopTimes.append(now)
        // A glance costs more than leaving something you stuck with. Another window of the
        // same app costs less than another app, and another tab less still.
        let pace = lasted < 10 ? 1.3 : lasted < Self.focus ? 1 : 0.8
        let near = last.app != place.app || last.agent != place.agent ? 1 : last.window != place.window ? 0.5 : 0.35
        cook(Self.hopHeat[min(others, Self.hopHeat.count - 1)] * pace * near)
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
        let cooling = idle >= Self.away ? 1.2 : now - arrived >= Self.focus ? 0.5 : 0.12
        heat = max(0, heat - cooling * seconds)
    }

    /// Poking the egg heats it. Poking a burnt one opens a window.
    mutating func poke() {
        if fried { (fried, heat) = (false, 55) } else { cook(12) }
    }

    mutating func take(_ step: Step, at now: Double) {
        switch step {
        case let .look(place, keys): look(at: place, keys: keys, at: now)
        case let .talk(agent, place):
            look(at: place, at: now)
            talk(to: agent, at: now)
        case .poke: poke()
        }
    }

    /// Moves every time in it to another computer's clock.
    mutating func shift(by seconds: Double) {
        now += seconds
        arrived += seconds
        caught += seconds
        worked = worked.mapValues { $0 + seconds }
        talked = talked.mapValues { $0 + seconds }
        hopTimes = hopTimes.map { $0 + seconds }
    }

    private mutating func cook(_ amount: Double) {
        heat = min(100, heat + amount)
        fried = heat >= 100
    }

    private mutating func forget(before now: Double) {
        worked = worked.filter { now - $0.value < Self.memory }
        talked = talked.filter { now - $0.value < Self.hopMemory }
        hopTimes.removeAll { now - $0 >= Self.hopMemory }
    }
}
