import Foundation

/// Something a person did.
enum Step: Codable, Equatable, Sendable {
    case look(at: Place, keys: Int)
    case talk(to: Int32, at: Place)
    case poke
}

/// What a computer tells the service.
struct Message: Codable, Sendable {
    /// Counts up, so a computer can tell when an answer is older than what it just did.
    var number: Int
    /// Seconds since its keyboard or mouse was touched, if that was just now.
    var idle: Double?
    var step: Step?
    /// Its own egg, when it joins. The hotter one is the one that stays.
    var egg: Pan?
}

/// What the service tells every computer.
struct Update: Codable, Sendable {
    struct Other: Codable, Equatable, Sendable {
        /// "Mac" or "PC".
        var kind: String
        /// When its keyboard or mouse was last touched.
        var touched: Double
    }

    var pan: Pan
    /// The time on the service's clock, which every other time here is on too.
    var now: Double
    /// The last message heard from the computer this is for.
    var heard: Int
    var others: [Other]

    /// The same, on this computer's clock.
    func shifted(to clock: Double) -> Update {
        var update = self
        update.now = clock
        update.pan.shift(by: clock - now)
        update.others = others.map { Other(kind: $0.kind, touched: $0.touched + clock - now) }
        return update
    }
}

/// One egg for all of a person's computers. It lives in the service, which has no rules of its
/// own: this and `Pan` are the same files the app is built from.
struct SharedEgg: Sendable {
    private struct Computer {
        var kind: String
        var touched = -Double.infinity
        var heard = 0
    }

    private(set) var pan: Pan
    private var computers: [String: Computer] = [:]
    private var touched: Double

    init(at now: Double) {
        pan = Pan(at: now)
        touched = now
    }

    mutating func join(_ id: String, kind: String, at now: Double) {
        catchUp(to: now)
        computers[id] = Computer(kind: kind)
    }

    mutating func leave(_ id: String) { computers[id] = nil }

    mutating func take(_ message: Message, from id: String, at now: Double) {
        guard computers[id] != nil else { return }
        catchUp(to: now)
        computers[id]?.heard = message.number
        if var egg = message.egg, egg.heat > pan.heat, egg.heat <= 100 {
            egg.shift(by: now - egg.now)
            pan = egg
        }
        if let idle = message.idle, idle.isFinite {
            let at = now - max(0, idle)
            computers[id]?.touched = at
            touched = max(touched, at)
            pan.tick(idle: now - touched, at: now)
        }
        if let step = message.step, step.isSane { pan.take(step, at: now) }
    }

    func update(for id: String, at now: Double) -> Update {
        Update(
            pan: pan, now: now, heard: computers[id]?.heard ?? 0,
            others: computers.filter { $0.key != id }.map { .init(kind: $0.value.kind, touched: max($0.value.touched, now - 86400)) })
    }

    /// Nobody watches the clock in between, so the seconds since the last message happen now.
    private mutating func catchUp(to now: Double) {
        var time = max(pan.now, now - 600)
        while time < now {
            time = min(now, time + 1)
            pan.tick(idle: max(0, time - touched), at: time)
        }
    }
}

extension Step {
    /// Nothing a computer sends may fill up the service.
    fileprivate var isSane: Bool {
        switch self {
        case let .look(place, keys): place.app.utf8.count <= 64 && (0...1000).contains(keys)
        case let .talk(_, place): place.app.utf8.count <= 64
        case .poke: true
        }
    }
}

/// How both sides write things down.
enum Wire {
    static func write(_ value: some Encodable) -> String? {
        let encoder = JSONEncoder()
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) }
    }

    static func read<Value: Decodable>(_ text: String) -> Value? {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return try? decoder.decode(Value.self, from: Data(text.utf8))
    }
}
