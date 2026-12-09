import SwiftUI

extension Color {
    static let pulseMint = Color(red: 0.486, green: 0.906, blue: 0.698)
    static let pulseBlue = Color(red: 0.475, green: 0.682, blue: 0.973)
    static let pulseAmber = Color(red: 0.957, green: 0.741, blue: 0.416)
    static let pulseRed = Color(red: 1, green: 0.49, blue: 0.49)
    static let pulseViolet = Color(red: 0.698, green: 0.604, blue: 0.969)
    static let pulseText = Color.white.opacity(0.94)
    static let pulseMuted = Color.white.opacity(0.52)
    static let pulseFaint = Color.white.opacity(0.3)
    static let pulseCard = Color.white.opacity(0.035)
    static let pulseBorder = Color.white.opacity(0.075)
}

extension Pressure {
    var color: Color {
        switch self {
        case .unknown: return .pulseBlue
        case .normal: return .pulseMint
        case .warning: return .pulseAmber
        case .critical: return .pulseRed
        }
    }
}

enum DisplayFormat {
    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .binary
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        formatter.dateStyle = .none
        return formatter
    }()

    static func bytes(_ value: UInt64) -> String {
        byteFormatter.string(fromByteCount: Int64(min(value, UInt64(Int64.max))))
    }

    static func time(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .withinWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct CardStyle: ViewModifier {
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.pulseCard)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.pulseBorder))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

extension View {
    func pulseCard(padding: CGFloat = 14) -> some View {
        modifier(CardStyle(padding: padding))
    }
}

struct HeaderView: View {
    @EnvironmentObject private var store: MemoryStore
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.pulseMint.opacity(0.1))
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.pulseMint)
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("Memory Pulse")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.pulseText)
                Text("Native · this Mac")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.pulseMuted)
            }
            Spacer()
            Button(action: store.togglePause) {
                Image(systemName: store.isPaused ? "play.fill" : "pause.fill")
                    .frame(width: 23, height: 23)
            }
            .buttonStyle(.plain)
            .foregroundStyle(store.isPaused ? Color.pulseAmber : Color.pulseMuted)
            .help(store.isPaused ? "Resume updates" : "Pause updates")
            Button { withAnimation(.easeInOut(duration: 0.2)) { store.isExpanded.toggle() } } label: {
                Image(systemName: store.isExpanded ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
                    .frame(width: 23, height: 23)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.pulseMuted)
            .help(store.isExpanded ? "Show compact widget" : "Expand dashboard")
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .frame(width: 23, height: 23)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.pulseMuted)
            .help("Hide Memory Pulse")
        }
    }
}

struct PressureCard: View {
    let memory: MemorySample
    var compact = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: memory.pressure.symbol)
                .font(.system(size: compact ? 13 : 15, weight: .semibold))
                .foregroundStyle(memory.pressure.color)
                .frame(width: compact ? 32 : 38, height: compact ? 32 : 38)
                .background(memory.pressure.color.opacity(0.1))
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text("SYSTEM MEMORY PRESSURE")
                    .font(.system(size: 8, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Color.pulseMuted)
                Text(storeTitle)
                    .font(.system(size: compact ? 13 : 16, weight: .semibold))
                    .foregroundStyle(Color.pulseText)
                Text(memory.pressure.description)
                    .font(.system(size: compact ? 9 : 11))
                    .foregroundStyle(Color.pulseMuted)
                    .lineLimit(compact ? 2 : 3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(compact ? 12 : 15)
        .background(memory.pressure.color.opacity(0.055))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(memory.pressure.color.opacity(0.18)))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var storeTitle: String {
        memory.pressure.title
    }
}

struct MemoryGauge: View {
    let memory: MemorySample
    var size: CGFloat = 132

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.055), lineWidth: size * 0.075)
            Circle()
                .trim(from: 0, to: min(memory.usedPercent / 100, 1))
                .stroke(Color.pulseMint, style: StrokeStyle(lineWidth: size * 0.075, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.5), value: memory.usedPercent)
            VStack(spacing: 2) {
                Text("\(Int(memory.usedPercent.rounded()))%")
                    .font(.system(size: size * 0.2, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.pulseText)
                Text("RAM in use")
                    .font(.system(size: size * 0.072))
                    .foregroundStyle(Color.pulseMuted)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("RAM usage")
        .accessibilityValue("\(Int(memory.usedPercent.rounded())) percent")
    }
}

struct SmallReading: View {
    let title: String
    let value: String
    let detail: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(Color.pulseMuted)
            Text(value)
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundStyle(Color.pulseText)
            Text(detail)
                .font(.system(size: 8))
                .foregroundStyle(Color.pulseFaint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(color.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }
}

struct HistoryChart: View {
    let points: [HistoryPoint]
    var height: CGFloat = 100

    var body: some View {
        VStack(spacing: 7) {
            HStack {
                Label("RAM usage history", systemImage: "chart.xyaxis.line")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Color.pulseMuted)
                Spacer()
                Text(points.isEmpty ? "Waiting for data" : "\(Int((points.last?.usedPercent ?? 0).rounded()))% now")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.pulseFaint)
            }
            Canvas { context, size in
                let chart = CGRect(x: 2, y: 5, width: max(1, size.width - 4), height: max(1, size.height - 10))
                for index in 0...4 {
                    let y = chart.minY + chart.height * CGFloat(index) / 4
                    var grid = Path()
                    grid.move(to: CGPoint(x: chart.minX, y: y))
                    grid.addLine(to: CGPoint(x: chart.maxX, y: y))
                    context.stroke(grid, with: .color(.white.opacity(0.045)), lineWidth: 0.6)
                }
                guard let first = points.first else { return }
                let coordinates = points.enumerated().map { index, point -> CGPoint in
                    let x = points.count == 1 ? chart.minX : chart.minX + chart.width * CGFloat(index) / CGFloat(points.count - 1)
                    let y = chart.maxY - chart.height * CGFloat(min(100, max(0, point.usedPercent))) / 100
                    return CGPoint(x: x, y: y)
                }
                var line = Path()
                line.move(to: coordinates[0])
                if coordinates.count == 1 {
                    line.addLine(to: CGPoint(x: chart.maxX, y: coordinates[0].y))
                } else {
                    for coordinate in coordinates.dropFirst() { line.addLine(to: coordinate) }
                }
                var area = line
                area.addLine(to: CGPoint(x: chart.maxX, y: chart.maxY))
                area.addLine(to: CGPoint(x: chart.minX, y: chart.maxY))
                area.closeSubpath()
                let gradient = Gradient(colors: [Color.pulseMint.opacity(0.2), Color.pulseMint.opacity(0)])
                context.fill(area, with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: chart.minY), endPoint: CGPoint(x: 0, y: chart.maxY)))
                context.stroke(line, with: .color(.pulseMint), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                for (coordinate, point) in zip(coordinates, points) where point.pressure == .warning || point.pressure == .critical {
                    let marker = Path(ellipseIn: CGRect(x: coordinate.x - 2.5, y: coordinate.y - 2.5, width: 5, height: 5))
                    context.fill(marker, with: .color(point.pressure.color))
                }
                _ = first
            }
            .frame(height: height)
            HStack {
                Text(points.first.map { DisplayFormat.time($0.timestamp) } ?? "—")
                Spacer()
                Text("Up to 60 minutes")
            }
            .font(.system(size: 8))
            .foregroundStyle(Color.pulseFaint)
        }
    }
}

struct GroupRows: View {
    let groups: [ProcessGroup]
    var limit = 5

    private var visible: [ProcessGroup] { Array(groups.prefix(limit)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LARGEST MEMORY GROUPS")
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Color.pulseMuted)
            ForEach(visible) { group in
                HStack(spacing: 9) {
                    Text(group.name)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.pulseText)
                        .lineLimit(1)
                        .frame(width: 105, alignment: .leading)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.045))
                            Capsule()
                                .fill(color(for: group.category))
                                .frame(width: max(2, geometry.size.width * CGFloat(group.residentBytes) / CGFloat(visible.first?.residentBytes ?? 1)))
                        }
                    }
                    .frame(height: 5)
                    Text(DisplayFormat.bytes(group.residentBytes))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.pulseMuted)
                        .frame(width: 52, alignment: .trailing)
                }
                .help("\(group.processCount) process\(group.processCount == 1 ? "" : "es")")
            }
        }
    }

    private func color(for category: ProcessCategory) -> Color {
        switch category {
        case .browser: return .pulseMint
        case .ai: return .pulseViolet
        case .development: return .pulseBlue
        default: return .pulseFaint
        }
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    let detail: String
    let fraction: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(Color.pulseMuted)
            Text(value)
                .font(.system(size: 20, weight: .medium, design: .rounded))
                .foregroundStyle(Color.pulseText)
            Text(detail)
                .font(.system(size: 8))
                .foregroundStyle(Color.pulseFaint)
                .lineLimit(1)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.05))
                    Capsule().fill(color).frame(width: geometry.size.width * CGFloat(min(1, max(0, fraction))))
                }
            }
            .frame(height: 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseCard(padding: 12)
    }
}

struct CompactDashboard: View {
    @EnvironmentObject private var store: MemoryStore
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 13) {
            HeaderView(onClose: onClose)
            if let snapshot = store.snapshot {
                PressureCard(memory: snapshot.memory, compact: true)
                HStack(spacing: 18) {
                    MemoryGauge(memory: snapshot.memory, size: 124)
                    VStack(spacing: 9) {
                        SmallReading(
                            title: "Available RAM",
                            value: DisplayFormat.bytes(snapshot.memory.available),
                            detail: "of \(DisplayFormat.bytes(snapshot.memory.total)) total",
                            color: .pulseBlue
                        )
                        SmallReading(
                            title: "Swap in use",
                            value: DisplayFormat.bytes(snapshot.memory.swapUsed),
                            detail: "\(Int(snapshot.memory.swapUsedPercent.rounded()))% of allocated swap",
                            color: .pulseAmber
                        )
                    }
                }
                HistoryChart(points: store.history, height: 76)
                    .pulseCard(padding: 10)
                GroupRows(groups: snapshot.groups, limit: 3)
                    .padding(.horizontal, 2)
                HStack {
                    Circle()
                        .fill(store.isPaused ? Color.pulseAmber : Color.pulseMint)
                        .frame(width: 5, height: 5)
                    Text(store.isPaused ? "Paused" : "Live · every 3 seconds")
                    Spacer()
                    Text("Updated \(DisplayFormat.time(snapshot.memory.timestamp))")
                }
                .font(.system(size: 8))
                .foregroundStyle(Color.pulseFaint)
            } else {
                Spacer()
                ProgressView().controlSize(.small)
                Text("Reading memory…").font(.system(size: 11)).foregroundStyle(Color.pulseMuted)
                Spacer()
            }
        }
        .padding(15)
    }
}

struct OverviewDashboard: View {
    @EnvironmentObject private var store: MemoryStore

    var body: some View {
        ScrollView {
            if let snapshot = store.snapshot {
                let memory = snapshot.memory
                VStack(spacing: 14) {
                    PressureCard(memory: memory)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        MetricTile(title: "RAM in use", value: DisplayFormat.bytes(memory.used), detail: "of \(DisplayFormat.bytes(memory.total))", fraction: memory.usedPercent / 100, color: .pulseMint)
                        MetricTile(title: "Available", value: DisplayFormat.bytes(memory.available), detail: "Reclaimable RAM", fraction: 1 - memory.usedPercent / 100, color: .pulseBlue)
                        MetricTile(title: "Swap in use", value: DisplayFormat.bytes(memory.swapUsed), detail: "of \(DisplayFormat.bytes(memory.swapTotal)) allocated", fraction: memory.swapUsedPercent / 100, color: .pulseAmber)
                        MetricTile(title: "Processes", value: "\(snapshot.processes.count)", detail: "\(snapshot.groups.count) app groups", fraction: 1, color: .pulseViolet)
                    }
                    HStack(spacing: 16) {
                        VStack(spacing: 12) {
                            MemoryGauge(memory: memory, size: 150)
                            HStack(spacing: 12) {
                                Label("Active \(DisplayFormat.bytes(memory.active))", systemImage: "circle.fill")
                                Label("Wired \(DisplayFormat.bytes(memory.wired))", systemImage: "circle.fill")
                                Label("Compressed \(DisplayFormat.bytes(memory.compressed))", systemImage: "circle.fill")
                            }
                            .font(.system(size: 8))
                            .foregroundStyle(Color.pulseMuted)
                        }
                        .frame(width: 285)
                        HistoryChart(points: store.history, height: 150)
                            .frame(maxWidth: .infinity)
                    }
                    .pulseCard()
                    HStack(alignment: .top, spacing: 14) {
                        GroupRows(groups: snapshot.groups, limit: 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .pulseCard()
                        VStack(alignment: .leading, spacing: 10) {
                            Text("WHAT TO DO NEXT")
                                .font(.system(size: 8, weight: .semibold))
                                .tracking(0.8)
                                .foregroundStyle(Color.pulseMuted)
                            ForEach(snapshot.insights) { insight in
                                HStack(alignment: .top, spacing: 8) {
                                    Circle().fill(insight.pressure.color).frame(width: 5, height: 5).padding(.top, 4)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(insight.title).font(.system(size: 10, weight: .medium)).foregroundStyle(Color.pulseText)
                                        Text(insight.detail).font(.system(size: 9)).foregroundStyle(Color.pulseMuted).fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .pulseCard()
                    }
                    Text("Resident memory is approximate; shared pages can be counted in more than one process. No data leaves your Mac.")
                        .font(.system(size: 8))
                        .foregroundStyle(Color.pulseFaint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 4)
            }
        }
    }
}

struct ProcessListView: View {
    @EnvironmentObject private var store: MemoryStore
    @State private var search = ""
    @State private var filter = "all"

    private var filtered: [ProcessSample] {
        store.snapshot?.processes.filter { process in
            (filter == "all" || process.category.rawValue == filter)
                && (search.isEmpty || "\(process.name) \(process.role) \(process.pid)".localizedCaseInsensitiveContains(search))
        } ?? []
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Picker("Process filter", selection: $filter) {
                    Text("All").tag("all")
                    ForEach(ProcessCategory.allCases, id: \.rawValue) { category in
                        Text(category.pluralLabel).tag(category.rawValue)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                Spacer()
                TextField("Find an app or PID", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
            }
            HStack {
                Text("\(filtered.count) matching processes")
                Spacer()
                Text("Sorted by resident memory")
            }
            .font(.system(size: 9))
            .foregroundStyle(Color.pulseFaint)
            List(filtered) { process in
                HStack(spacing: 10) {
                    Image(systemName: icon(for: process.category))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(color(for: process.category))
                        .frame(width: 27, height: 27)
                        .background(color(for: process.category).opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(process.name).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.pulseText)
                        Text(process.role).font(.system(size: 8)).foregroundStyle(Color.pulseFaint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(process.category.label)
                        .font(.system(size: 9))
                        .foregroundStyle(Color.pulseMuted)
                        .frame(width: 85, alignment: .leading)
                    Text("\(process.pid)")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(Color.pulseFaint)
                        .frame(width: 55, alignment: .trailing)
                    Text(DisplayFormat.bytes(process.residentBytes))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.pulseText)
                        .frame(width: 65, alignment: .trailing)
                }
                .listRowInsets(EdgeInsets(top: 7, leading: 4, bottom: 7, trailing: 4))
                .listRowSeparatorTint(Color.white.opacity(0.05))
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.black.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private func icon(for category: ProcessCategory) -> String {
        switch category {
        case .browser: return "safari"
        case .ai: return "sparkles"
        case .development: return "chevron.left.forwardslash.chevron.right"
        case .terminal: return "terminal"
        case .system: return "gearshape"
        case .other: return "app"
        }
    }

    private func color(for category: ProcessCategory) -> Color {
        switch category {
        case .browser: return .pulseMint
        case .ai: return .pulseViolet
        case .development: return .pulseBlue
        case .terminal: return .pulseAmber
        default: return .pulseMuted
        }
    }
}

struct ExpandedDashboard: View {
    @EnvironmentObject private var store: MemoryStore
    @State private var selectedTab = "overview"
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HeaderView(onClose: onClose)
            Picker("Dashboard section", selection: $selectedTab) {
                Label("Overview", systemImage: "gauge.medium").tag("overview")
                Label("Processes", systemImage: "list.bullet").tag("processes")
                Label("Focus", systemImage: "scope").tag("focus")
                Label("Patterns", systemImage: "chart.line.uptrend.xyaxis").tag("patterns")
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 470)
            Group {
                switch selectedTab {
                case "processes": ProcessListView()
                case "focus": FocusSessionView()
                case "patterns": PatternsView()
                default: OverviewDashboard()
                }
            }
        }
        .padding(18)
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: MemoryStore
    let onClose: () -> Void
    private let timer = Timer.publish(every: 3, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if store.isExpanded {
                ExpandedDashboard(onClose: onClose)
            } else {
                CompactDashboard(onClose: onClose)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(VisualEffectBackground())
        .background(Color(red: 0.07, green: 0.085, blue: 0.11).opacity(0.86))
        .onAppear { store.refresh() }
        .onReceive(timer) { _ in store.refresh() }
    }
}
