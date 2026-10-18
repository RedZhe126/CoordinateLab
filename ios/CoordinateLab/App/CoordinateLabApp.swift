import SwiftUI
import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@main
struct CoordinateLabApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var adMob = AdMobService.shared
    @StateObject private var deviceConnection = DeviceConnectionService.shared
    @StateObject private var backgroundLocation = BackgroundLocationService.shared

    var body: some Scene {
        WindowGroup {
            SimulatorView()
                .environmentObject(adMob)
                .environmentObject(deviceConnection)
                .environmentObject(backgroundLocation)
                .task {
                    adMob.prepare()
                    deviceConnection.startMonitoring()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        deviceConnection.refresh()
                    }
                }
        }
    }
}
