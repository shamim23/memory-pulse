import Foundation
import UserNotifications

@MainActor
final class NotificationController {
    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    func sendPressureAlert(snapshot: SystemSnapshot, duration: TimeInterval, focusSession: FocusSession?) {
        let content = UNMutableNotificationContent()
        content.title = snapshot.memory.pressure == .critical
            ? "Memory pressure has stayed critical"
            : "Memory pressure has stayed elevated"
        let relevantGroups = snapshot.groups.filter { group in
            guard let focusSession else { return true }
            return !focusSession.keptGroups.contains(group.name)
        }
        let names = relevantGroups.prefix(3).map(\.name).joined(separator: ", ")
        let seconds = Int(duration.rounded())
        content.body = names.isEmpty
            ? "Pressure has been high for \(seconds)s. Open Memory Pulse to review your workloads."
            : "High for \(seconds)s. Review \(names) before your Mac slows down further."
        let request = UNNotificationRequest(
            identifier: "memory-pulse-sustained-pressure",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
