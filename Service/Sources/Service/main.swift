import Crypto
import Foundation
import HTTPTypes
import Hummingbird
import HummingbirdWebSocket

// One egg per key, for computers that share it. Nothing is written to disk or to the log.
//
// EGG_KEYS   SHA-256 of each password that may connect, in hex, separated by commas. ./invite.sh makes one.
// PORT       8080 if not set

let environment = ProcessInfo.processInfo.environment
let allowed = Set((environment["EGG_KEYS"] ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
let rooms = Rooms()

/// The time of day, because the other clock stands still while the computer it runs on sleeps.
func clock() -> Double { Date().timeIntervalSince1970 }

/// Which egg a request is for, or nothing if its key isn't known.
func egg(for request: HTTPFields) -> String? {
    guard let header = request[.authorization], header.hasPrefix("Bearer ") else { return nil }
    let digest = SHA256.hash(data: Data(header.dropFirst(7).utf8)).map { String(format: "%02x", $0) }.joined()
    return allowed.contains(digest) ? digest : nil
}

let web = Router()
web.get("healthz") { _, _ in "ok" }

let sockets = Router(context: BasicWebSocketRequestContext.self)
sockets.ws("v1/egg") { request, _ in
    egg(for: request.headers) != nil ? .upgrade() : .dontUpgrade
} onUpgrade: { inbound, outbound, context in
    let headers = context.request.headers
    guard let egg = egg(for: headers), let id = headers[.computer], (8...64).contains(id.utf8.count) else { return }
    guard let (room, seat, updates) = await rooms.join(egg, computer: id, kind: headers[.kind] == "PC" ? "PC" : "Mac") else { return }
    await withTaskGroup(of: Void.self) { group in
        group.addTask {
            for await update in updates { guard (try? await outbound.write(.text(update))) != nil else { return } }
        }
        group.addTask {
            var (second, count) = (0, 0)
            do {
                for try await message in inbound.messages(maxSize: 65536) {
                    // Hands are slow. Anything faster than this isn't hands.
                    let now = Int(clock())
                    (second, count) = now == second ? (second, count + 1) : (now, 1)
                    guard count <= 40, case let .text(text) = message, let message: Message = Wire.read(text) else { return }
                    await room.take(message, from: id)
                }
            } catch {}
        }
        await group.next()
        group.cancelAll()
    }
    await room.leave(seat)
}

let app = Application(
    router: web,
    server: .http1WebSocketUpgrade(webSocketRouter: sockets, configuration: .init(maxFrameSize: 65536, autoPing: .enabled(timePeriod: .seconds(30)))),
    configuration: .init(address: .hostname("0.0.0.0", port: environment["PORT"].flatMap(Int.init) ?? 8080), serverName: nil))
print("Serving \(allowed.count) egg\(allowed.count == 1 ? "" : "s")")
try await app.runService()

extension HTTPField.Name {
    static let computer = Self("Egg-Computer")!
    static let kind = Self("Egg-Kind")!
}

/// Every egg someone has shared since the service started.
actor Rooms {
    private var rooms: [String: Room] = [:]

    func join(_ egg: String, computer: String, kind: String) async -> (Room, UUID, AsyncStream<String>)? {
        let room = rooms[egg] ?? Room()
        rooms[egg] = room
        guard let (seat, updates) = await room.join(computer, kind: kind) else { return nil }
        return (room, seat, updates)
    }
}

/// The computers that share one egg, and the egg.
actor Room {
    private var egg = SharedEgg(at: clock())
    private var seats: [UUID: (computer: String, updates: AsyncStream<String>.Continuation)] = [:]

    func join(_ computer: String, kind: String) -> (UUID, AsyncStream<String>)? {
        guard seats.count < 8 else { return nil }
        // Only the newest is worth sending to someone who fell behind.
        let (updates, continuation) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(1))
        let seat = UUID()
        // A computer that comes back before the service noticed it left takes its place.
        for (old, there) in seats where there.computer == computer {
            there.updates.finish()
            seats[old] = nil
        }
        seats[seat] = (computer, continuation)
        egg.join(computer, kind: kind, at: clock())
        tell()
        return (seat, updates)
    }

    func take(_ message: Message, from computer: String) {
        egg.take(message, from: computer, at: clock())
        tell()
    }

    func leave(_ seat: UUID) {
        guard let there = seats.removeValue(forKey: seat) else { return }
        there.updates.finish()
        egg.leave(there.computer)
        tell()
    }

    private func tell() {
        for seat in seats.values {
            if let text = Wire.write(egg.update(for: seat.computer, at: clock())) { seat.updates.yield(text) }
        }
    }
}
