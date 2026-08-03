//
//  AppBootstrapper.swift
//  StikDebug
//

import Foundation
import ObjectiveC.runtime
import UIKit

enum AppBootstrapper {
    static func configure() {
        registerDefaultSettings()
        _ = TunnelManager.shared
        _ = SimulationNotificationManager.shared
        NetworkPathMonitor.shared.start()
        SimulationNotificationManager.shared.requestAuthorizationIfNeeded()
        applyDocumentPickerCopyWorkaround()
    }

    private static func registerDefaultSettings() {
        UserDefaults.standard.register(defaults: [
            "keepAliveLocation": true
        ])
    }

    private static func applyDocumentPickerCopyWorkaround() {
        let fixedSelector = NSSelectorFromString("fix_initForOpeningContentTypes:asCopy:")
        let originalSelector = #selector(UIDocumentPickerViewController.init(forOpeningContentTypes:asCopy:))

        guard let fixedMethod = class_getInstanceMethod(UIDocumentPickerViewController.self, fixedSelector),
              let originalMethod = class_getInstanceMethod(UIDocumentPickerViewController.self, originalSelector) else {
            return
        }

        method_exchangeImplementations(originalMethod, fixedMethod)
    }
}
