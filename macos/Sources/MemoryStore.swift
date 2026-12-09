import Combine
import Foundation

@MainActor
final class MemoryStore: ObservableObject {
    @Published private(set) var snapshot: SystemSnapshot?
    @Published private(set) var history: [HistoryPoint] = []
    @Published var isPaused = false
    @Published var isExpanded = false {
        didSet { expansionHandler?(isExpanded) }
    }

    var expansionHandler: ((Bool) -> Void)?
    private var samplingTask: Task<Void, Never>?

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
    }
}
