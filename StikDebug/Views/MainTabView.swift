import SwiftUI
import UIKit

struct MainTabView: View {
    @ObservedObject private var tunnel = TunnelManager.shared
    @ObservedObject private var mounting = MountingProgress.shared

    @State private var showPairingImporter = false
    @State private var pairingExists = FileManager.default.fileExists(
        atPath: PairingFileStore.prepareURL().path
    )
    @State private var importMessage: String?
    @State private var showLegalInformation = false

    var body: some View {
        NavigationStack {
            LocationSimulationView()
                .navigationTitle("Coordinate Lab")
                .safeAreaInset(edge: .top, spacing: 0) {
                    connectionBar
                }
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 7) {
                            Image("CoordinateLabMark")
                                .resizable()
                                .scaledToFill()
                                .frame(width: 25, height: 25)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Text("Coordinate Lab")
                                .font(.headline.weight(.semibold))
                        }
                    }
                }
        }
        .tint(Color(red: 0.08, green: 0.72, blue: 0.68))
        .fileImporter(
            isPresented: $showPairingImporter,
            allowedContentTypes: PairingFileStore.supportedContentTypes,
            allowsMultipleSelection: false
        ) { result in
            importPairingFile(result)
        }
        .sheet(isPresented: $showLegalInformation) {
            legalInformation
        }
        .onAppear {
            refreshConnection()
        }
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "coordinatelab" else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                tunnel.start(showErrorUI: false, forceReconnect: true)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pairingFileImported)) { _ in
            pairingExists = true
            tunnel.start(showErrorUI: false, forceReconnect: true)
        }
    }

    private var connectionBar: some View {
        HStack(spacing: 10) {
            statusSymbol

            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .font(.subheadline.weight(.semibold))
                Text(statusDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 6)

            if tunnel.isStarting || mounting.mountingThread != nil {
                ProgressView()
                    .controlSize(.small)
            } else if !pairingExists {
                Button("匯入配對檔") {
                    showPairingImporter = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } else if !tunnel.isConnected {
                Button("開啟 VPN") {
                    openLocalDevVPN()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } else if !mounting.coolisMounted {
                Button("重試") {
                    MountingProgress.shared.pubMount()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Button {
                showLegalInformation = true
            } label: {
                Image(systemName: "info.circle")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("授權與版本資訊")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Divider().opacity(0.5)
        }
    }

    private var legalInformation: some View {
        NavigationStack {
            List {
                Section("Coordinate Lab") {
                    Text("這是由 StikDebug 修改而成的定位模擬工具，介面、名稱與圖標已重新設計。")
                    Text("本軟體不提供任何擔保。使用定位模擬功能造成的服務限制或帳號風險由使用者自行評估。")
                }

                Section("開放原始碼授權") {
                    Text("StikDebug © StephenDev0 與其貢獻者，依 GNU Affero General Public License v3.0 授權。修改後的原始碼保留在本 Xcode 專案中。")
                    Link("查看原始專案", destination: URL(string: "https://github.com/StephenDev0/StikDebug")!)
                    Link("查看 AGPL‑3.0 授權", destination: URL(string: "https://www.gnu.org/licenses/agpl-3.0.html")!)
                }
            }
            .navigationTitle("授權與安全資訊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        showLegalInformation = false
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var statusSymbol: some View {
        if mounting.coolisMounted {
            Image(systemName: "location.fill")
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.teal.gradient, in: Circle())
        } else if tunnel.lastConnectionError != nil || mounting.lastErrorMessage != nil {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .frame(width: 30, height: 30)
        } else {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .foregroundStyle(.teal)
                .frame(width: 30, height: 30)
        }
    }

    private var statusTitle: String {
        if !pairingExists { return "需要配對檔" }
        if tunnel.isStarting { return "正在建立裝置路由" }
        if !tunnel.isConnected { return "等待 LocalDevVPN" }
        if !mounting.coolisMounted { return "正在準備定位模擬" }
        return "定位模擬已就緒"
    }

    private var statusDetail: String {
        if let importMessage { return importMessage }
        if let error = tunnel.lastConnectionError, !tunnel.isConnected { return error }
        if let error = mounting.lastErrorMessage, !mounting.coolisMounted { return error }
        if !pairingExists { return "只儲存在本機並套用檔案保護。" }
        if tunnel.isStarting { return "Wi‑Fi 或行動網路皆可，請保持 VPN 開啟。" }
        if !tunnel.isConnected { return "點一下開啟 VPN，回到此處後會自動重試。" }
        if !mounting.coolisMounted { return "請保持 iPhone 解鎖，完成後即可開始。" }
        return "Apple 地圖搜尋、路線與 1–100 km/h 移動速度。"
    }

    private func refreshConnection() {
        pairingExists = FileManager.default.fileExists(atPath: PairingFileStore.prepareURL().path)
        guard pairingExists else { return }
        tunnel.start(showErrorUI: false)
    }

    private func openLocalDevVPN() {
        guard let url = URL(string: "localdevvpn://enable?scheme=coordinatelab") else { return }
        UIApplication.shared.open(url) { opened in
            if !opened {
                importMessage = "找不到 LocalDevVPN，請先安裝或手動開啟。"
            }
        }
    }

    private func importPairingFile(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                try PairingFileStore.importFromPicker(url)
                pairingExists = true
                importMessage = "配對檔已安全匯入。"
                NotificationCenter.default.post(name: .pairingFileImported, object: nil)
                openLocalDevVPN()
            } catch {
                importMessage = "配對檔匯入失敗，請重新選擇。"
            }
        case .failure:
            importMessage = "未匯入配對檔。"
        }
    }
}
