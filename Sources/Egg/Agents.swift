import Darwin
import Foundation

/// Counts coding agents that are using the processor, not just open.
struct Agents {
    private static let names: Set = ["claude", "codex", "gemini", "opencode", "aider", "amp", "cursor-agent"]
    // An open but idle agent uses about 1% of a core.
    private static let working = 0.025
    // Agents go quiet while a tool runs, so one that was busy lately still counts.
    private static let linger = 45.0
    private static let ticksToSeconds: Double = {
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        return Double(base.numer) / Double(base.denom) / 1e9
    }()

    private var cpu: [pid_t: Double] = [:]
    private var busy: [pid_t: Double] = [:]
    private var sampled: Double?
    /// Agents that just went from quiet to working.
    private(set) var woken: [pid_t] = []

    mutating func working(at now: Double) -> Int {
        sample(Self.running(), at: now)
    }

    /// Takes the processor seconds each agent has used so far.
    mutating func sample(_ current: [pid_t: Double], at now: Double) -> Int {
        woken = []
        if let sampled, now > sampled {
            for (pid, used) in current where (used - (cpu[pid] ?? used)) / (now - sampled) >= Self.working {
                if busy[pid] == nil { woken.append(pid) }
                busy[pid] = now
            }
        }
        busy = busy.filter { current[$0.key] != nil && now - $0.value < Self.linger }
        (cpu, sampled) = (current, now)
        return busy.count
    }

    static func isAgent(_ path: String) -> Bool {
        // Claude Code's own installer names the program after its version.
        names.contains((path as NSString).lastPathComponent) || path.contains("/claude/versions/")
    }

    /// Whether an agent runs inside an app, such as a terminal or Claude.
    static func runs(_ agent: pid_t, inside app: pid_t) -> Bool {
        var pid = agent
        for _ in 0..<12 where pid > 1 {
            if pid == app { return true }
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return false }
            pid = pid_t(info.pbi_ppid)
        }
        return false
    }

    private static func running() -> [pid_t: Double] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        var found: [pid_t: Double] = [:]
        for pid in pids.prefix(max(0, count)) {
            guard proc_pidpath(pid, &path, UInt32(path.count)) > 0,
                isAgent(String(decoding: path.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self))
            else { continue }
            var task = proc_taskinfo()
            let size = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, size) == size else { continue }
            found[pid] = Double(task.pti_total_user + task.pti_total_system) * ticksToSeconds
        }
        return found
    }
}
