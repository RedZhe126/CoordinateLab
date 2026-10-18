# iPhone 配對與 TestFlight 測試

## 每台 iPhone 的第一次設定

1. 在 iPhone 安裝 Coordinate Lab 的 TestFlight 版本與獨立的 LocalDevVPN。
2. 開啟 iPhone 的開發者模式，依系統提示重新啟動。
3. 以 USB 把這台 iPhone 接到 Mac，在 iPhone 按「信任」並輸入解鎖密碼。
4. 開啟 Coordinate Lab，再開啟非官方 Coordinate Lab 相容修正版 iLoader。
5. 在 iLoader 選擇目前接上的 iPhone，選擇 **座標實驗室**，執行 **Place In**。
6. 回到 iPhone 的 Coordinate Lab，按重新檢查，確認顯示「iloader 配對檔已安全載入」。
7. 啟動 LocalDevVPN，確認 Coordinate Lab 顯示「LocalDevVPN 隧道已連線」。

## 同一台 Mac 配對多台 iPhone

可以，但請一台一台處理：

1. 接上 iPhone A，確認 iLoader 顯示 A 的名稱與 UDID，對 A 執行 Place In。
2. 斷開 A，再接上 iPhone B，確認選到 B 後重新執行 Place In。
3. 每台 iPhone 各自保留自己的配對檔。不要把 A 的配對檔放到 B。

TestFlight 使用者的 Apple ID 不必與 Mac 或開發者帳號相同。配對是 Mac 與「特定實體 iPhone」之間的信任關係，不是 TestFlight Apple ID 授權。

## 安全提醒

- 配對檔含有敏感密鑰，不可上傳 GitHub、寄信、用即時通訊軟體傳送或提供給其他人。
- iLoader 應使用 macOS 鑰匙圈的預設安全儲存；不要開啟「不使用 keyring」選項。
- 本地修改的 iLoader 是非官方相容版，不要開啟自動更新去覆蓋它。
- 如果 iPhone 更新 iOS，可能需要重新配對，並準備與該 iOS 版本相符的 Apple Developer Disk Image。
