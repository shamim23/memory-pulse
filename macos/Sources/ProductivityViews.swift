import AppKit
import SwiftUI

struct FocusSessionView: View {
    @EnvironmentObject private var store: MemoryStore

    private var eligibleGroups: [ProcessGroup] {
        store.snapshot?.groups.filter {
            $0.category != .system && $0.residentBytes >= 16 * 1_048_576
        } ?? []
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Focus Session")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.pulseText)
                    Text("Choose what matters now. Review the rest without closing anything automatically.")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.pulseMuted)
                }
                Spacer()
                Toggle("Sustained pressure alerts", isOn: $store.alertsEnabled)
                    .toggleStyle(.switch)
                    .font(.system(size: 10))
            }
            if let session = store.focusSession {
                activeSession(session)
            } else {
                sessionSetup
            }
        }
    }

    private var sessionSetup: some View {
        VStack(spacing: 12) {
            HStack {
                Text("APPS TO KEEP DURING THIS SESSION")
                    .font(.system(size: 8, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Color.pulseMuted)
                Spacer()
                Text("\(store.selectedFocusGroups.count) selected")
                    .font(.system(size: 9))
                    .foregroundStyle(Color.pulseFaint)
            }
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(eligibleGroups) { group in
                        Toggle(isOn: binding(for: group.name)) {
                            HStack(spacing: 10) {
                                Image(systemName: icon(for: group.category))
                                    .foregroundStyle(color(for: group.category))
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.name).font(.system(size: 11, weight: .medium))
                                    Text(group.category.label).font(.system(size: 8)).foregroundStyle(Color.pulseMuted)
                                }
                                Spacer()
                                Text(DisplayFormat.bytes(group.residentBytes))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Color.pulseMuted)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(10)
                        .background(store.selectedFocusGroups.contains(group.name) ? Color.pulseMint.opacity(0.055) : Color.pulseCard)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                }
            }
            Button("Start Focus Session", action: store.startFocusSession)
                .buttonStyle(.borderedProminent)
                .tint(.pulseMint)
                .foregroundStyle(.black)
                .disabled(store.selectedFocusGroups.isEmpty)
            Text("Memory Pulse will not stop apps or processes. You decide what is safe to close.")
                .font(.system(size: 8))
                .foregroundStyle(Color.pulseFaint)
        }
    }

    private func activeSession(_ session: FocusSession) -> some View {
        let unrelated = eligibleGroups.filter { !session.keptGroups.contains($0.name) }
        let reviewBytes = unrelated.reduce(UInt64(0)) { $0 + $1.residentBytes }
        return VStack(spacing: 13) {
            HStack(spacing: 15) {
                Image(systemName: "scope")
                    .font(.system(size: 25))
                    .foregroundStyle(Color.pulseMint)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Focus session active")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.pulseText)
                    Text("Started \(session.startedAt, format: .dateTime.hour().minute()) · \(session.keptGroups.count) groups kept")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.pulseMuted)
                }
                Spacer()
                Button("End Session", action: store.endFocusSession).buttonStyle(.bordered)
            }
            .pulseCard()
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("UNRELATED WORKLOADS TO REVIEW")
                        .font(.system(size: 8, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(Color.pulseMuted)
                    Text("\(DisplayFormat.bytes(reviewBytes)) resident memory · not guaranteed reclaimable")
                        .font(.system(size: 8))
                        .foregroundStyle(Color.pulseFaint)
                }
                Spacer()
                Button("Copy Review List") { copyReview(unrelated) }
                    .buttonStyle(.bordered)
                    .disabled(unrelated.isEmpty)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(unrelated) { group in
                        HStack {
                            Image(systemName: icon(for: group.category)).foregroundStyle(color(for: group.category)).frame(width: 24)
                            Text(group.name).font(.system(size: 11, weight: .medium))
                            Spacer()
                            Text("\(group.processCount) processes").font(.system(size: 9)).foregroundStyle(Color.pulseFaint)
                            Text(DisplayFormat.bytes(group.residentBytes)).font(.system(size: 10)).frame(width: 70, alignment: .trailing)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        Divider().overlay(Color.white.opacity(0.05))
                    }
                }
            }
            .background(Color.black.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            Text("Start with unused tabs, idle AI sessions, or development services you no longer need.")
                .font(.system(size: 9))
                .foregroundStyle(Color.pulseMuted)
        }
    }

    private func binding(for name: String) -> Binding<Bool> {
        Binding(
            get: { store.selectedFocusGroups.contains(name) },
            set: { selected in
                if selected { store.selectedFocusGroups.insert(name) }
                else { store.selectedFocusGroups.remove(name) }
            }
        )
    }

    private func copyReview(_ groups: [ProcessGroup]) {
        let text = groups.map { "\($0.name) — \(DisplayFormat.bytes($0.residentBytes))" }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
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

struct PatternsView: View {
    @EnvironmentObject private var store: MemoryStore
    @State private var confirmClear = false

    private var recentEpisodes: [PressureEpisode] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? .distantPast
        return store.episodes.filter { $0.startedAt >= cutoff }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Local Work Patterns")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.pulseText)
                    Text("Pressure episodes are stored only in this Mac’s Application Support folder.")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.pulseMuted)
                }
                Spacer()
                Button("Clear History", role: .destructive) { confirmClear = true }
                    .buttonStyle(.bordered)
                    .disabled(store.episodes.isEmpty)
            }
            HStack(spacing: 12) {
                PatternMetric(value: "\(recentEpisodes.count)", title: "Episodes · 7 days")
                PatternMetric(value: ProductivityFormat.duration(recentEpisodes.reduce(0) { $0 + $1.duration }), title: "Elevated · 7 days")
                PatternMetric(value: "\(store.episodes.count)", title: "Saved locally")
            }
            if store.episodes.isEmpty {
                Spacer()
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 30))
                    .foregroundStyle(Color.pulseFaint)
                Text("No completed pressure episodes yet")
                    .font(.system(size: 13, weight: .medium))
                Text("When warning or critical pressure returns to normal, its duration, peak, and largest workloads will appear here.")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.pulseMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                Spacer()
            } else {
                List(store.episodes) { episode in
                    HStack(spacing: 12) {
                        Image(systemName: episode.pressure.symbol)
                            .foregroundStyle(episode.pressure.color)
                            .frame(width: 28, height: 28)
                            .background(episode.pressure.color.opacity(0.08))
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(episode.startedAt, format: .dateTime.day().month().hour().minute())
                                .font(.system(size: 11, weight: .medium))
                            Text(episode.topGroupNames.joined(separator: " · "))
                                .font(.system(size: 8))
                                .foregroundStyle(Color.pulseMuted)
                                .lineLimit(1)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(ProductivityFormat.duration(episode.duration)).font(.system(size: 10, weight: .medium))
                            Text("\(Int(episode.peakUsedPercent.rounded()))% peak RAM").font(.system(size: 8)).foregroundStyle(Color.pulseMuted)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(Color.white.opacity(0.05))
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.black.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .confirmationDialog("Delete all locally stored pressure episodes?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive, action: store.clearEpisodes)
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct PatternMetric: View {
    let value: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value).font(.system(size: 20, weight: .medium, design: .rounded))
            Text(title).font(.system(size: 9)).foregroundStyle(Color.pulseMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseCard()
    }
}

enum ProductivityFormat {
    static func duration(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded()))
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3_600 { return "\(seconds / 60)m \(seconds % 60)s" }
        return "\(seconds / 3_600)h \((seconds % 3_600) / 60)m"
    }
}
