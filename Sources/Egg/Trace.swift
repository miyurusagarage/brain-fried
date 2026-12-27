import Foundation

/// Where attention is: an app, a window in it, and the tab or agent in use there.
struct Place: Hashable, Codable, Sendable {
    var app: String
    var window = 0
    var tab = 0
    /// Its process, or below zero, a chat with one.
    var agent: Int32 = 0

    /// The same place, now known in more detail.
    func refines(_ other: Place) -> Bool {
        app == other.app
            && (other.window == 0
                || (window == other.window && [0, tab].contains(other.tab) && [0, agent].contains(other.agent)))
    }
}

/// How much the hands did. Amounts only: there is no way to tell which keys.
struct Hands: Equatable {
    var keys = 0
    var clicks = 0
    var scrolls = 0

    /// From 0 to 1. Typing counts for most, because it is making something.
    var effort: Double {
        min(1, max(Double(keys) / 30, min(0.55, Double(clicks) / 10), min(0.45, Double(scrolls) / 300))).squareRoot()
    }

    /// Whether this could have been going to another chat: a click or a shortcut. A lot of
    /// typing is a message, and a chat often gets its name right after the first one.
    var couldSwitch: Bool { clicks > 0 || (1..<5).contains(keys) }

    static func + (a: Hands, b: Hands) -> Hands {
        Hands(keys: a.keys + b.keys, clicks: a.clicks + b.clicks, scrolls: a.scrolls + b.scrolls)
    }
}

/// The last ten minutes of attention, ten seconds at a time.
struct Trace {
    static let length = 10.0
    static let count = 60
    private static let recent = 12

    struct Slice: Identifiable {
        let id: Int
        var places: [Place] = []
        var hands = Hands()
        var place: Place? { places.last }
    }

    private(set) var slices: [Slice]

    init(at now: Double) {
        let id = Int(now / Self.length)
        slices = (0..<Self.count).map { Slice(id: id - Self.count + 1 + $0) }
    }

    /// `place` is empty while nobody is there.
    mutating func add(_ place: Place?, _ hands: Hands, at now: Double) {
        let id = Int(now / Self.length)
        if let last = slices.last?.id, id > last {
            slices += (max(last + 1, id - Self.count + 1)...id).map { Slice(id: $0) }
            slices.removeFirst(slices.count - Self.count)
        }
        let end = slices.count - 1
        slices[end].hands = slices[end].hands + hands
        guard let place, place != slices[end].place else { return }
        if let last = slices[end].place, place.refines(last) { slices[end].places.removeLast() }
        slices[end].places.append(place)
    }

    /// Apps and the seconds spent in each, longest first.
    var shares: [(app: String, seconds: Double)] {
        Dictionary(grouping: slices.compactMap(\.place), by: \.app)
            .map { ($0.key, Double($0.value.count) * Self.length) }
            .sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
    }

    /// What the last couple of minutes look like, and the number behind it.
    func pattern(_ pan: Pan, at now: Double) -> (name: String, detail: String) {
        let jumps = pan.jumps(at: now)
        let stay = Self.short(now - pan.arrived)
        let jumped = "\(jumps) jump\(jumps == 1 ? "" : "s") in 2 min"
        let last = slices.suffix(Self.recent)
        let typed = last.count { $0.hands.keys >= 5 }
        let scrolled = last.count { $0.hands.scrolls >= 30 }

        if pan.idle >= 60 { return ("Hands off", Self.short(pan.idle)) }
        if pan.agents >= 3 { return ("Talking to \(pan.agents) agents", jumps > 0 ? jumped : "in 10 min") }
        if jumps >= 4 {
            let places = Set(last.flatMap(\.places))
            let apps = Set(places.map(\.app)).sorted()
            if pan.places(at: now) == 2 { return (apps.count == 2 ? "\(apps[0]) ⇄ \(apps[1])" : "Back and forth", jumped) }
            return (apps.count == 1 && places.allSatisfy { $0.tab != 0 } ? "Tab hopping" : "All over the place", jumped)
        }
        if jumps >= 2 { return ("A bit restless", jumped) }
        if jumps == 0, Set(last.flatMap(\.places)).count >= 5 { return ("Just looking around", "free") }
        if typed >= 6 { return ("In the zone", stay) }
        if scrolled >= 6, typed <= 2 { return ("Just scrolling", stay) }
        return ("On one thing", stay)
    }

    static func short(_ seconds: Double) -> String {
        seconds < 60 ? "<1 min" : seconds < 3600 ? "\(Int(seconds / 60)) min" : "\(Int(seconds / 3600)) h"
    }
}
