import CoreLocation
import Darwin
import Foundation
import IDevice

final class DeviceLocationService: @unchecked Sendable {
    static let shared = DeviceLocationService()

    private let queue = DispatchQueue(label: "com.coordinatelab.device-location")
    private var adapter: OpaquePointer?
    private var handshake: OpaquePointer?
    private var remoteServer: OpaquePointer?
    private var locationClient: OpaquePointer?

    private init() {}

    func setLocation(_ coordinate: CLLocationCoordinate2D) async throws {
        guard CLLocationCoordinate2DIsValid(coordinate) else {
            throw DeviceLocationError.invalidCoordinate
        }

        var lastError: Error?
        // Locking the screen can briefly rebuild the active network path. During
        // that window LocalDevVPN may answer createListener before its port is
        // ready. Retry with backoff instead of treating that response as a stop.
        for delay in [0.0, 0.4, 0.8, 1.6, 3.2] {
            if delay > 0 {
                try Task.checkCancellation()
                try await Task.sleep(for: .seconds(delay))
            }
            do {
                try await perform { try self.send(coordinate) }
                return
            } catch {
                lastError = error
                guard error.isRetryableDeviceConnectionError else { throw error }
            }
        }
        throw lastError ?? DeviceLocationError.operationFailed(
            operation: "設定模擬定位",
            code: -1,
            detail: "連線暫時無回應"
        )
    }

    func clearLocation() async throws {
        try await perform {
            guard let locationClient = self.locationClient else { return }
            defer { self.disconnect() }
            try Self.check(
                location_simulation_clear(locationClient),
                operation: "停止模擬定位"
            )
        }
    }

    private func perform(_ operation: @escaping () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    try operation()
                    continuation.resume()
                } catch {
                    self.disconnect()
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func connectIfNeeded() throws {
        if locationClient != nil { return }

        guard PairingFileStore.synchronize() == .ready else {
            throw DeviceLocationError.missingPairingFile
        }
        guard DeviceConnectionService.hasTunnelInterface(),
              DeviceConnectionService.isUsableTarget(DeviceConnectionService.activeIP) else {
            throw DeviceLocationError.tunnelUnavailable
        }

        var pairingFile: OpaquePointer?
        try PairingFileStore.protectedURL.path.withCString { path in
            try Self.check(
                rp_pairing_file_read(path, &pairingFile),
                operation: "讀取 iloader 配對檔"
            )
        }
        guard let pairingFile else {
            throw DeviceLocationError.missingPairingFile
        }
        defer { rp_pairing_file_free(pairingFile) }

        // Manual override first (read live, so no re-probe is needed), then
        // the Bonjour-discovered port, then the pre-iOS 27 defaults.
        var uniquePorts: [UInt16] = []
        for port in [RemotePairingPortDiscovery.manualPort].compactMap({ $0 }) + DeviceConnectionService.tunnelPorts
        where !uniquePorts.contains(port) {
            uniquePorts.append(port)
        }
        let targetIP = DeviceConnectionService.activeIP

        var firstTunnelError: UnsafeMutablePointer<IdeviceFfiError>?
        var firstFailedPort: UInt16 = 0
        var connected = false

        for targetPort in uniquePorts {
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.stride)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = targetPort.bigEndian
            let parsed = targetIP.withCString {
                inet_pton(AF_INET, $0, &address.sin_addr)
            }
            guard parsed == 1 else {
                throw DeviceLocationError.invalidTunnelAddress
            }

            let tunnelError = "CoordinateLab".withCString { hostname in
                withUnsafePointer(to: &address) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        tunnel_create_rppairing(
                            $0,
                            socklen_t(MemoryLayout<sockaddr_in>.stride),
                            hostname,
                            pairingFile,
                            nil,
                            nil,
                            &adapter,
                            &handshake
                        )
                    }
                }
            }

            if let tunnelError {
                disconnect()
                if firstTunnelError == nil {
                    firstTunnelError = tunnelError
                    firstFailedPort = targetPort
                } else {
                    idevice_error_free(tunnelError)
                }
            } else {
                connected = true
                DeviceConnectionService.activePort = targetPort
                break
            }
        }

        if !connected {
            Task { @MainActor in DeviceConnectionService.shared.rediscoverIfStale() }
            if let firstTunnelError {
                // Show the endpoint so a wrong Remote Pairing port is visible.
                try Self.check(firstTunnelError, operation: "連接 LocalDevVPN 隧道（\(targetIP):\(firstFailedPort)）")
            }
        }
        if let pending = firstTunnelError, connected {
            idevice_error_free(pending)
        }

        try Self.check(
            remote_server_connect_rsd(adapter, handshake, &remoteServer),
            operation: DeviceLocationError.developerServiceOperation
        )
        try Self.check(
            location_simulation_new(remoteServer, &locationClient),
            operation: DeviceLocationError.locationServiceOperation
        )
    }

    private func send(_ coordinate: CLLocationCoordinate2D) throws {
        try connectIfNeeded()
        try Self.check(
            location_simulation_set(
                locationClient,
                coordinate.latitude,
                coordinate.longitude
            ),
            operation: "設定模擬定位"
        )
    }

    private func disconnect() {
        if let locationClient {
            location_simulation_free(locationClient)
            self.locationClient = nil
        }
        if let remoteServer {
            remote_server_free(remoteServer)
            self.remoteServer = nil
        }
        if let handshake {
            rsd_handshake_free(handshake)
            self.handshake = nil
        }
        if let adapter {
            adapter_free(adapter)
            self.adapter = nil
        }
    }

    private static func check(
        _ error: UnsafeMutablePointer<IdeviceFfiError>?,
        operation: String
    ) throws {
        guard let error else { return }
        let code = error.pointee.code
        let detail = error.pointee.message.map(String.init(cString:)) ?? "未知錯誤"
        idevice_error_free(error)
        throw DeviceLocationError.operationFailed(
            operation: operation,
            code: code,
            detail: detail
        )
    }
}

enum DeviceLocationError: LocalizedError {
    static let developerServiceOperation = "連接 iPhone 開發者服務"
    static let locationServiceOperation = "啟動定位模擬服務"

    case invalidCoordinate
    case invalidTunnelAddress
    case missingPairingFile
    case tunnelUnavailable
    case operationFailed(operation: String, code: Int32, detail: String)

    var errorDescription: String? {
        switch self {
        case .invalidCoordinate:
            "座標無效，請重新選擇地點。"
        case .invalidTunnelAddress:
            "LocalDevVPN 目標位址無效。"
        case .missingPairingFile:
            "找不到這台 iPhone 的配對檔，請先用 iloader Place In。"
        case .tunnelUnavailable:
            "LocalDevVPN 尚未連線，模擬定位無法套用到這台 iPhone。"
        case .operationFailed(let operation, let code, let detail):
            if operation.hasPrefix("連接 LocalDevVPN 隧道"),
               detail.localizedCaseInsensitiveContains("ConnectionReset") {
                // Pair-verify failed, the library fell back to a full pairing
                // and the iPhone dropped the connection: the device no longer
                // recognises this pairing file.
                "\(operation)失敗：這台 iPhone 不接受目前的配對檔。請用 iLoader 的「Delete Stored Pairing」刪除這台的舊配對，再重新 Place In。"
            } else if detail.contains("device socket io failed") {
                "\(operation)失敗（\(code)）：iPhone 的 Remote Pairing 服務沒有在這個埠回應。iOS 27 起埠號會變動，請保持 Wi-Fi 開啟讓 App 自動偵測，或到「設定 → 進階連線」手動填入埠號。"
            } else if detail.localizedCaseInsensitiveContains("No route to host") {
                "\(operation)失敗：LocalDevVPN 路由不存在，請重連 VPN 後再試。"
            } else if operation == Self.developerServiceOperation || operation == Self.locationServiceOperation {
                // The tunnel and pairing worked, so the developer services
                // themselves are missing: usually no Developer Disk Image.
                "\(operation)失敗（\(code)）：\(detail)。這台 iPhone 可能尚未掛載開發者磁碟映像（每次重新開機後都需要重新掛載）。"
            } else {
                "\(operation)失敗（\(code)）：\(detail)"
            }
        }
    }
}

extension Error {
    var isRetryableDeviceConnectionError: Bool {
        guard let error = self as? DeviceLocationError else { return false }
        switch error {
        case .operationFailed, .tunnelUnavailable: return true
        default: return false
        }
    }
}
