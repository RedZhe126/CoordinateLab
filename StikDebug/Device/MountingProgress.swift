//
//  MountingProgress.swift
//  StikDebug
//

import Foundation
import idevice

final class MountingProgress: ObservableObject {
    static let shared = MountingProgress()

    @Published private(set) var mountProgress: Double = 0.0
    @Published private(set) var mountingThread: Thread?
    @Published private(set) var coolisMounted: Bool = false
    @Published private(set) var lastErrorMessage: String?

    private init() {}

    func checkforMounted() {
        DispatchQueue.global(qos: .utility).async {
            let mounted = isMounted()
            DispatchQueue.main.async {
                self.coolisMounted = mounted
            }
        }
    }

    func progressCallback(progress: size_t, total: size_t, context: UnsafeMutableRawPointer?) {
        let percentage = Double(progress) / Double(total) * 100.0
        DispatchQueue.main.async {
            self.mountProgress = percentage
        }
    }

    func pubMount() {
        mount()
    }

    private func mount() {
        guard TunnelManager.shared.isConnected else {
            lastErrorMessage = "等待 LocalDevVPN 建立裝置路由。"
            return
        }

        guard mountingThread == nil else {
            return
        }

        let thread = Thread { [weak self] in
            guard let self else { return }
            let currentlyMounted = isMounted()
            guard !currentlyMounted else {
                DispatchQueue.main.async {
                    self.coolisMounted = true
                    self.lastErrorMessage = nil
                    self.mountingThread = nil
                }
                return
            }

            guard isPairing(), TunnelManager.shared.isConnected else {
                DispatchQueue.main.async {
                    self.lastErrorMessage = "裝置尚未連線，請重新開啟 LocalDevVPN。"
                    self.mountingThread = nil
                }
                return
            }

            let mountError = mountPersonalDDI(
                imagePath: URL.documentsDirectory.appendingPathComponent("DDI/Image.dmg").path,
                trustcachePath: URL.documentsDirectory.appendingPathComponent("DDI/Image.dmg.trustcache").path,
                manifestPath: URL.documentsDirectory.appendingPathComponent("DDI/BuildManifest.plist").path
            )

            DispatchQueue.main.async {
                if let mountError {
                    let lowercased = mountError.lowercased()
                    if lowercased.contains("no route") || lowercased.contains("network is unreachable") {
                        self.lastErrorMessage = "LocalDevVPN 路由中斷，請重新連線後再試。"
                        markTunnelDisconnected()
                    } else {
                        self.lastErrorMessage = "開發者映像尚未就緒，請保持解鎖後重試。"
                    }
                } else {
                    self.coolisMounted = true
                    self.lastErrorMessage = nil
                    self.checkforMounted()
                }
                self.mountingThread = nil
            }
        }

        thread.qualityOfService = .background
        thread.name = "mounting"
        thread.start()
        mountingThread = thread
    }
}

func isPairing() -> Bool {
    let pairingPath = PairingFileStore.prepareURL().path
    var pairingFile: RpPairingFileHandle?
    let error = rp_pairing_file_read(pairingPath, &pairingFile)
    if error != nil {
        return false
    }
    rp_pairing_file_free(pairingFile)
    return true
}
