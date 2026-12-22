import Testing

@testable import Egg

/// Works for a while, moving through `apps` every few seconds.
private func work(_ apps: [String], every: Int = 1, seconds: Int, agents: Int = 1) -> (pan: Pan, took: Int) {
    var pan = Pan(at: 0)
    for second in 1...seconds {
        pan.tick(idle: 0, agents: agents, at: Double(second))
        pan.hop(to: Place(app: apps[second / every % apps.count]), at: Double(second))
        if pan.fried { return (pan, second) }
    }
    return (pan, seconds)
}

private var burnt: Pan {
    var pan = Pan(at: 0)
    while !pan.fried { pan.poke() }
    return pan
}

@Test func oneAppStaysFresh() {
    let pan = work(["Editor"], seconds: 1800).pan
    #expect(pan.heat == 0 && pan.isCalm)
}

@Test func bouncingBetweenTwoAppsIsOneJob() {
    #expect(work(["Editor", "Browser"], every: 10, seconds: 1800).pan.stage == .fresh)
}

@Test func fiveAppsFryWithinThreeMinutes() {
    #expect(work(["A", "B", "C", "D", "E"], every: 8, seconds: 180).pan.fried)
}

@Test func agentsSwitchingAppsWhileYouAreAwayIsFree() {
    var pan = Pan(at: 0)
    for second in 1...60 { pan.hop(to: Place(app: "App \(second)"), idle: 20, at: Double(second)) }
    #expect(pan.heat == 0 && pan.hops == 0)
}

@Test func moreAgentsFryFaster() {
    let apps = ["A", "B", "C", "D"]
    #expect(work(apps, every: 10, seconds: 3600, agents: 5).took < work(apps, every: 10, seconds: 3600).took)
}

@Test func onlyMoreThanThreeAgentsKeepThePanWarm() {
    #expect(work(["Editor"], seconds: 600, agents: 3).pan.heat == 0)
    let five = work(["Editor"], seconds: 600, agents: 5).pan
    #expect(five.heat == 24 && five.isCalm)
}

@Test func steppingAwayCoolsFasterThanFocus() {
    var focused = Pan(at: 0, heat: 80), away = focused
    focused.tick(idle: 0, agents: 1, at: 30)
    away.tick(idle: 20, agents: 1, at: 30)
    #expect(away.heat < focused.heat && focused.heat < 80)
}

@Test func onlyHandsOffClearsTheSmoke() {
    var pan = burnt
    pan.tick(idle: 12, agents: 1, at: 12)
    #expect(pan.fried)
    pan.tick(idle: 0, agents: 1, at: 13)
    #expect(pan.fried && pan.caught == 13)
    pan.tick(idle: Pan.handsOff, agents: 1, at: 43)
    #expect(!pan.fried && pan.heat == 0)
}

@Test func pokingABurntEggOpensAWindow() {
    var pan = burnt
    #expect(pan.haze == 1)
    pan.poke()
    #expect(!pan.fried && pan.haze == 0)
}

@Test func findsAgentsByProgram() {
    #expect(Agents.isAgent("/Users/me/Library/Application Support/x/claude.app/Contents/MacOS/claude"))
    #expect(Agents.isAgent("/Users/me/.local/share/claude/versions/2.1.0"))
    #expect(!Agents.isAgent("/Applications/Claude.app/Contents/MacOS/Claude"))
}

@Test func countsWorkingAgentsUntilTheyStop() {
    var agents = Agents()
    #expect(agents.sample([1: 10, 2: 10], at: 0) == 0)
    #expect(agents.sample([1: 11, 2: 10.03], at: 5) == 1)
    #expect(agents.woken == [1])
    #expect(agents.sample([1: 11, 2: 10.06], at: 30) == 1, "still counts while a tool runs")
    #expect(agents.sample([1: 11, 2: 10.09], at: 60) == 0)
}

@Test func talkingToManyAgentsInOneWindowIsJuggling() {
    var pan = Pan(at: 0)
    pan.hop(to: Place(app: "Claude", window: 1), at: 0)
    pan.feed(7, at: 1)
    #expect(pan.hops == 0, "the first agent is where you already are")
    for second in 2...120 where !pan.fried && second % 10 == 0 { pan.feed(Int32(second / 10 % 5 + 1), at: Double(second)) }
    #expect(pan.fried)
}

@Test func comingBackToAnAgentIsOnePlace() {
    var pan = Pan(at: 0)
    pan.hop(to: Place(app: "Claude"), at: 0)
    pan.hop(to: Place(app: "Claude", window: 1), at: 1)
    pan.feed(7, at: 2)
    pan.hop(to: Place(app: "Browser", window: 2), at: 10)
    pan.hop(to: Place(app: "Claude", window: 1), at: 20)
    #expect(pan.inPlay == 2 && pan.hops == 2 && pan.place?.agent == 7)
}

@Test func glancesCostMoreThanLeavingLongWork() {
    func leave(after seconds: Double) -> Double {
        var pan = Pan(at: 0)
        pan.hop(to: Place(app: "A"), at: 0)
        pan.hop(to: Place(app: "B"), at: 100)
        pan.hop(to: Place(app: "C"), at: 100 + seconds)
        return pan.heat
    }
    #expect(leave(after: 3) > leave(after: 30) && leave(after: 30) > leave(after: 90))
}

@Test func stayingPutCoolsFasterOverTime() {
    var pan = Pan(at: 0, heat: 90)
    pan.hop(to: Place(app: "A"), at: 0)
    pan.tick(idle: 0, agents: 0, at: 10)
    let early = 90 - pan.heat
    pan.tick(idle: 0, agents: 0, at: 60)
    let before = pan.heat
    pan.tick(idle: 0, agents: 0, at: 70)
    #expect(before - pan.heat > early)
}

/// Ten seconds in each place, over and over, with the same hands throughout.
private func trace(_ places: [Place], hands: Hands, seconds: Int = 300, every: Int = 10) -> (name: String, detail: String) {
    var (pan, trace) = (Pan(at: 0), Trace(at: 0))
    for second in stride(from: 0, to: seconds, by: 5) {
        let place = places[second / every % places.count]
        if place.agent == 0 { pan.hop(to: place, at: Double(second)) } else {
            pan.hop(to: Place(app: place.app, window: place.window), at: Double(second))
            pan.feed(place.agent, at: Double(second))
        }
        trace.add(pan.place, hands, at: Double(second))
        pan.tick(idle: 0, agents: 1, at: Double(second))
    }
    return trace.pattern(pan, at: Double(seconds))
}

@Test func readsThePattern() {
    let (typing, scrolling) = (Hands(keys: 12), Hands(scrolls: 80))
    let (editor, browser) = (Place(app: "Editor", window: 1), Place(app: "Browser", window: 2))
    #expect(trace([editor], hands: typing) == ("In the zone", "5 min"))
    #expect(trace([browser], hands: scrolling).name == "Just scrolling")
    #expect(trace([editor], hands: Hands()).name == "On one thing")
    #expect(trace([editor, browser], hands: typing).name == "Browser ⇄ Editor")
    #expect(trace(["A", "B", "C"].map { Place(app: $0, window: 3) }, hands: typing, seconds: 60).name == "All over the place")
    #expect(trace((1...4).map { Place(app: "Claude", window: 1, agent: $0) }, hands: typing, every: 30).name == "Feeding 4 agents")
}

@Test func theTraceKeepsTenMinutes() {
    var trace = Trace(at: 0)
    trace.add(Place(app: "Old"), Hands(keys: 9), at: 5)
    trace.add(Place(app: "New"), Hands(keys: 1), at: 595)
    #expect(trace.slices.count == Trace.count && trace.shares.count == 2)
    trace.add(nil, Hands(), at: 5000)
    #expect(trace.slices.count == Trace.count && trace.shares.isEmpty)
}

/// Moves between tabs of one window every ten seconds.
private func browse(_ tabs: Int, seconds: Int = 120) -> Pan {
    var pan = Pan(at: 0)
    for second in stride(from: 0, to: seconds, by: 10) {
        pan.hop(to: Place(app: "Browser", window: 1, tab: second / 10 % tabs + 1), at: Double(second))
        pan.tick(idle: 0, agents: 1, at: Double(second))
    }
    return pan
}

@Test func tabsCookLessThanAppsButTheyCook() {
    #expect(browse(2).heat == 0, "two tabs is one job")
    let tabs = browse(6).heat
    let apps = work(["A", "B", "C", "D", "E", "F"], every: 10, seconds: 60).pan.heat
    #expect(tabs > 0 && tabs < apps)
}

@Test func aTabThatCannotBeSeenIsStillThere() {
    var pan = Pan(at: 0)
    pan.hop(to: Place(app: "Browser", window: 1), at: 0)
    pan.hop(to: Place(app: "Browser", window: 1, tab: 4), at: 5)
    pan.hop(to: Place(app: "Browser", window: 1), at: 10)
    #expect(pan.hops == 0 && pan.place?.tab == 4)
    pan.hop(to: Place(app: "Editor", window: 2), at: 20)
    pan.hop(to: Place(app: "Browser", window: 1), at: 30)
    #expect(pan.inPlay == 2 && pan.place?.tab == 4)
}

@Test func readsTabHopping() {
    let tabs = (1...4).map { Place(app: "Browser", window: 1, tab: $0) }
    #expect(trace(tabs, hands: Hands(clicks: 1), seconds: 120).name == "Tab hopping")
}
