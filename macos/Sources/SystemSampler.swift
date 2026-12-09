import Darwin
import Foundation

enum SystemSampler {
    private static let browserNames = [
        "Google Chrome": "Google Chrome",
        "Brave Browser": "Brave",
        "Microsoft Edge": "Microsoft Edge",
        "Firefox": "Firefox",
        "Safari": "Safari",
        "Arc.app": "Arc",
        "Chromium": "Chromium",
        "Vivaldi": "Vivaldi",
        "Orion": "Orion",
        "Zen.app": "Zen",
    ]

    private static let aiExecutables = [
        "claude": "Claude Code",
        "claude-code": "Claude Code",
        "kimi": "Kimi Code",
        "kimi-cli": "Kimi Code",
        "codex": "Codex CLI",
        "codex-cli": "Codex CLI",
        "gemini": "Gemini CLI",
        "aider": "Aider",
        "opencode": "OpenCode",
        "goose": "Goose",
        "amp": "Amp",
        "crush": "Crush",
        "qwen": "Qwen Code",
        "qwen-code": "Qwen Code",
        "copilot": "Copilot CLI",
    ]

    static func sample() -> SystemSnapshot {
        let memory = readMemory()
        let processes = readProcesses()
        var grouped: [String: (category: ProcessCategory, count: Int, bytes: UInt64)] = [:]
        for process in processes {
            var group = grouped[process.name] ?? (process.category, 0, 0)
            group.count += 1
            group.bytes += process.residentBytes
            grouped[process.name] = group
        }
        let groups = grouped.map { name, value in
            ProcessGroup(name: name, category: value.category, processCount: value.count, residentBytes: value.bytes)
        }.sorted { $0.residentBytes > $1.residentBytes }
        return SystemSnapshot(
            memory: memory,
            processes: processes,
            groups: groups,
            insights: makeInsights(memory: memory, groups: groups)
        )
    }

    private static func readMemory() -> MemorySample {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        var pageSize: vm_size_t = 16_384
        host_page_size(mach_host_self(), &pageSize)
        let total = sysctlUInt64("hw.memsize") ?? ProcessInfo.processInfo.physicalMemory
        var active: UInt64 = 0
        var wired: UInt64 = 0
        var compressed: UInt64 = 0
        if result == KERN_SUCCESS {
            active = UInt64(statistics.active_count) * UInt64(pageSize)
            wired = UInt64(statistics.wire_count) * UInt64(pageSize)
            compressed = UInt64(statistics.compressor_page_count) * UInt64(pageSize)
        }
        let used = min(total, active + wired + compressed)
        let swap = readSwap()
        return MemorySample(
            timestamp: Date(),
            total: total,
            used: used,
            available: total - used,
            active: active,
            wired: wired,
            compressed: compressed,
            pressureLevel: sysctlInt32("kern.memorystatus_vm_pressure_level") ?? 0,
            swapTotal: swap.total,
            swapUsed: swap.used,
            swapFree: swap.free
        )
    }

    private static func readSwap() -> (total: UInt64, used: UInt64, free: UInt64) {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.stride
        let result = sysctlbyname("vm.swapusage", &usage, &size, nil, 0)
        guard result == 0 else { return (0, 0, 0) }
        return (usage.xsu_total, usage.xsu_used, usage.xsu_avail)
    }

    private static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.stride
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : nil
    }

    private static func sysctlInt32(_ name: String) -> Int32? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.stride
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : nil
    }

    private static func readProcesses() -> [ProcessSample] {
        let allPIDs = UInt32(PROC_ALL_PIDS)
        let initialBytes = proc_listpids(allPIDs, 0, nil, 0)
        guard initialBytes > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(initialBytes) / MemoryLayout<pid_t>.stride)
        let bytes = pids.withUnsafeMutableBufferPointer { buffer in
            proc_listpids(allPIDs, 0, buffer.baseAddress, initialBytes)
        }
        guard bytes > 0 else { return [] }

        return pids.prefix(Int(bytes) / MemoryLayout<pid_t>.stride).compactMap { pid -> ProcessSample? in
            guard pid > 0 else { return nil }
            var processInfo = proc_bsdinfo()
            let infoResult = proc_pidinfo(
                pid,
                PROC_PIDTBSDINFO,
                0,
                &processInfo,
                Int32(MemoryLayout<proc_bsdinfo>.stride)
            )
            guard infoResult == Int32(MemoryLayout<proc_bsdinfo>.stride) else { return nil }

            var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            let pathLength = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
            let path = pathLength > 0 ? String(cString: pathBuffer) : ""
            let fallbackName = string(from: processInfo.pbi_name)
            let executable = path.isEmpty ? fallbackName : URL(fileURLWithPath: path).lastPathComponent
            let category = classify(path: path, executable: executable)
            let name = groupName(path: path, executable: executable, fallback: fallbackName, category: category)

            var usage = rusage_info_v2()
            let usageResult = withUnsafeMutablePointer(to: &usage) { pointer in
                pointer.withMemoryRebound(
                    to: rusage_info_t?.self,
                    capacity: MemoryLayout<rusage_info_v2>.stride / MemoryLayout<rusage_info_t?>.stride
                ) { rebound in
                    proc_pid_rusage(pid, RUSAGE_INFO_V2, rebound)
                }
            }
            let residentBytes = usageResult == 0 ? usage.ri_resident_size : 0
            return ProcessSample(
                pid: pid,
                parentPID: pid_t(processInfo.pbi_ppid),
                name: name,
                role: role(executable: executable, category: category),
                category: category,
                residentBytes: residentBytes
            )
        }.sorted { $0.residentBytes > $1.residentBytes }
    }

    private static func string<T>(from tuple: T) -> String {
        withUnsafePointer(to: tuple) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.stride) { chars in
                String(cString: chars)
            }
        }
    }

    private static func classify(path: String, executable: String) -> ProcessCategory {
        let loweredPath = path.lowercased()
        let loweredExecutable = executable.lowercased()
        if browserNames.keys.contains(where: { loweredPath.contains($0.lowercased()) }) {
            return .browser
        }
        if aiExecutables[loweredExecutable] != nil {
            return .ai
        }
        if ["cursor.app", "chatgpt.app", "claude.app"].contains(where: { loweredPath.contains($0) }) {
            return .ai
        }
        if ["iterm2", "apple_terminal", "terminal.app", "warp.app", "wezterm", "ghostty", "alacritty", "kitty"].contains(where: { loweredPath.contains($0) }) {
            return .terminal
        }
        if ["node", "nodejs", "bun", "deno"].contains(loweredExecutable)
            || loweredExecutable.hasPrefix("python")
            || loweredPath.contains("visual studio code")
            || loweredPath.contains("code helper")
            || loweredPath.contains("docker.app")
            || loweredPath.contains("com.docker") {
            return .development
        }
        if path.hasPrefix("/System/") || path.hasPrefix("/usr/libexec/") || path.hasPrefix("/sbin/") {
            return .system
        }
        return .other
    }

    private static func groupName(path: String, executable: String, fallback: String, category: ProcessCategory) -> String {
        let loweredPath = path.lowercased()
        let loweredExecutable = executable.lowercased()
        for (needle, name) in browserNames where loweredPath.contains(needle.lowercased()) {
            return name
        }
        if let name = aiExecutables[loweredExecutable] {
            return name
        }
        for (needle, name) in [("cursor.app", "Cursor"), ("chatgpt.app", "ChatGPT"), ("claude.app", "Claude")] where loweredPath.contains(needle) {
            return name
        }
        for (needle, name) in [("iterm2", "iTerm"), ("apple_terminal", "Terminal"), ("terminal.app", "Terminal"), ("warp.app", "Warp"), ("wezterm", "WezTerm"), ("ghostty", "Ghostty"), ("alacritty", "Alacritty"), ("kitty", "Kitty")] where loweredPath.contains(needle) {
            return name
        }
        if ["node", "nodejs"].contains(loweredExecutable) { return "Node.js" }
        if loweredExecutable == "bun" { return "Bun" }
        if loweredExecutable == "deno" { return "Deno" }
        if loweredExecutable.hasPrefix("python") { return "Python" }
        if loweredPath.contains("visual studio code") || loweredPath.contains("code helper") { return "VS Code" }
        if loweredPath.contains("docker.app") || loweredPath.contains("com.docker") { return "Docker" }
        if let application = path.components(separatedBy: "/").first(where: { $0.hasSuffix(".app") }) {
            return String(application.dropLast(4))
        }
        if !executable.isEmpty { return executable }
        return category == .system && !fallback.isEmpty ? fallback : "Unknown"
    }

    private static func role(executable: String, category: ProcessCategory) -> String {
        let lowered = executable.lowercased()
        if category == .ai { return "AI agent / app" }
        if lowered.contains("renderer") { return "Tab / renderer" }
        if lowered.contains("gpu") { return "GPU helper" }
        if lowered.contains("helper") || lowered.contains("plugin") { return "Helper process" }
        if category == .browser || category == .terminal { return "Main process" }
        return "Process"
    }

    private static func makeInsights(memory: MemorySample, groups: [ProcessGroup]) -> [Insight] {
        let pressure = memory.pressure
        var insights = [Insight(
            title: pressure.title,
            detail: pressure.description,
            pressure: pressure
        )]
        if memory.swapUsed >= 1_073_741_824 {
            insights.append(Insight(
                title: "Swap is doing significant work",
                detail: "Swap keeps workloads running but is much slower than RAM. If it remains high after closing workloads, a restart can clear accumulated swap.",
                pressure: pressure == .normal ? .warning : pressure
            ))
        }
        if let group = groups.first(where: { [.browser, .ai].contains($0.category) && $0.residentBytes >= 268_435_456 }) {
            let kind = group.category == .browser ? "browser" : "AI tool"
            insights.append(Insight(
                title: "\(group.name) is the largest \(kind) group",
                detail: "\(group.processCount) related processes are using about \(String(format: "%.1f", Double(group.residentBytes) / 1_073_741_824)) GB of resident memory.",
                pressure: .unknown
            ))
        }
        return Array(insights.prefix(3))
    }
}
