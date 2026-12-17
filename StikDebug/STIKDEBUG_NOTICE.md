# ⚠️ StikDebug — 僅供開發者使用，不可發布到 App Store

> **這是一個開發者側載/除錯工具**，包含以下功能**違反 App Store 審核指南**，**絕對不能**提交審核或發布到 TestFlight/App Store：

## 🚫 違規功能清單

| 功能 | 違規條款 | 風險 |
|------|----------|------|
| **VPN 隧道建立** (`TunnelManager`, `JITEnabelContext`) | 5.2.3, 5.2.4 | 建立未經授權的網路隧道，使用私鑰配對檔 |
| **配對檔私鑰讀取** (`PairingFileStore`, `rp_pairing_file_read`) | 5.1.1, 5.2.3 | 讀取 Apple 開發者私鑰，屬機敏資料 |
| **JIT 程式碼簽署/動態載入** | 2.5.2, 5.2.3 | 執行未經審核的程式碼 |
| **Developer Disk Image 下載** | 5.2.3 | 從非官方來源下載系統映像 |
| **背景定位 `authorizedAlways`** | 5.1.1 | 無正當理由申請永久背景定位 |
| **本地網路掃描 + Bonjour** | 5.1.1 | 未經用戶明確同意掃描本地裝置 |
| **系統日誌串流** (`syslog_relay`) | 5.1.1 | 存取系統級日誌 |

## ✅ 正確用途

- **開發者自用**：側載到自有裝置進行除錯、測試
- **AltStore / Sideloadly / TrollStore** 安裝
- **配合 LocalDevVPN** 進行無線除錯

## 📦 發布管道

| 版本 | 管道 | 簽名 |
|------|------|------|
| StikDebug | GitHub Releases / 側載工具 | 開發者證書 (免費/付費) |
| **CoordinateLab (iOS 版)** | **App Store / TestFlight** | **自動簽署 (GitHub Actions)** |

## 🔑 敏感檔案管理

已在 `.gitignore` 排除：
```
**/pairingFile.plist
**/rp_pairing_file.plist
*.mobiledevicepairing
*.mobiledevicepair
*.mobileprovision
*.p12
*.pfx
*.cer
*.key
*.pem
*.log
DDI/
Local.xcconfig
```

**請勿** 將上述檔案提交到任何公開儲存庫。

---

## 📱 CoordinateLab (iOS 版) — 正規發布流程

位置：`ios/CoordinateLab/`

- ✅ 符合 App Store 審核指南
- ✅ 僅使用公開 API (MapKit, AdMob, Background Location)
- ✅ GitHub Actions 自動打包上傳 (`.github/workflows/ios-build.yml`)
- ✅ 需在 GitHub Secrets 設定：
  - `ASC_KEY_ID`
  - `ASC_ISSUER_ID`
  - `ASC_KEY_P8`

---

**記住：StikDebug ≠ CoordinateLab。請勿混淆兩者的發布管道。**