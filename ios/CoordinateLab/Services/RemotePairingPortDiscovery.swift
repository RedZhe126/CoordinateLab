import Darwin
import Foundation

/// Finds this iPhone's own Remote Pairing port over Bonjour. Since iOS 27 the
/// service no longer stays on 49152; it advertises `_remotepairing._tcp` on a
/// dynamic port (for example 52107), so a fixed port list fails with
/// `connect: device socket io failed`.
@MainActor
final class RemotePairingPortDiscovery: NSObject, @preconcurrency NetServiceBrowserDelegate, @preconcurrency NetServiceDelegate {
    nonisolated static let manualPortKey = "RemotePairingPortOverride"

    /// A port typed in Settings, used when Bonjour cannot see the service.
    nonisolated static var manualPort: UInt16? {
        let text = (UserDefaults.standard.string(forKey: manualPortKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let port = UInt16(text), port != 0 else { return nil }
        return port
    }

    static func discover(timeout: TimeInterval = 4) async -> UInt16? {
        await RemotePairingPortDiscovery().run(timeout: timeout)
    }

    private let browser = NetServiceBrowser()
    private let localAddresses = RemotePairingPortDiscovery.localAddresses()
    private var services: [NetService] = []
    private var resolvedPorts: [UInt16] = []
    private var continuation: CheckedContinuation<UInt16?, Never>?

    private func run(timeout: TimeInterval) async -> UInt16? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            browser.delegate = self
            browser.searchForServices(ofType: "_remotepairing._tcp.", inDomain: "local.")
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                guard let self else { return }
                // Nothing proved to be this iPhone. A single advertiser on the
                // network is almost certainly this device; several are ambiguous.
                finish(Set(resolvedPorts).count == 1 ? resolvedPorts.first : nil)
            }
        }
    }

    private func finish(_ port: UInt16?) {
        guard let continuation else { return }
        self.continuation = nil
        browser.stop()
        services.forEach { $0.stop() }
        services.removeAll()
        continuation.resume(returning: port)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        services.append(service)
        service.delegate = self
        service.resolve(withTimeout: 3)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        finish(nil)
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        guard (1...65_535).contains(sender.port) else { return }
        let port = UInt16(sender.port)
        resolvedPorts.append(port)
        // Other iPhones on the same Wi-Fi advertise the same service type.
        // Only an advertisement carrying one of our own addresses is ours.
        let addresses = (sender.addresses ?? []).compactMap(Self.ipString(from:))
        if addresses.contains(where: localAddresses.contains) {
            finish(port)
        }
    }

    private static func localAddresses() -> Set<String> {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        var result = Set<String>()
        for interface in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let address = interface.pointee.ifa_addr,
                  let text = ipString(from: address) else { continue }
            result.insert(text)
        }
        return result
    }

    private static func ipString(from data: Data) -> String? {
        data.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress,
                  buffer.count >= MemoryLayout<sockaddr>.size else { return nil }
            return ipString(from: base.assumingMemoryBound(to: sockaddr.self))
        }
    }

    private static func ipString(from address: UnsafePointer<sockaddr>) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        switch Int32(address.pointee.sa_family) {
        case AF_INET:
            var value = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            guard inet_ntop(AF_INET, &value, &buffer, socklen_t(buffer.count)) != nil else { return nil }
        case AF_INET6:
            var value = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
            // getifaddrs embeds the interface scope in bytes 2–3 of link-local
            // addresses; Bonjour does not. Clear it so both forms compare equal.
            withUnsafeMutableBytes(of: &value) { bytes in
                if bytes[0] == 0xFE, bytes[1] & 0xC0 == 0x80 {
                    bytes[2] = 0
                    bytes[3] = 0
                }
            }
            guard inet_ntop(AF_INET6, &value, &buffer, socklen_t(buffer.count)) != nil else { return nil }
        default:
            return nil
        }
        return String(cString: buffer)
    }
}
