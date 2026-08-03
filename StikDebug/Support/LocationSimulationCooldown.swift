//
//  LocationSimulationCooldown.swift
//  StikDebug
//

import Foundation

enum LocationSimulationCooldown {
    static let endTimestampKey = "locationSimulationCooldownEndTimestamp"
    static let duration: TimeInterval = 60

    @discardableResult
    static func start() -> TimeInterval {
        let endTimestamp = Date().addingTimeInterval(duration).timeIntervalSince1970
        UserDefaults.standard.set(endTimestamp, forKey: endTimestampKey)
        return endTimestamp
    }
}
