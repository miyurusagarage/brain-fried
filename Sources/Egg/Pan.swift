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
    /// A switch this long after the last touch was made by an agent, not by hand.
    private static let byHand = 10.0
    /// Heat per hop, by how many different places were used in the last two minutes.
    /// Bouncing between two is one job. Five is a stir-fry.
    private static let hopHeat = [0.0, 0, 2, 6, 9, 12]

    private(set) var heat = 0.0
    private(set) var fried = false
    private(set) var place: Place?
    private(set) var arrived: Double
    /// How long the place before this one lasted.
    private(set) var lasted = 0.0
    private(set) var agents = 0
    private(set) var idle = 0.0
    /// When hands were last caught moving while fried.
    private(set) var caught = -Double.infinity
    private var seen: [Place: Double] = [:]
    /// The agent last talked to in each window, and the tab last seen in it.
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
    /// Places used in the last two minutes.
    var inPlay: Int { Set(seen.keys).union([place].compactMap { $0 }).count }
    func jumps(at now: Double) -> Int { hopTimes.count { now - $0 < Self.recent } }

    var stage: Stage {
        if fried { return .fried }
        return heat >= 75 ? .crispy : heat >= 50 ? .sizzling : heat >= 25 ? .warm : .fresh
    }

    /// How thick the smoke on the screen is, from 0 to 1.
    var haze: Double { fried ? 1 : max(0, (heat - 75) / 25) * 0.4 }

    /// Each working agent past the first makes every hop hotter, up to double.
    private var burner: Double { 1 + 0.2 * Double(min(5, max(0, agents - 1))) }

    /// With more than three agents working the pan never goes cold.
    private var floor: Double { Double(min(60, max(0, agents - 3) * 12)) }

    /// Nothing will change until the next hop, so there is nothing to keep checking.
    var isCalm: Bool { !fried && heat == floor }

    mutating func hop(to next: Place, idle: Double = 0, at now: Double) {
        var next = next
        if next.agent == 0 { next.agent = threads[next.window] ?? 0 }
        if next.window == 0 { next.tab = 0 }
        if next.tab == 0 { next.tab = tabs[next.window] ?? 0 } else { tabs[next.window] = next.tab }
        guard next != place else { return }
        guard let last = place, !next.refines(last) else {
            if let place { seen[place] = nil } else { arrived = now }
            return place = next
        }
        (place, lasted, arrived) = (next, now - arrived, now)
        guard idle < Self.byHand else { return }
        forget(before: now)
        seen[last] = now
        seen[next] = now
        if fried { return }
        hopTimes.append(now)
        // A glance costs more than leaving something you stuck with. Another window of the
        // same app costs less than another app, and another tab less still.
        let pace = lasted < 10 ? 1.3 : lasted < 60 ? 1 : 0.6
        let near = last.app != next.app || last.agent != next.agent ? 1 : last.window != next.window ? 0.5 : 0.35
        cook(Self.hopHeat[min(inPlay, Self.hopHeat.count - 1)] * burner * pace * near)
    }

    /// You just gave this agent something to do. Another one is another place to be.
    mutating func feed(_ agent: Int32, at now: Double) {
        guard var place, place.window != 0 else { return }
        threads[place.window] = agent
        place.agent = agent
        hop(to: place, at: now)
    }

    mutating func tick(idle: Double, agents: Int, at now: Double) {
        let seconds = max(0, now - self.now)
        let before = self.idle
        (self.now, self.idle, self.agents) = (now, idle, agents)
        if fried {
            if idle >= Self.handsOff {
                let (place, threads, tabs) = (place, threads, tabs)
                self = Pan(at: now)
                (self.place, self.threads, self.tabs, self.idle, self.agents) = (place, threads, tabs, idle, agents)
            } else if before >= 3, idle < before {
                caught = now
            }
            return
        }
        forget(before: now)
        // Staying put cools it, and staying longer cools it faster.
        let cooling = idle >= Self.away ? 1.2 : now - arrived >= 60 ? 0.6 : 0.35
        heat = heat > floor ? max(floor, heat - cooling * seconds) : min(floor, heat + 0.5 * seconds)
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
        seen = seen.filter { now - $0.value < Self.recent }
        hopTimes.removeAll { now - $0 >= Self.hopMemory }
    }
}
