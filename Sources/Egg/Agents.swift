import Darwin
import Foundation

/// Finds coding agents and tells which are in the middle of a turn.
///
/// Processor use can't tell: an agent waiting for its model or a tool uses almost none, just
/// like an idle one. But during a turn it keeps a clock ticking. In an app that shows as a
/// steady trickle of messages to the system. In a terminal, where the clock is drawn on the
/// screen, it shows as instructions.
struct Agents {
    /// What an agent's process has done since it started.
    struct Work {
        var instructions: UInt64
        var messages: Int32 = 0
        var written: UInt64 = 0
        /// The agent that started this one, or itself. A team is one agent to the person.
        var boss: pid_t
        var inTerminal = false
    }

    /// Messages a second in an app. Idle agents send up to 3, with a rare 4, and the quietest
    /// turn a steady 3.8. Most turns send over 15.
    private static let ticking = 3.6
    /// Instructions a second in a terminal. Idle agents need 2.6 million, and a turn 13.
    private static let tickingInTerminal = 6e6
    /// A turn starts with a burst of instructions, and writes down what it was asked.
    private static let burst = 14e6
    /// Samples to judge by. Three that tick make a turn, and one alone is a hiccup.
    private static let memory = 6

    private static let names: Set = ["claude", "codex", "gemini", "opencode", "aider", "amp", "cursor-agent"]
    private static let packages = ["/@anthropic-ai/claude-code/", "/@openai/codex/", "/@google/gemini-cli/", "/@sourcegraph/amp/"]

    private var last: [pid_t: Work] = [:]
    private var ticks: [pid_t: [Bool]] = [:]
    private var busy: Set<pid_t> = []
    private var sampled: Double?
    /// What each program turned out to be, so its arguments are read once. A process can turn
    /// into another program, which is how a shell starts most agents, so look twice.
    private var known: [pid_t: (isAgent: Bool, isSure: Bool)] = [:]
    /// Agents that just started a turn.
    private(set) var woken: [pid_t] = []

    mutating func working(at now: Double) -> Int {
        sample(running(), at: now)
    }

    mutating func sample(_ current: [pid_t: Work], at now: Double) -> Int {
        woken = []
        defer { (last, sampled) = (current, now) }
        guard let sampled, now > sampled else { return busy.count }

        var teams: [pid_t: (instructions: Double, messages: Double, wrote: Bool, inTerminal: Bool)] = [:]
        for (pid, work) in current {
            let before = last[pid] ?? work
            var team = teams[work.boss] ?? (0, 0, false, false)
            team.instructions += max(0, Double(work.instructions) - Double(before.instructions)) / (now - sampled)
            team.messages += max(0, Double(work.messages) - Double(before.messages)) / (now - sampled)
            team.wrote = team.wrote || work.written > before.written
            team.inTerminal = team.inTerminal || work.inTerminal
            teams[work.boss] = team
        }
        for (boss, team) in teams {
            let isTicking = team.inTerminal ? team.instructions >= Self.tickingInTerminal : team.messages >= Self.ticking
            var recent = Array(((ticks[boss] ?? []) + [isTicking]).suffix(Self.memory))
            if !busy.contains(boss), team.wrote, team.instructions >= Self.burst {
                woken.append(boss)
                recent = [true, true, true]
            }
            ticks[boss] = recent
            let count = recent.count { $0 }
            if count >= 3 { busy.insert(boss) } else if count < 2 { busy.remove(boss) }
        }
        ticks = ticks.filter { teams[$0.key] != nil }
        busy = busy.filter { teams[$0] != nil }
        return busy.count
    }

    /// How a program was started: the name it was given, and the script it was told to run.
    typealias Launch = (name: String, script: String?)

    static func isAgent(_ path: String, _ launch: @autoclosure () -> Launch? = nil) -> Bool {
        let program = (path as NSString).lastPathComponent
        // Claude Code's own installer names the program after its version.
        if names.contains(program) || path.contains("/claude/versions/") {
            // The same program is also the search tools it runs, under their own names.
            guard let name = launch()?.name else { return true }
            return name == program || names.contains(name)
        }
        guard ["node", "bun", "deno"].contains(program) || program.lowercased().hasPrefix("python"), let launch = launch() else { return false }
        if names.contains(launch.name) { return true }
        guard let script = launch.script else { return false }
        return names.contains((script as NSString).lastPathComponent) || packages.contains { script.contains($0) }
    }

    /// Whether an agent runs inside an app, such as a terminal or Claude.
    static func runs(_ agent: pid_t, inside app: pid_t) -> Bool {
        agent == app || parents(of: agent).contains(app)
    }

    private static func parents(of pid: pid_t) -> [pid_t] {
        var found: [pid_t] = []
        var pid = pid
        while found.count < 12, let info = info(pid), info.pbi_ppid > 1 {
            pid = pid_t(info.pbi_ppid)
            found.append(pid)
        }
        return found
    }

    private static func info(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    private mutating func running() -> [pid_t: Work] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        var seen: [pid_t: (isAgent: Bool, isSure: Bool)] = [:]
        for pid in pids.prefix(max(0, count)) {
            let known = known[pid]
            if let known, known.isSure { seen[pid] = known } else if proc_pidpath(pid, &path, UInt32(path.count)) > 0 {
                let path = String(decoding: path.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
                seen[pid] = (Self.isAgent(path, Self.launch(of: pid)), known != nil)
            }
        }
        known = seen
        var found: [pid_t: Work] = [:]
        for (pid, program) in seen where program.isAgent {
            guard let info = Self.info(pid), let usage = Self.usage(pid), let messages = Self.messages(pid) else { continue }
            found[pid] = Work(
                instructions: usage.ri_instructions, messages: messages, written: usage.ri_logical_writes,
                boss: Self.parents(of: pid).last { seen[$0]?.isAgent == true } ?? pid,
                inTerminal: info.e_tdev != 0 && info.e_tdev != .max)
        }
        return found
    }

    private static func usage(_ pid: pid_t) -> rusage_info_v4? {
        var usage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? usage : nil
    }

    private static func messages(_ pid: pid_t) -> Int32? {
        var task = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, size) == size ? task.pti_messages_sent : nil
    }

    /// The program's name, and the first thing after it that isn't an option. Nothing past
    /// that is looked at.
    private static func launch(of pid: pid_t) -> Launch? {
        var query = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&query, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, 3, &bytes, &size, nil, 0) == 0, size > 4 else { return nil }
        let count = bytes.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        // How many arguments there are, the program's path, padding, then the arguments.
        var rest = bytes[4..<size].drop { $0 != 0 }.drop { $0 == 0 }
        var name: String?
        for _ in 0..<max(0, count) {
            let argument = rest.prefix { $0 != 0 }
            if let name, argument.first != UInt8(ascii: "-") { return (name, String(decoding: argument, as: UTF8.self)) }
            if name == nil { name = (String(decoding: argument, as: UTF8.self) as NSString).lastPathComponent }
            rest = rest.dropFirst(argument.count + 1)
        }
        return name.map { ($0, nil) }
    }
}
