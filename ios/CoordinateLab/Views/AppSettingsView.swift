import SwiftUI

struct AppSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var adMob: AdMobService
    @AppStorage(RemotePairingPortDiscovery.manualPortKey) private var remotePairingPort = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(.blue.gradient, in: RoundedRectangle(cornerRadius: 13))

                        VStack(alignment: .leading, spacing: 3) {
                            Text("CoordinateLab")
                                .font(.headline)
                            Text("版本 \(appVersion)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    HStack {
                        Text("Remote Pairing 埠")
                        Spacer()
                        TextField("自動偵測", text: $remotePairingPort)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                    }
                } header: {
                    Text("進階連線")
                } footer: {
                    Text("通常留空即可，App 會自動偵測。若一直顯示 device socket io failed，可用 SideStore 的 Network Discovery 查到 _remotepairing._tcp 的埠號後填入，再回主畫面按重新檢查。")
                }

                Section("說明與支援") {
                    settingsLink("操作說明與常見問題", icon: "questionmark.circle", url: "https://hungchehsu.com/coordinate-lab/#guide")
                    Link(destination: URL(string: "mailto:support@hungchehsu.com")!) {
                        Label("聯絡支援", systemImage: "envelope")
                    }
                }

                Section("法律與隱私") {
                    settingsLink("隱私權政策", icon: "hand.raised", url: "https://hungchehsu.com/coordinate-lab/privacy.html")
                    settingsLink("服務條款", icon: "doc.text", url: "https://hungchehsu.com/coordinate-lab/terms.html")
                    settingsLink("免責聲明", icon: "exclamationmark.shield", url: "https://hungchehsu.com/coordinate-lab/disclaimer.html")

                    if adMob.privacyOptionsRequired {
                        Button {
                            adMob.presentPrivacyOptions()
                        } label: {
                            Label("廣告隱私設定", systemImage: "rectangle.badge.person.crop")
                        }
                    }
                }

                Section("版權所有") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("© 2026 Hung-Che Hsu. All rights reserved.")
                            .font(.subheadline.weight(.semibold))
                        Text("Apple、iPhone 與 Apple 地圖為 Apple Inc. 的商標。其他產品名稱及商標分別歸其權利人所有。CoordinateLab 為獨立產品，未獲上述第三方贊助或背書。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version)（\(build)）"
    }

    private func settingsLink(_ title: String, icon: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack {
                Label(title, systemImage: icon)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}
