import AppKit
import CryptoKit

/// A link that lets a computer share an egg: brainfried://egg.example.com/#key
struct Invite: Equatable, Sendable {
    let url: URL
    let host: String
    private let key: SymmetricKey

    init?(_ url: URL) {
        guard url.scheme?.lowercased() == "brainfried", let host = url.host(), !host.isEmpty, let key = url.fragment,
            key.wholeMatch(of: /[A-Za-z0-9_-]{43}/) != nil
        else { return nil }
        (self.url, self.host, self.key) = (url, host, SymmetricKey(data: Data(key.utf8)))
    }

    /// Always encrypted, except to a service on this computer.
    var address: URL {
        var address = URLComponents()
        address.scheme = ["localhost", "127.0.0.1"].contains(host) ? "ws" : "wss"
        (address.host, address.port, address.path) = (host, url.port, "/v1/egg")
        return address.url!
    }

    /// What the service gets to see in place of the key, so it can't undo `hide`.
    var password: String { digest("password").map { String(format: "%02x", $0) }.joined() }

    /// The same step, without a name or number that means anything outside this computer. An
    /// app is called the same on all of them. Its windows, tabs and chats are not.
    func hide(_ step: Step, on computer: String) -> Step {
        func number(_ kind: String, _ value: Int, below limit: UInt64) -> Int {
            guard value != 0 else { return 0 }
            let hidden = digest("\(computer) \(kind) \(value)").prefix(8).reduce(0) { $0 << 8 | UInt64($1) } % (limit - 1) + 1
            return value < 0 ? -Int(hidden) : Int(hidden)
        }
        func agent(_ agent: Int32) -> Int32 { Int32(number("agent", Int(agent), below: 1 << 31)) }
        func place(_ place: Place) -> Place {
            Place(
                app: Data(digest("app " + place.app).prefix(9)).base64EncodedString(), window: number("window", place.window, below: 1 << 53),
                tab: number("tab", place.tab, below: 1 << 53), agent: agent(place.agent))
        }
        return switch step {
        case let .look(at, keys): .look(at: place(at), keys: keys)
        case let .talk(to, at): .talk(to: agent(to), at: place(at))
        case .poke: .poke
        }
    }

    private func digest(_ text: String) -> [UInt8] {
        Array(HMAC<SHA256>.authenticationCode(for: Data(text.utf8), using: key))
    }

    static func == (a: Invite, b: Invite) -> Bool { a.url == b.url }
}

/// Keeps this egg the same as the one in the service. Without the service it is an egg like
/// any other, and it catches up as soon as the service is back.
@MainActor
final class Link {
    enum State { case none, off, lost, on }

    /// Every message gets an answer. Without one for this long, nobody is there.
    private static let patience = 10.0

    /// What the service said, on this computer's clock, and the steps it had not heard of yet.
    var onUpdate: ((Update, [Step]) -> Void)?
    /// The egg to bring along when joining.
    var egg: (() -> Pan)?

    private let saved: UserDefaults
    private let session = URLSession(configuration: .ephemeral)
    private var invite: Invite?
    private var socket: URLSessionWebSocketTask?
    private var isOn = false
    private var retry: Timer?
    private var wait = 1.0
    private var number = 0
    /// The message that brought the egg. Until it is heard, the service knows an older one.
    private var hello = 0
    private var unheard: [(message: Message, at: Double)] = []

    init(saved: UserDefaults = .standard) {
        self.saved = saved
        invite = saved.string(forKey: "invite").flatMap(URL.init).flatMap(Invite.init)
    }

    var state: State { invite == nil ? .none : saved.bool(forKey: "shareOff") ? .off : isOn ? .on : .lost }

    /// Made up, so the service can tell two computers apart but not which they are.
    private var computer: String {
        if let id = saved.string(forKey: "computer") { return id }
        let id = UUID().uuidString
        saved.set(id, forKey: "computer")
        return id
    }

    func join(_ invite: Invite) {
        self.invite = invite
        saved.set(invite.url.absoluteString, forKey: "invite")
        turn(on: true)
    }

    func turn(on: Bool) {
        saved.set(!on, forKey: "shareOff")
        drop()
        wait = 1
        connect()
    }

    /// Names mean nothing to anybody else, and stay as they are when nobody else is told.
    func hide(_ step: Step) -> Step {
        guard let invite, state != .off else { return step }
        return invite.hide(step, on: computer)
    }

    /// Tells the service about something already hidden, or that somebody is still here.
    func send(_ step: Step? = nil, idle: Double) {
        guard socket != nil else { return }
        if let first = unheard.first, Self.now - first.at > Self.patience { return fail() }
        write(Message(number: number + 1, idle: idle, step: step))
    }

    func connect() {
        guard let invite, state != .off, socket == nil else { return }
        retry?.invalidate()
        var request = URLRequest(url: invite.address, timeoutInterval: Self.patience)
        request.setValue("Bearer " + invite.password, forHTTPHeaderField: "Authorization")
        request.setValue(computer, forHTTPHeaderField: "Egg-Computer")
        request.setValue("Mac", forHTTPHeaderField: "Egg-Kind")
        let socket = session.webSocketTask(with: request)
        self.socket = socket
        socket.resume()
        hello = number + 1
        write(Message(number: hello, egg: egg?()))
        Task { [weak self] in
            while case let .string(text)? = try? await socket.receive() {
                guard let self, self.socket === socket else { return }
                self.hear(text)
            }
            if let self, self.socket === socket { self.fail() }
        }
    }

    private func hear(_ text: String) {
        guard let update: Update = Wire.read(text), update.heard >= hello else { return }
        unheard.removeAll { $0.message.number <= update.heard }
        (isOn, wait) = (true, 1)
        onUpdate?(update.shifted(to: Self.now), unheard.compactMap(\.message.step))
    }

    private func write(_ message: Message) {
        number = message.number
        unheard.append((message, Self.now))
        guard let text = Wire.write(message) else { return }
        // A failure shows up when receiving.
        socket?.send(.string(text)) { _ in }
    }

    private func drop() {
        retry?.invalidate()
        socket?.cancel(with: .goingAway, reason: nil)
        (socket, isOn, unheard) = (nil, false, [])
    }

    /// Tries again, less and less often.
    private func fail() {
        drop()
        let retry = Timer(timeInterval: wait, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.connect() } }
        retry.tolerance = wait / 5
        RunLoop.main.add(retry, forMode: .common)
        self.retry = retry
        wait = min(60, wait * 2)
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }
}
