import Foundation

struct MemorySample {
    let timestamp: Date
    let total: UInt64
    let used: UInt64
    let available: UInt64
    let active: UInt64
    let wired: UInt64
    let compressed: UInt64
    let pressureLevel: Int32
    let swapTotal: UInt64
    let swapUsed: UInt64
    let swapFree: UInt64

    var usedPercent: Double {
        total > 0 ? Double(used) / Double(total) * 100 : 0
    }

    var swapUsedPercent: Double {
        swapTotal > 0 ? Double(swapUsed) / Double(swapTotal) * 100 : 0
    }

    var pressure: Pressure {
        Pressure(rawValue: pressureLevel) ?? .unknown
    }
}

enum Pressure: Int32 {
    case unknown = 0
    case normal = 1
    case warning = 2
    case critical = 4

    var title: String {
        switch self {
        case .unknown: return "Pressure unavailable"
        case .normal: return "Memory pressure is normal"
        case .warning: return "Memory pressure is elevated"
        case .critical: return "Critical memory pressure"
        }
    }

    var description: String {
        switch self {
        case .unknown:
            return "RAM and process information is still available."
        case .normal:
            return "macOS has enough reclaimable memory. High RAM usage alone is not a problem."
        case .warning:
            return "Your Mac is reclaiming memory. Consider closing tabs or an idle workload."
        case .critical:
            return "This is when slowdowns and low-memory warnings appear. Start with the largest groups below."
        }
    }

    var symbol: String {
        switch self {
        case .unknown: return "questionmark"
        case .normal: return "checkmark"
        case .warning, .critical: return "exclamationmark"
        }
    }
}

enum ProcessCategory: String, CaseIterable {
    case browser
    case ai
    case development
    case terminal
    case system
    case other

    var label: String {
        switch self {
        case .browser: return "Browser"
        case .ai: return "AI tool"
        case .development: return "Development"
        case .terminal: return "Terminal"
        case .system: return "macOS system"
        case .other: return "Application"
        }
    }

    var pluralLabel: String {
        switch self {
        case .browser: return "Browsers"
        case .ai: return "AI tools"
        case .development: return "Development"
        case .terminal: return "Terminals"
        case .system: return "System"
        case .other: return "Applications"
        }
    }
}

struct ProcessSample: Identifiable, Hashable {
    let pid: pid_t
    let parentPID: pid_t
    let name: String
    let role: String
    let category: ProcessCategory
    let residentBytes: UInt64

    var id: pid_t { pid }
}

struct ProcessGroup: Identifiable, Hashable {
    let name: String
    let category: ProcessCategory
    let processCount: Int
    let residentBytes: UInt64

    var id: String { name }
}

struct Insight: Identifiable, Hashable {
    let title: String
    let detail: String
    let pressure: Pressure

    var id: String { title }
}

struct SystemSnapshot {
    let memory: MemorySample
    let processes: [ProcessSample]
    let groups: [ProcessGroup]
    let insights: [Insight]
}

struct HistoryPoint: Identifiable {
    let timestamp: Date
    let usedPercent: Double
    let pressure: Pressure

    var id: Date { timestamp }
}

struct FocusSession {
    let startedAt: Date
    let keptGroups: Set<String>
}

struct PressureEpisode: Identifiable, Codable {
    let id: UUID
    let startedAt: Date
    var endedAt: Date?
    var peakPressureLevel: Int32
    var peakUsedPercent: Double
    var peakSwapUsed: UInt64
    var topGroupNames: [String]

    var pressure: Pressure {
        Pressure(rawValue: peakPressureLevel) ?? .unknown
    }

    var duration: TimeInterval {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }
}
