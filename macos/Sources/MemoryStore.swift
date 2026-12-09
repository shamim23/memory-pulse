import Combine
import Foundation

@MainActor
final class MemoryStore: ObservableObject {
    @Published private(set) var snapshot: SystemSnapshot?
    @Published private(set) var history: [HistoryPoint] = []
    @Published private(set) var episodes: [PressureEpisode] = []
    @Published private(set) var pressureStartedAt: Date?
    @Published private(set) var focusSession: FocusSession?
    @Published var selectedFocusGroups: Set<String> = []
    @Published var isPaused = false
    @Published var alertsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(alertsEnabled, forKey: "pressureAlertsEnabled")
            if alertsEnabled {
                notificationPermissionHandler?()
            } else {
                pressureNotificationSent = false
            }
        }
    }
    @Published var isExpanded = false {
        didSet { expansionHandler?(isExpanded) }
    }

    var expansionHandler: ((Bool) -> Void)?
    var sustainedPressureHandler: ((SystemSnapshot, TimeInterval) -> Void)?
    var notificationPermissionHandler: (() -> Void)?
    private var samplingTask: Task<Void, Never>?
    private var activeEpisode: PressureEpisode?
    private var pressureNotificationSent = false
    private let alertDelay: TimeInterval = 45
    private let episodesURL: URL

    init() {
        alertsEnabled = UserDefaults.standard.object(forKey: "pressureAlertsEnabled") as? Bool ?? true
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Memory Pulse", isDirectory: true)
        episodesURL = directory.appendingPathComponent("pressure-episodes.json")
        loadEpisodes()
    }

    func refresh() {
        guard !isPaused, samplingTask == nil else { return }
        samplingTask = Task {
            let nextSnapshot = await Task.detached(priority: .utility) {
                SystemSampler.sample()
            }.value
            apply(nextSnapshot)
            samplingTask = nil
        }
    }

    func togglePause() {
        isPaused.toggle()
        if !isPaused { refresh() }
    }

    func startFocusSession() {
        guard !selectedFocusGroups.isEmpty else { return }
        focusSession = FocusSession(startedAt: Date(), keptGroups: selectedFocusGroups)
    }

    func endFocusSession() {
        focusSession = nil
    }

    func clearEpisodes() {
        episodes = []
        activeEpisode = nil
        pressureStartedAt = nil
        pressureNotificationSent = false
        try? FileManager.default.removeItem(at: episodesURL)
    }

    func finishPressureEpisode() {
        guard var episode = activeEpisode else { return }
        episode.endedAt = Date()
        appendEpisode(episode)
        activeEpisode = nil
    }

    private func apply(_ snapshot: SystemSnapshot) {
        self.snapshot = snapshot
        history.append(HistoryPoint(
            timestamp: snapshot.memory.timestamp,
            usedPercent: snapshot.memory.usedPercent,
            pressure: snapshot.memory.pressure
        ))
        if history.count > 1_200 {
            history.removeFirst(history.count - 1_200)
        }
        updatePressure(snapshot)
    }

    private func updatePressure(_ snapshot: SystemSnapshot) {
        let pressure = snapshot.memory.pressure
        let now = snapshot.memory.timestamp
        guard pressure == .warning || pressure == .critical else {
            pressureStartedAt = nil
            pressureNotificationSent = false
            finishPressureEpisode()
            return
        }

        if pressureStartedAt == nil {
            pressureStartedAt = now
            pressureNotificationSent = false
            activeEpisode = PressureEpisode(
                id: UUID(),
                startedAt: now,
                endedAt: nil,
                peakPressureLevel: pressure.rawValue,
                peakUsedPercent: snapshot.memory.usedPercent,
                peakSwapUsed: snapshot.memory.swapUsed,
                topGroupNames: Array(snapshot.groups.prefix(5).map(\.name))
            )
        }
        if var episode = activeEpisode {
            if snapshot.memory.usedPercent >= episode.peakUsedPercent {
                episode.peakUsedPercent = snapshot.memory.usedPercent
                episode.peakSwapUsed = snapshot.memory.swapUsed
                episode.topGroupNames = Array(snapshot.groups.prefix(5).map(\.name))
            }
            episode.peakPressureLevel = max(episode.peakPressureLevel, pressure.rawValue)
            activeEpisode = episode
        }

        let duration = now.timeIntervalSince(pressureStartedAt ?? now)
        if alertsEnabled && duration >= alertDelay && !pressureNotificationSent {
            sustainedPressureHandler?(snapshot, duration)
            pressureNotificationSent = true
        }
    }

    private func appendEpisode(_ episode: PressureEpisode) {
        episodes.append(episode)
        episodes.sort { $0.startedAt > $1.startedAt }
        if episodes.count > 100 {
            episodes = Array(episodes.prefix(100))
        }
        saveEpisodes()
    }

    private func loadEpisodes() {
        guard let data = try? Data(contentsOf: episodesURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        episodes = (try? decoder.decode([PressureEpisode].self, from: data)) ?? []
    }

    private func saveEpisodes() {
        do {
            let directory = episodesURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(episodes).write(to: episodesURL, options: .atomic)
        } catch {
            FileHandle.standardError.write(Data("Could not save local pressure history: \(error)\n".utf8))
        }
    }
}
