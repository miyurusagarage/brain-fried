import Foundation
import Testing

@testable import Egg

private let key = String(repeating: "k", count: 43)

/// Works in a place for a while, and tells the egg about it.
private func work(_ egg: inout SharedEgg, on computer: String, in place: Place, number: Int, at now: Double) {
    egg.take(Message(number: number, idle: 0, step: .look(at: place, keys: 0)), from: computer, at: now)
    egg.take(Message(number: number + 1, idle: 0, step: .look(at: place, keys: 9)), from: computer, at: now + 1)
}

@Test func twoComputersHeatOneEgg() {
    var egg = SharedEgg(at: 0)
    egg.join("mac", kind: "Mac", at: 0)
    egg.join("pc", kind: "PC", at: 0)
    // Three things on each, and never more than three on one.
    for i in 0..<60 {
        let place = Place(app: "App", window: i % 6 + 1)
        work(&egg, on: i % 2 == 0 ? "mac" : "pc", in: Place(app: "App \(i % 6)", window: place.window), number: i * 2 + 1, at: Double(i) * 20)
        if egg.pan.fried { break }
    }
    #expect(egg.pan.fried)
    #expect(egg.update(for: "mac", at: 1200).pan.fried && egg.update(for: "pc", at: 1200).pan.fried)
}

@Test func typingOnTheOtherComputerIsNotABreak() {
    var egg = SharedEgg(at: 0)
    egg.join("mac", kind: "Mac", at: 0)
    egg.join("pc", kind: "PC", at: 0)
    egg.take(Message(number: 1, idle: 0, egg: Pan(at: 0, heat: 80)), from: "mac", at: 0)
    var alone = egg
    for second in 1...90 { egg.take(Message(number: second, idle: 0), from: "pc", at: Double(second)) }
    alone.take(Message(number: 2, idle: 90), from: "mac", at: 90)
    #expect(egg.pan.heat > 65)
    #expect(alone.pan.heat < egg.pan.heat - 20)
    // The Mac knows it too, so it does not cool its own copy.
    #expect(egg.update(for: "mac", at: 90).others == [.init(kind: "PC", touched: 90)])
}

@Test func handsOffMeansEveryHand() {
    var egg = SharedEgg(at: 0)
    egg.join("mac", kind: "Mac", at: 0)
    egg.join("pc", kind: "PC", at: 0)
    for i in 1...20 where !egg.pan.fried { egg.take(Message(number: i, idle: 0, step: .poke), from: "mac", at: 1) }
    #expect(egg.pan.fried)
    egg.take(Message(number: 1, idle: 0), from: "pc", at: 25)
    egg.take(Message(number: 30, idle: 34), from: "mac", at: 35)
    #expect(egg.pan.fried)
    egg.take(Message(number: 31, idle: 55), from: "mac", at: 56)
    #expect(!egg.pan.fried && egg.pan.heat == 0)
}

@Test func theHotterEggStays() {
    var egg = SharedEgg(at: 1000)
    egg.join("mac", kind: "Mac", at: 1000)
    egg.take(Message(number: 1, egg: Pan(at: 5, heat: 60)), from: "mac", at: 1000)
    #expect(egg.pan.heat == 60 && egg.pan.now == 1000)
    egg.join("pc", kind: "PC", at: 1000)
    for heat in [0, .nan, .infinity, 1e9] { egg.take(Message(number: 1, egg: Pan(at: 5, heat: heat)), from: "pc", at: 1000) }
    #expect(egg.pan.heat == 60)
}

@Test func strangersAndNonsenseDoNothing() {
    var egg = SharedEgg(at: 0)
    egg.take(Message(number: 1, idle: 0, step: .poke), from: "stranger", at: 1)
    #expect(egg.pan.heat == 0)
    egg.join("mac", kind: "Mac", at: 1)
    for idle in [Double.nan, -.infinity, .infinity, -5] { egg.take(Message(number: 1, idle: idle), from: "mac", at: 2) }
    egg.take(Message(number: 2, step: .look(at: Place(app: String(repeating: "x", count: 5000)), keys: 5)), from: "mac", at: 2)
    egg.take(Message(number: 3, step: .look(at: Place(app: "x"), keys: .max)), from: "mac", at: 2)
    #expect(egg.pan.place == nil && egg.pan.idle.isFinite && egg.pan.now == 2)
}

@Test func anUpdateSurvivesTheTripAndTheOtherClock() throws {
    var egg = SharedEgg(at: 1_700_000_000)
    egg.join("mac", kind: "Mac", at: 1_700_000_000)
    work(&egg, on: "mac", in: Place(app: "A", window: 1, agent: -4), number: 1, at: 1_700_000_005)
    let text = try #require(Wire.write(egg.update(for: "mac", at: 1_700_000_010)))
    let update = try #require(Wire.read(text) as Update?).shifted(to: 50)
    #expect(update.now == 50 && update.heard == 2)
    #expect(update.pan.arrived == 46 && update.pan.places(at: 50) == 1 && update.pan.agents == 1)
    #expect(update.pan.caught == -.infinity)
}

@Test func onlyARealInviteIsAnInvite() throws {
    let invite = try #require(Invite(URL(string: "brainfried://egg.example.com/#\(key)")!))
    #expect(invite.address.absoluteString == "wss://egg.example.com/v1/egg")
    #expect(Invite(URL(string: "brainfried://localhost:8791/#\(key)")!)?.address.absoluteString == "ws://localhost:8791/v1/egg")
    for bad in ["https://egg.example.com/#\(key)", "brainfried://egg.example.com/", "brainfried://egg.example.com/#short", "brainfried:///#\(key)"] {
        #expect(Invite(URL(string: bad)!) == nil)
    }
}

@Test func theServiceLearnsNoNames() throws {
    let invite = try #require(Invite(URL(string: "brainfried://egg.example.com/#\(key)")!))
    let step = Step.look(at: Place(app: "Secret Project", window: 71, tab: 5, agent: -9), keys: 4)
    guard case let .look(mac, keys) = invite.hide(step, on: "mac"), case let .look(pc, _) = invite.hide(step, on: "pc") else { return #expect(Bool(false)) }
    let sent = try #require(Wire.write(Message(number: 1, step: invite.hide(step, on: "mac"))))
    #expect(!sent.contains("Secret") && !invite.password.contains(key) && keys == 4)
    // The same app everywhere, but not the same window. And a chat stays a chat.
    #expect(mac.app == pc.app && mac.window != pc.window && mac.agent < 0)
    #expect(invite.hide(step, on: "mac") == invite.hide(step, on: "mac"))
    #expect(invite.hide(.look(at: Place(app: "A"), keys: 0), on: "mac") == .look(at: Place(app: hidden(invite, "A")), keys: 0))
}

private func hidden(_ invite: Invite, _ app: String) -> String {
    guard case let .look(place, _) = invite.hide(.look(at: Place(app: app), keys: 0), on: "pc") else { return "" }
    return place.app
}

@Test func aWeekOfWindowsDoesNotPileUp() throws {
    var pan = Pan(at: 0)
    for i in 1...5000 { pan.look(at: Place(app: "A", window: i, tab: i, agent: 7), at: Double(i)) }
    #expect(try #require(Wire.write(pan)).utf8.count < 10_000)
}

/// Two computers and a real service: EGG_INVITE=brainfried://localhost:8791/#key swift test
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["EGG_INVITE"] != nil), .timeLimit(.minutes(1)))
func twoComputersMeetAtTheService() async throws {
    let invite = try #require(ProcessInfo.processInfo.environment["EGG_INVITE"].flatMap(URL.init).flatMap(Invite.init))
    func now() -> Double { ProcessInfo.processInfo.systemUptime }
    @MainActor final class Computer {
        let link: Link
        let suite = "egg-test-\(UUID().uuidString)"
        var pan: Pan
        var others = 0
        init(heat: Double) {
            link = Link(saved: UserDefaults(suiteName: suite)!)
            pan = Pan(at: ProcessInfo.processInfo.systemUptime, heat: heat)
            link.egg = { [unowned self] in pan }
            link.onUpdate = { [unowned self] update, unheard in
                (pan, others) = (update.pan, update.others.count)
                for step in unheard { pan.take(step, at: ProcessInfo.processInfo.systemUptime) }
            }
        }
        func act(_ step: Step) {
            let hidden = link.hide(step)
            link.send(hidden, idle: 0)
            pan.take(hidden, at: ProcessInfo.processInfo.systemUptime)
        }
    }
    func until(_ what: String, _ done: () -> Bool) async throws {
        let end = now() + 8
        while !done(), now() < end { try await Task.sleep(for: .milliseconds(20)) }
        #expect(done(), "\(what)")
    }
    let (a, b) = (Computer(heat: 40), Computer(heat: 0))
    defer { for computer in [a, b] { UserDefaults.standard.removePersistentDomain(forName: computer.suite) } }
    a.link.join(invite)
    try await until("the first one is on") { a.link.state == .on }
    b.link.join(invite)
    try await until("the second one finds the first one's egg") { b.link.state == .on && b.others == 1 && a.others == 1 && b.pan.heat > 38 }
    #expect(a.pan.heat > 38)
    b.act(.poke)
    try await until("a poke on one heats both") { a.pan.heat > 50 && abs(a.pan.heat - b.pan.heat) < 1 }
    for _ in 0..<5 { a.act(.poke) }
    try await until("it burns on both") { a.pan.fried && b.pan.fried }
    let start = now()
    b.act(.poke)
    #expect(!b.pan.fried)
    try await until("a click on one clears both") { !a.pan.fried }
    print("the other computer heard after \(Int((now() - start) * 1000)) ms")
    b.link.turn(on: false)
    try await until("leaving is noticed") { a.others == 0 }
}
