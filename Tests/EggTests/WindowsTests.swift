import Foundation
import Testing

@testable import Egg

/// The Windows app has its own copy of the rules. This records what ours do, and
/// `dotnet run --project Windows/Tests` checks that the copy does exactly the same.
/// After changing a rule here: `RECORD=1 swift test`, then change Pan.cs until it passes.
private struct Recording: Codable, Equatable {
    struct Move: Codable, Equatable {
        var at: Double
        var idle: Double
        var keys: Int
        var step: Step?
        /// Heat, fried, hops, in play, agents, places, jumps, how long the last desk lasted.
        var egg: [Double]
        var pattern: [String]
    }

    var key: String
    var computer: String
    var password: String
    var hidden: [Step]
    var moves: [Move]
}

private func record() throws -> Recording {
    let key = "Brain-Fried_Brain-Fried_Brain-Fried_Brain-F"
    let invite = try #require(Invite(URL(string: "brainfried://egg.example.com/#\(key)")!))
    // The same numbers every time.
    var seed: UInt64 = 42
    func pick(_ below: Int) -> Int {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((seed >> 33) % UInt64(below))
    }
    var (pan, trace, now, moves, idle) = (Pan(at: 0), Trace(at: 0), 0.0, [Recording.Move](), 0.0)
    var place = Place(app: "Word", window: 1)
    for turn in 0..<900 {
        // Calm for a while, then all over the place, then away.
        let mood = turn / 60 % 3
        now += mood == 2 && pick(6) == 0 ? 40 : Double(pick(24) + 1) / 4
        idle = mood == 2 || pick(5) == 0 ? idle + 11 : 0
        pan.tick(idle: idle, at: now)
        if pick(mood == 1 ? 3 : 20) == 0 {
            let app = pick(5)
            place = Place(app: ["Word", "Slack", "Chrome", "Claude", "Terminal"][app], window: pick(6) == 0 ? 0 : app * 2 + pick(2) + 1)
            if app == 2 { place.tab = pick(4) }
            if app == 3 { place.agent = -Int32(pick(5)) }
        }
        let keys = idle > 0 ? 0 : [0, 1, 3, 4, 12][pick(5)]
        let step: Step? = pick(80) == 0 ? .poke : place.app == "Terminal" && keys > 4 ? .talk(to: Int32(700 + pick(4)), at: place) : idle > 0 ? nil : .look(at: place, keys: keys)
        if let step { pan.take(step, at: now) }
        trace.add(idle < 60 ? pan.place : nil, Hands(keys: keys, scrolls: pick(40)), at: now)
        let pattern = trace.pattern(pan, at: now)
        moves.append(.init(
            at: now, idle: idle, keys: keys, step: step,
            egg: [(pan.heat * 1e6).rounded() / 1e6, pan.fried ? 1 : 0, Double(pan.hops), Double(pan.inPlay), Double(pan.agents), Double(pan.places(at: now)), Double(pan.jumps(at: now)), pan.lasted],
            pattern: [pattern.name, pattern.detail]))
    }
    let hidden = moves.prefix(120).compactMap(\.step).map { invite.hide($0, on: "a computer") }
    return Recording(key: key, computer: "a computer", password: invite.password, hidden: hidden, moves: moves)
}

@Test func theRecordingForWindowsIsUpToDate() throws {
    let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Windows/Tests/rules.json").standardized
    let now = try record()
    if ProcessInfo.processInfo.environment["RECORD"] != nil {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(now).write(to: file)
    }
    let then = try JSONDecoder().decode(Recording.self, from: Data(contentsOf: file))
    #expect(then == now, "The rules changed. Run RECORD=1 swift test, then make Windows/Pan.cs match.")
    // Worth nothing if it never gets hot.
    #expect(now.moves.contains { $0.egg[1] == 1 } && Set(now.moves.map(\.pattern[0])).count >= 6)
}
