import Darwin
import Foundation
import Network

@MainActor
final class DeviceConnectionService: ObservableObject {
    enum TunnelStatus: Equatable {
        case checking
        case connected
        case disconnected(String)
    }

    static let shared = DeviceConnectionService()

    @Published private(set) var tunnelStatus: TunnelStatus = .checking
    @Published private(set) var pairingStatus: PairingFileStore.Status = .missing

    private let queue = DispatchQueue(label: "com.coordinatelab.localdevvpn-probe", qos: .utility)
    private let pathMonitor = NWPathMonitor()
    private var connection: NWConnection?
    private var probeToken = UUID()
    private var isMonitoring = false

    private init() {}

    func startMonitoring() {
        guard !isMonitoring else {
            refresh()
            return
        }
        isMonitoring = true

        pathMonitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        pathMonitor.start(queue: queue)
        refresh()
    }

    func refresh() {
        pairingStatus = PairingFileStore.synchronize()
        probeLocalDevVPN()
    }

    // 10.7.0.1 is LocalDevVPN's peer address. Its own utun address must never be
    // the target: that connection stays on the iPhone and Remote Pairing
    // rejects it as local (ECONNRESET, "connection reset by peer").
    static let candidateIPs: [String] = ["10.7.0.1", "10.7.1.1"]
    static let candidatePorts: [UInt16] = [49152, 49153, 49154, 49155]
    nonisolated(unsafe) static var activeIP: String = "10.7.0.1"
    nonisolated(unsafe) static var activePort: UInt16 = 49152
    /// Ports the tunnel tries, best first: manual override, then the port
    /// Bonjour reported for this iPhone, then the pre-iOS 27 defaults.
    nonisolated(unsafe) static var tunnelPorts: [UInt16] = candidatePorts
    private var lastProbeDate = Date.distantPast

    /// Called after a tunnel failure: the Remote Pairing port may have moved
    /// (it changes when iOS restarts the service), so look it up again.
    func rediscoverIfStale() {
        guard tunnelStatus != .checking,
              Date().timeIntervalSince(lastProbeDate) > 20 else { return }
        refresh()
    }

    private func probeLocalDevVPN() {
        connection?.cancel()
        let token = UUID()
        probeToken = token
        tunnelStatus = .checking
        lastProbeDate = Date()

        // A bare TCP handshake is not proof of LocalDevVPN: without the VPN the
        // 10.7.x.x probe leaves through Wi-Fi, cellular or another VPN, and a
        // proxy there can accept it. Only probe addresses a tunnel really owns.
        guard Self.hasTunnelInterface() else {
            tunnelStatus = .disconnected("LocalDevVPN 尚未連線（找不到 VPN 介面）")
            return
        }
        let routedIPs = Self.candidateIPs.filter(Self.isUsableTarget)
        guard !routedIPs.isEmpty else {
            tunnelStatus = .disconnected("LocalDevVPN 的位址設定與本機重複，請在 LocalDevVPN 還原預設值")
            return
        }

        Task { [weak self] in
            let discoveredPort = await RemotePairingPortDiscovery.discover()
            var ports: [UInt16] = []
            for port in [RemotePairingPortDiscovery.manualPort, discoveredPort].compactMap({ $0 }) + Self.candidatePorts
            where !ports.contains(port) {
                ports.append(port)
            }
            guard let self, self.probeToken == token else { return }
            Self.tunnelPorts = ports

            var lastErrorMsg = ""
            for ip in routedIPs {
                for portNumber in ports {
                    if Task.isCancelled { return }
                    let result = await self.testTarget(ip: ip, port: portNumber, token: token)
                    if result.isUp {
                        guard self.probeToken == token else { return }
                        Self.activeIP = ip
                        Self.activePort = portNumber
                        self.tunnelStatus = .connected
                        return
                    }
                    if let err = result.errorMessage, lastErrorMsg.isEmpty {
                        // Report the most likely port, not the last fallback.
                        lastErrorMsg = "\(ip):\(portNumber) [\(err)]"
                    }
                }
            }

            guard self.probeToken == token else { return }
            let detail = lastErrorMsg.isEmpty ? "連線超時" : lastErrorMsg
            self.tunnelStatus = .disconnected("無法連線: \(detail)")
        }
    }

    private func testTarget(ip: String, port: UInt16, token: UUID) async -> (isUp: Bool, errorMessage: String?) {
        await withCheckedContinuation { continuation in
            let endpoint = NWEndpoint.Port(rawValue: port)!
            let conn = NWConnection(host: NWEndpoint.Host(ip), port: endpoint, using: .tcp)
            var resumed = false

            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if !resumed {
                        resumed = true
                        // Only a handshake that went through a VPN interface
                        // counts; Wi-Fi, cellular or a proxy can answer too.
                        let viaTunnel = conn.currentPath?.availableInterfaces.contains {
                            $0.type == .other || $0.name.hasPrefix("utun")
                        } ?? false
                        conn.cancel()
                        continuation.resume(returning: viaTunnel ? (true, nil) : (false, "未經過 VPN"))
                    }
                case .failed(let error):
                    if !resumed {
                        resumed = true
                        conn.cancel()
                        continuation.resume(returning: (false, Self.readableMessage(for: error)))
                    }
                case .cancelled:
                    if !resumed {
                        resumed = true
                        continuation.resume(returning: (false, "cancelled"))
                    }
                default:
                    break
                }
            }

            conn.start(queue: queue)

            queue.asyncAfter(deadline: .now() + 0.8) {
                if !resumed {
                    resumed = true
                    conn.cancel()
                    continuation.resume(returning: (false, "超時"))
                }
            }
        }
    }

    /// Whether any VPN tunnel interface (utun) on this iPhone has an IPv4
    /// address. iOS's own utun interfaces carry only IPv6 link-local addresses.
    nonisolated static func hasTunnelInterface() -> Bool {
        ipv4Interfaces().contains { $0.name.hasPrefix("utun") }
    }

    /// A target is usable unless it is one of this iPhone's own addresses, such
    /// as LocalDevVPN's utun address: connecting there never leaves the device.
    nonisolated static func isUsableTarget(_ ip: String) -> Bool {
        !ipv4Interfaces().contains { $0.address == ip }
    }

    nonisolated private static func ipv4Interfaces() -> [(name: String, address: String)] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }

        var result: [(name: String, address: String)] = []
        for interface in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let address = interface.pointee.ifa_addr,
                  address.pointee.sa_family == sa_family_t(AF_INET) else { continue }
            var value = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &value, &buffer, socklen_t(buffer.count)) != nil else { continue }
            result.append((String(cString: interface.pointee.ifa_name), String(cString: buffer)))
        }
        return result
    }

    nonisolated private static func readableMessage(for error: NWError) -> String {
        if case .posix(let code) = error, code == .EHOSTUNREACH {
            return "路由不存在（No route to host）"
        }
        if case .posix(let code) = error, code == .ECONNREFUSED {
            return "連線被拒絕（Port 未開啟）"
        }
        return error.localizedDescription
    }
}
