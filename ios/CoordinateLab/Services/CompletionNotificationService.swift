import UserNotifications

@MainActor
enum CompletionNotificationService {
    private static var lastInterruptionKey: String?
    private static var lastInterruptionDate = Date.distantPast

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])
    }

    static func sendFinished(destination: String) {
        send(
            identifierPrefix: "route-finished",
            title: "兩點移動已完成",
            body: "已抵達目的地：\(destination)"
        )
    }

    static func sendSinglePointFinished(target: String) {
        send(
            identifierPrefix: "single-finished",
            title: "單點模擬已結束",
            body: "已停止模擬位置：\(target)"
        )
    }

    static func sendRouteStopped() {
        send(
            identifierPrefix: "route-stopped",
            title: "兩點移動已結束",
            body: "路線模擬已停止，裝置將恢復實際定位。"
        )
    }

    static func sendInterrupted(error: Error) {
        sendInterrupted(message: error.localizedDescription)
    }

    static func sendInterrupted(message detail: String) {
        let now = Date()

        // One tunnel failure can be observed by both the foreground sender and
        // the keep-alive path. Suppress duplicate alerts for the same incident.
        guard detail != lastInterruptionKey ||
                now.timeIntervalSince(lastInterruptionDate) > 10 else { return }
        lastInterruptionKey = detail
        lastInterruptionDate = now

        send(
            identifierPrefix: "simulation-interrupted",
            title: "定位模擬異常中斷",
            body: interruptionMessage(for: detail)
        )
    }

    private static func interruptionMessage(for detail: String) -> String {
        if detail.localizedCaseInsensitiveContains("VPN") ||
            detail.localizedCaseInsensitiveContains("No route to host") ||
            detail.contains("10.7.0.1") {
            return "LocalDevVPN 連線已中斷，請重新連接 VPN 後再開始模擬。"
        }
        if detail.localizedCaseInsensitiveContains("配對檔") {
            return "iPhone 配對資料無法使用，請重新載入配對檔。"
        }
        return "\(detail) 請檢查網路、VPN 與 iPhone 連線。"
    }

    private static func send(identifierPrefix: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "\(identifierPrefix)-\(UUID().uuidString)",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )
        UNUserNotificationCenter.current().add(request)
    }
}
