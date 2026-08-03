//
//  TunnelManager.swift
//  StikDebug
//

import Foundation

final class TunnelManager: ObservableObject {
    static let shared = TunnelManager()

    @Published private(set) var isConnected = false
    @Published private(set) var isStarting = false
    @Published private(set) var lastConnectionError: String?
    private var reconnectAfterCurrentStart = false
    private var pathChangeWorkItem: DispatchWorkItem?
    private var networkPathObserver: NSObjectProtocol?
    private var networkIsReachable = true

    private init() {
        networkPathObserver = NotificationCenter.default.addObserver(
            forName: .networkPathDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let snapshot = notification.object as? NetworkPathMonitor.Snapshot else {
                return
            }
            self?.networkPathDidChange(snapshot)
        }
    }

    deinit {
        if let networkPathObserver {
            NotificationCenter.default.removeObserver(networkPathObserver)
        }
    }

    func markDisconnected() {
        runOnMain {
            self.isConnected = false
        }
    }

    func start(showErrorUI: Bool = true, forceReconnect: Bool = false) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async {
                self.start(showErrorUI: showErrorUI, forceReconnect: forceReconnect)
            }
            return
        }

        let pairingFileURL = PairingFileStore.prepareURL()
        guard FileManager.default.fileExists(atPath: pairingFileURL.path) else {
            isConnected = false
            return
        }

        guard !isStarting else {
            if forceReconnect {
                reconnectAfterCurrentStart = true
            }
            return
        }

        isStarting = true
        lastConnectionError = nil

        DispatchQueue.global(qos: .userInteractive).async { [showErrorUI, forceReconnect] in
            if forceReconnect {
                JITEnableContext.shared.invalidateTunnel()
            }
            let result = self.connectWithRetry()

            DispatchQueue.main.async {
                self.finishStart(result, showErrorUI: showErrorUI)
            }
        }
    }

    private func finishStart(_ result: Result<Void, NSError>, showErrorUI: Bool) {
        isStarting = false
        let shouldReconnect = reconnectAfterCurrentStart
        reconnectAfterCurrentStart = false

        switch result {
        case .success:
            if networkIsReachable {
                isConnected = true
                lastConnectionError = nil
                LogManager.shared.addInfoLog("Tunnel connected successfully")
                mountDeveloperDiskImageIfNeeded()
            } else {
                isConnected = false
                LogManager.shared.addWarningLog("Tunnel result discarded because the network is unavailable")
            }
        case .failure(let error):
            isConnected = false
            lastConnectionError = connectionStatusMessage(for: error)
            handleStartFailure(error, showErrorUI: showErrorUI && !shouldReconnect)
        }

        if shouldReconnect {
            LogManager.shared.addInfoLog("Rebuilding tunnel after network path changed during connection")
            start(showErrorUI: false, forceReconnect: true)
        }
    }

    private func connectWithRetry(maxAttempts: Int = 3) -> Result<Void, NSError> {
        var lastError = NSError(
            domain: "StikDebug",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "Tunnel connection failed"]
        )

        for attempt in 1...maxAttempts {
            do {
                try JITEnableContext.shared.startTunnel()
                if attempt > 1 {
                    LogManager.shared.addInfoLog("Tunnel connected on retry \(attempt) of \(maxAttempts)")
                }
                return .success(())
            } catch {
                lastError = error as NSError
                guard attempt < maxAttempts, shouldRetry(lastError) else {
                    break
                }

                let delay = 0.75 * Double(attempt)
                LogManager.shared.addWarningLog(
                    "Tunnel attempt \(attempt) of \(maxAttempts) failed; retrying in \(String(format: "%.2f", delay)) seconds"
                )
                Thread.sleep(forTimeInterval: delay)
            }
        }

        return .failure(lastError)
    }

    private func shouldRetry(_ error: NSError) -> Bool {
        ![-9, -17, -18].contains(error.code)
    }

    private func networkPathDidChange(_ snapshot: NetworkPathMonitor.Snapshot) {
        pathChangeWorkItem?.cancel()
        networkIsReachable = snapshot.isReachable

        guard snapshot.isReachable else {
            isConnected = false
            DispatchQueue.global(qos: .utility).async {
                JITEnableContext.shared.invalidateTunnel()
            }
            return
        }

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else {
                return
            }
            LogManager.shared.addInfoLog(
                "Reconnecting tunnel for new network path: \(snapshot.logDescription)"
            )
            self.isConnected = false
            self.start(showErrorUI: false, forceReconnect: true)
        }
        pathChangeWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }

    private func mountDeveloperDiskImageIfNeeded() {
        let trustcachePath = URL.documentsDirectory.appendingPathComponent("DDI/Image.dmg.trustcache").path
        guard FileManager.default.fileExists(atPath: trustcachePath),
              !MountingProgress.shared.coolisMounted,
              MountingProgress.shared.mountingThread == nil else {
            return
        }
        MountingProgress.shared.pubMount()
    }

    private func handleStartFailure(_ error: NSError, showErrorUI: Bool) {
        LogManager.shared.addErrorLog(tunnelConnectionLogMessage(for: error))
        guard showErrorUI else {
            return
        }

        if error.code == -9 {
            handleInvalidPairingFile()
            return
        }

        showAlert(
            title: "Connection Error",
            message: tunnelConnectionAlertMessage(for: error),
            showOk: false,
            showTryAgain: true
        ) { shouldTryAgain in
            if shouldTryAgain {
                startTunnelInBackground()
            }
        }
    }

    private func handleInvalidPairingFile() {
        LogManager.shared.addInfoLog("Pairing file reported invalid; keeping existing file")

        showAlert(
            title: "Invalid Pairing File",
            message: "The pairing file may be invalid or expired. You can import a new pairing file to replace it.",
            showOk: true,
            showTryAgain: false,
            primaryButtonText: "Select New File"
        ) { _ in
            NotificationCenter.default.post(name: NSNotification.Name("ShowPairingFilePicker"), object: nil)
        }
    }

    private func runOnMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}

private func connectionStatusMessage(for error: NSError) -> String {
    let message = error.localizedDescription.lowercased()
    if message.contains("no route") || message.contains("network is unreachable") {
        return "LocalDevVPN 尚未建立裝置路由。請重新開啟 VPN 後再試。"
    }
    if message.contains("timed out") || message.contains("timeout") {
        return "連線逾時。請保持 iPhone 解鎖，並確認 LocalDevVPN 已連線。"
    }
    if error.code == -9 {
        return "配對檔已失效，請重新匯入。"
    }
    return "無法連接裝置。請重新開啟 LocalDevVPN 後再試。"
}

func startTunnelInBackground(showErrorUI: Bool = true) {
    TunnelManager.shared.start(showErrorUI: showErrorUI)
}

func markTunnelDisconnected() {
    TunnelManager.shared.markDisconnected()
}

private func tunnelConnectionLogMessage(for error: NSError) -> String {
    let target = "\(DeviceConnectionContext.targetIPAddress):49152"
    return "Tunnel connection failed for \(target): \(error.localizedDescription) (Domain: \(error.domain), Code: \(error.code), Raw: \(String(describing: error)))"
}

private func tunnelConnectionAlertMessage(for error: NSError) -> String {
    let targetIP = DeviceConnectionContext.targetIPAddress
    let rawMessage = error.localizedDescription
    let lowercasedMessage = rawMessage.lowercased()

    let likelyCause: String
    let recoverySteps: [String]

    if error.code == 48 || lowercasedMessage.contains("address already in use") || lowercasedMessage.contains("port already in use") {
        likelyCause = "A port needed for the tunnel is already in use."
        recoverySteps = [
            "Close other JIT, debugging, proxy, or VPN apps that may be using the tunnel.",
            "Disconnect and reconnect LocalDevVPN.",
            "Restart StikDebug, then try again.",
            "If it keeps happening, reboot the device to clear the stuck port."
        ]
    } else if error.code == 54 || lowercasedMessage.contains("connection reset") {
        likelyCause = "The device or VPN closed the tunnel connection before setup finished."
        recoverySteps = [
            "Open LocalDevVPN and confirm the VPN is connected.",
            "Make sure LocalDevVPN is using the default \(DeviceConnectionContext.defaultTargetIPAddress) address.",
            "Reconnect your current network and LocalDevVPN, then try again.",
            "If this keeps happening, select a fresh pairing file."
        ]
    } else if error.code == -18 || lowercasedMessage.contains("parse target ip") {
        likelyCause = "The configured target IP address is not valid."
        recoverySteps = [
            "Open Settings and check the target IP address.",
            "Use the default \(DeviceConnectionContext.defaultTargetIPAddress)."
        ]
    } else if lowercasedMessage.contains("timed out") || lowercasedMessage.contains("timeout") {
        likelyCause = "The app could not reach the device before the connection timed out."
        recoverySteps = [
            "Confirm Wi-Fi or cellular data is available and LocalDevVPN is connected.",
            "Wake and unlock the target device.",
            "Confirm LocalDevVPN is exposing the device at \(targetIP)."
        ]
    } else if lowercasedMessage.contains("network is unreachable") || lowercasedMessage.contains("no route") {
        likelyCause = "The VPN route to the device is not available."
        recoverySteps = [
            "Disconnect and reconnect LocalDevVPN.",
            "Confirm iOS shows the VPN indicator.",
            "Toggle Airplane Mode, then enable cellular data and LocalDevVPN again."
        ]
    } else if error.code == 61 || lowercasedMessage.contains("connection refused") {
        likelyCause = "Remote Pairing refused the connection on the current network path."
        recoverySteps = [
            "Confirm cellular data or Wi-Fi is working and LocalDevVPN is connected.",
            "Disconnect and reconnect LocalDevVPN, then use Try Again.",
            "If iOS still rejects a cellular-only connection, use Wi-Fi or a personal hotspot as a fallback."
        ]
    } else {
        likelyCause = "The tunnel could not be created."
        recoverySteps = [
            "Confirm Wi-Fi or cellular data is available and LocalDevVPN is connected.",
            "Wake and unlock the target device.",
            "Reconnect LocalDevVPN, then try again."
        ]
    }

    let steps = recoverySteps.enumerated()
        .map { "\($0.offset + 1). \($0.element)" }
        .joined(separator: "\n")

    return """
    \(likelyCause)

    Target: \(targetIP):49152
    Expected LocalDevVPN IP: \(DeviceConnectionContext.defaultTargetIPAddress)

    Try this:
    \(steps)

    Technical details:
    Code \(error.code): \(rawMessage)
    """
}
