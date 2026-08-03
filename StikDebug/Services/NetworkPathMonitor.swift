//
//  NetworkPathMonitor.swift
//  StikDebug
//

import Foundation
import Network

final class NetworkPathMonitor {
    static let shared = NetworkPathMonitor()

    struct Snapshot: Equatable {
        let isReachable: Bool
        let interfaceName: String
        let isExpensive: Bool
        let isConstrained: Bool

        var logDescription: String {
            let availability = isReachable ? "available" : "unavailable"
            return "\(interfaceName) (\(availability), expensive: \(isExpensive), constrained: \(isConstrained))"
        }
    }

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.example.coordinatelab.network-path", qos: .utility)
    private let lock = NSLock()
    private var isStarted = false
    private var lastSnapshot: Snapshot?

    private init() {}

    func start() {
        lock.lock()
        guard !isStarted else {
            lock.unlock()
            return
        }
        isStarted = true
        lock.unlock()

        monitor.pathUpdateHandler = { [weak self] path in
            self?.handle(path)
        }
        monitor.start(queue: queue)
    }

    private func handle(_ path: NWPath) {
        let snapshot = Snapshot(
            isReachable: path.status == .satisfied,
            interfaceName: interfaceName(for: path),
            isExpensive: path.isExpensive,
            isConstrained: path.isConstrained
        )

        lock.lock()
        let changed = snapshot != lastSnapshot
        lastSnapshot = snapshot
        lock.unlock()

        guard changed else {
            return
        }

        LogManager.shared.addInfoLog("Network path changed: \(snapshot.logDescription)")
        NotificationCenter.default.post(name: .networkPathDidChange, object: snapshot)
    }

    private func interfaceName(for path: NWPath) -> String {
        if path.usesInterfaceType(.cellular) {
            return "cellular"
        }
        if path.usesInterfaceType(.wifi) {
            return "Wi-Fi"
        }
        if path.usesInterfaceType(.wiredEthernet) {
            return "Ethernet"
        }
        if path.usesInterfaceType(.loopback) {
            return "loopback"
        }
        if path.usesInterfaceType(.other) {
            return "VPN/other"
        }
        return "unknown"
    }
}
