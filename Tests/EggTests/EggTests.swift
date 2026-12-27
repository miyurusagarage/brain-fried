import CoreGraphics
import Testing

@testable import Egg

/// Works for a while, typing a little in each place in turn.
private func work(_ places: [Place], every: Int, seconds: Int, keys: Int = 3) -> (pan: Pan, took: Int) {
    var pan = Pan(at: 0)
    for second in 1...seconds {
        pan.look(at: places[second / every % places.count], keys: keys, at: Double(second))
        pan.tick(idle: 0, at: Double(second))
        if pan.fried { return (pan, second) }
    }
    return (pan, seconds)
}

private func apps(_ count: Int) -> [Place] { (1...count).map { Place(app: "App \($0)", window: $0) } }
private func chats(_ count: Int) -> [Place] { (1...count).map { Place(app: "Claude", window: 1, agent: -Int32($0)) } }

private var burnt: Pan {
    var pan = Pan(at: 0)
    while !pan.fried { pan.poke() }
    return pan
}

@Test func onePlaceStaysFresh() {
    let pan = work(apps(1), every: 1, seconds: 1800).pan
    #expect(pan.heat == 0 && pan.isCalm)
}

@Test func bouncingBetweenTwoIsOneJob() {
    #expect(work(apps(2), every: 10, seconds: 1800).pan.stage == .fresh)
    #expect(work(chats(2), every: 10, seconds: 1800).pan.stage == .fresh)
}

@Test func typingInFiveAppsFriesWithinThreeMinutes() {
    #expect(work(apps(5), every: 8, seconds: 180).pan.fried)
}

@Test func moreAgentsAtOnceFryFaster() {
    let (three, four, five) = (work(chats(3), every: 30, seconds: 7200), work(chats(4), every: 30, seconds: 7200), work(chats(5), every: 30, seconds: 7200))
    #expect(five.took < four.took && four.took < three.took)
    #expect((120...300).contains(five.took), "half a minute each: \(five.took) s")
    #expect((420...900).contains(three.took), "\(three.took) s")
}

@Test func aMinuteEachStillFries() {
    #expect((300...720).contains(work(chats(5), every: 60, seconds: 3600).took))
    #expect((480...1200).contains(work(chats(4), every: 60, seconds: 3600).took))
}

@Test func aGlanceElsewhereDoesNotSpoilAPair() {
    var pan = Pan(at: 0)
    let slack = Place(app: "Slack", window: 9)
    for second in 1...1800 {
        // Fifteen seconds of Slack every five minutes, and otherwise back and forth.
        let place = second % 300 < 15 ? slack : apps(2)[second / 20 % 2]
        pan.look(at: place, keys: 3, at: Double(second))
        pan.tick(idle: 0, at: Double(second))
        #expect(pan.stage <= .warm)
    }
}

@Test func yesIsAnAnswer() {
    var pan = Pan(at: 0)
    for (index, place) in chats(3).enumerated() {
        pan.look(at: place, at: Double(index * 10))
        pan.look(at: place, keys: 4, at: Double(index * 10 + 2))
    }
    #expect(pan.inPlay == 3 && pan.heat > 0)
}

@Test func lookingAroundIsFree() {
    let pan = work(apps(8) + chats(8), every: 2, seconds: 900, keys: 0).pan
    #expect(pan.heat == 0 && pan.hops == 0 && pan.inPlay == 0 && pan.agents == 0)
    // Getting there with a shortcut isn't typing.
    #expect(work(apps(8), every: 2, seconds: 900, keys: 2).pan.heat == 0)
}

@Test func aShortAnswerToAnAgentCounts() {
    var pan = Pan(at: 0)
    for second in stride(from: 0, to: 120, by: 10) where !pan.fried {
        pan.look(at: chats(5)[second / 10 % 5], at: Double(second))
        pan.talk(to: 99, at: Double(second + 2))
    }
    #expect(pan.agents == 5 && pan.fried, "whichever process woke, the open chat is known")
}

@Test func steppingAwayCoolsFasterThanFocus() {
    var focused = Pan(at: 0, heat: 80), away = focused
    focused.tick(idle: 0, at: 30)
    away.tick(idle: 50, at: 30)
    #expect(away.heat < focused.heat && focused.heat < 80)
}

@Test func readingAnAnswerIsNotSteppingAway() {
    var (reading, typing) = (Pan(at: 0, heat: 80), Pan(at: 0, heat: 80))
    reading.tick(idle: 30, at: 30)
    typing.tick(idle: 0, at: 30)
    #expect(reading.heat == typing.heat)
}

@Test func onlyHandsOffClearsTheSmoke() {
    var pan = burnt
    pan.tick(idle: 12, at: 12)
    #expect(pan.fried)
    pan.tick(idle: 0, at: 13)
    #expect(pan.fried && pan.caught == 13)
    pan.tick(idle: Pan.handsOff, at: 43)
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

@Test func findsAgentsThatRunOnNodeOrPython() {
    #expect(Agents.isAgent("/opt/homebrew/bin/node", ("node", "/opt/homebrew/bin/gemini")))
    #expect(Agents.isAgent("/x/Python.app/Contents/MacOS/Python", ("python3", "/Users/me/.local/bin/aider")))
    #expect(Agents.isAgent("/opt/homebrew/bin/node", ("node", "/x/node_modules/@google/gemini-cli/dist/index.js")))
    #expect(Agents.isAgent("/opt/homebrew/bin/node", ("claude", nil)), "some rename themselves")
    #expect(!Agents.isAgent("/opt/homebrew/bin/node", ("node", "/Users/me/gemini/server.js")))
    #expect(!Agents.isAgent("/bin/zsh", ("zsh", "/opt/homebrew/bin/gemini")))
}

@Test func anAgentsSearchToolsAreNotAgents() {
    #expect(!Agents.isAgent("/Users/me/.local/share/claude/versions/2.1.0", ("ugrep", "pattern")))
    #expect(Agents.isAgent("/Users/me/.local/share/claude/versions/2.1.0", ("claude", nil)))
    #expect(Agents.isAgent("/Users/me/.local/share/claude/versions/2.1.0", ("2.1.0", nil)))
}

/// Feeds an agent's messages and millions of instructions, one sample every five seconds, and
/// returns how many agents that made each time.
private func count(
    _ agents: inout Agents, messages: [Int32]? = nil, millions: [Double]? = nil, inTerminal: Bool = false, writes: Set<Int> = []
) -> [Int] {
    var work = Agents.Work(instructions: 0, boss: 1, inTerminal: inTerminal)
    _ = agents.sample([1: work], at: 0)
    return (0..<max(messages?.count ?? 0, millions?.count ?? 0)).map { index in
        work.messages += messages?[index] ?? 0
        work.instructions += UInt64((millions?[index] ?? 0) * 1e6)
        if writes.contains(index) { work.written += 4096 }
        return agents.sample([1: work], at: Double(index + 1) * 5)
    }
}

// These numbers were measured on real agents.

@Test func anAgentWaitingForItsModelIsWorking() {
    var agents = Agents()
    #expect(count(&agents, messages: [37, 30, 29, 28, 28, 37, 29, 30]) == [0, 0, 1, 1, 1, 1, 1, 1])
    agents = Agents()
    #expect(count(&agents, messages: [19, 20, 19, 19, 42, 293]).last == 1, "even when it answers slowly")
}

@Test func anIdleAgentIsNotWorking() {
    var agents = Agents()
    #expect(count(&agents, messages: [21, 15, 13, 15, 16, 16, 12, 15]).allSatisfy { $0 == 0 })
    agents = Agents()
    #expect(count(&agents, messages: [11, 17, 20, 12, 13, 17, 12, 16]).allSatisfy { $0 == 0 })
    agents = Agents()
    #expect(count(&agents, messages: [3, 5, 5, 0, 18, 63, 3, 4]).allSatisfy { $0 == 0 }, "looking at one wakes it for a moment")
}

@Test func agentsInATerminalGoByInstructions() {
    var agents = Agents()
    let chatter: [Int32] = [88, 84, 92, 90, 88, 84]
    #expect(count(&agents, messages: chatter, millions: [56, 12, 11, 13, 12, 12], inTerminal: true).allSatisfy { $0 == 0 })
    agents = Agents()
    #expect(count(&agents, millions: [169, 66, 105, 66, 66], inTerminal: true).last == 1)
}

@Test func aTurnCountsFromTheStartAndStopsSoonAfter() {
    var agents = Agents()
    #expect(count(&agents, millions: [2, 147], writes: [1]) == [0, 1])
    #expect(agents.woken == [1])
    agents = Agents()
    #expect(count(&agents, messages: [80, 80, 80, 80], millions: [20, 20, 20, 322], writes: [3]).last == 1)
    #expect(agents.woken.isEmpty, "it was already working")
    agents = Agents()
    #expect(count(&agents, messages: [80, 80, 80, 80, 80, 80, 4, 4, 4, 4, 4]).last == 0)
}

@Test func anAgentAndItsHelpersAreOne() {
    var agents = Agents()
    for step in 0...6 {
        let busy = Agents.Work(instructions: 0, messages: Int32(step * 80), boss: 1)
        _ = agents.sample([1: .init(instructions: 0, boss: 1), 2: busy, 3: busy], at: Double(step) * 5)
    }
    #expect(agents.sample([1: .init(instructions: 0, boss: 1)], at: 35) == 1)
}

// Without the permission there is only the process that woke up to go by.

@Test func talkingToManyAgentsInOneWindowIsJuggling() {
    var pan = Pan(at: 0)
    pan.look(at: Place(app: "Terminal", window: 1), at: 0)
    pan.talk(to: 7, at: 1)
    #expect(pan.hops == 0, "the first agent is where you already are")
    for second in 2...120 where !pan.fried && second % 10 == 0 { pan.talk(to: Int32(second / 10 % 5 + 1), at: Double(second)) }
    #expect(pan.fried)
}

@Test func comingBackToAnAgentIsOnePlace() {
    var pan = Pan(at: 0)
    pan.look(at: Place(app: "Terminal"), at: 0)
    pan.look(at: Place(app: "Terminal", window: 1), at: 1)
    pan.talk(to: 7, at: 2)
    for (second, place) in [(10.0, Place(app: "Editor", window: 2)), (20, Place(app: "Terminal", window: 1))] {
        pan.look(at: place, at: second)
        pan.look(at: place, keys: 9, at: second + 1)
    }
    #expect(pan.inPlay == 2 && pan.hops == 2 && pan.place?.agent == 7)
}

@Test func glancesCostMoreThanLeavingLongWork() {
    func leave(after seconds: Double) -> Double {
        var pan = Pan(at: 0)
        for (place, second) in zip(apps(3), [0, 100, 100 + seconds]) {
            pan.look(at: place, at: second)
            pan.look(at: place, keys: 9, at: second)
        }
        return pan.heat
    }
    #expect(leave(after: 3) > leave(after: 30) && leave(after: 30) > leave(after: 150))
}

@Test func aRenamedChatIsTheSameChat() async {
    let spots = Spots()
    let new = await spots.chat(named: "New chat", in: 1, byHand: true)
    let named = await spots.chat(named: "Fix the login", in: 1, byHand: false)
    let other = await spots.chat(named: "Write the docs", in: 1, byHand: true)
    let back = await spots.chat(named: "Fix the login", in: 1, byHand: true)
    let elsewhere = await spots.chat(named: "Fix the login", in: 2, byHand: true)
    #expect(new < 0 && new == named && back == named)
    #expect(Set([named, other, elsewhere]).count == 3)
}

@Test func aMessageIsNotASwitch() {
    #expect(Hands(clicks: 1).couldSwitch && Hands(keys: 1).couldSwitch)
    #expect(!Hands(keys: 30).couldSwitch && !Hands(scrolls: 9).couldSwitch)
}

@Test func stayingPutCoolsFasterOverTime() {
    var pan = Pan(at: 0, heat: 90)
    pan.look(at: Place(app: "A"), at: 0)
    pan.tick(idle: 0, at: 10)
    let early = 90 - pan.heat
    pan.tick(idle: 0, at: 120)
    let before = pan.heat
    pan.tick(idle: 0, at: 130)
    #expect(before - pan.heat > early)
}

/// Ten seconds in each place, over and over, with the same hands throughout.
private func trace(_ places: [Place], hands: Hands, seconds: Int = 300, every: Int = 10) -> (name: String, detail: String) {
    var (pan, trace) = (Pan(at: 0), Trace(at: 0))
    for second in stride(from: 0, to: seconds, by: 5) {
        pan.look(at: places[second / every % places.count], keys: hands.keys, at: Double(second))
        trace.add(pan.place, hands, at: Double(second))
        pan.tick(idle: 0, at: Double(second))
    }
    return trace.pattern(pan, at: Double(seconds))
}

@Test func readsThePattern() {
    let (typing, scrolling) = (Hands(keys: 12), Hands(scrolls: 80))
    let (editor, browser) = (Place(app: "Editor", window: 1), Place(app: "Browser", window: 2))
    #expect(trace([editor], hands: typing).name == "In the zone")
    #expect(trace([browser], hands: scrolling).name == "Just scrolling")
    #expect(trace([editor], hands: Hands()).name == "On one thing")
    #expect(trace([editor, browser], hands: typing).name == "Browser ⇄ Editor")
    #expect(trace(apps(3), hands: typing, seconds: 60).name == "All over the place")
    #expect(trace(chats(4), hands: typing, every: 30).name == "Talking to 4 agents")
    #expect(trace(apps(6), hands: Hands(clicks: 1)).name == "Just looking around")
}

@Test func theTraceKeepsTenMinutes() {
    var trace = Trace(at: 0)
    trace.add(Place(app: "Old"), Hands(keys: 9), at: 5)
    trace.add(Place(app: "New"), Hands(keys: 1), at: 595)
    #expect(trace.slices.count == Trace.count && trace.shares.count == 2)
    trace.add(nil, Hands(), at: 5000)
    #expect(trace.slices.count == Trace.count && trace.shares.isEmpty)
}

private func tabs(_ count: Int) -> [Place] { (1...count).map { Place(app: "Browser", window: 1, tab: $0) } }

@Test func tabsCookLessThanAppsButTheyCook() {
    #expect(work(tabs(2), every: 10, seconds: 120).pan.stage == .fresh, "two tabs is one job")
    let few = work(tabs(6), every: 10, seconds: 60).pan.heat
    #expect(few > 0 && few < work(apps(6), every: 10, seconds: 60).pan.heat)
}

@Test func aTabThatCannotBeSeenIsStillThere() {
    var pan = Pan(at: 0)
    let browser = Place(app: "Browser", window: 1)
    pan.look(at: browser, at: 0)
    pan.look(at: browser, keys: 9, at: 1)
    pan.look(at: Place(app: "Browser", window: 1, tab: 4), at: 5)
    pan.look(at: browser, keys: 9, at: 10)
    #expect(pan.hops == 0 && pan.inPlay == 1 && pan.place?.tab == 4)
    pan.look(at: Place(app: "Editor", window: 2), at: 20)
    pan.look(at: browser, at: 30)
    #expect(pan.place?.tab == 4)
}

@Test func readsTabHopping() {
    #expect(trace(tabs(4), hands: Hands(keys: 9), seconds: 120).name == "Tab hopping")
}

@MainActor
@Test func theGuideStaysOffTheWindowItPointsAt() {
    let screen = CGRect(x: 0, y: 60, width: 1440, height: 800)
    func spot(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(origin: Guide.spot(beside: CGRect(x: x, y: y, width: width, height: height), in: screen), size: Guide.size)
    }
    // Room below, then to the right, then to the left.
    #expect(spot(400, 300, 700, 500).maxY < 300)
    #expect(spot(200, 80, 700, 700).minX > 900)
    #expect(spot(700, 80, 700, 700).maxX < 700)
    // Nowhere left, or hanging off an edge: at least all of it shows.
    #expect(screen.contains(spot(0, 60, 1440, 800)))
    #expect(screen.contains(spot(-300, 300, 700, 500)))
    #expect(screen.contains(spot(900, -200, 700, 700)))
}
