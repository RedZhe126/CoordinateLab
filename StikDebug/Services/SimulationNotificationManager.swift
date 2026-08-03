import Foundation
import UserNotifications

final class SimulationNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = SimulationNotificationManager()

    private let center = UNUserNotificationCenter.current()

    private override init() {
        super.init()
        center.delegate = self
    }

    func requestAuthorizationIfNeeded() {
        center.getNotificationSettings { [weak self] settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            self?.center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    func notifySimulationEnded(reason: String) {
        let content = UNMutableNotificationContent()
        content.title = "定位模擬已結束"
        content.body = reason
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "simulation-ended-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
