import MapKit
import SwiftUI

struct SimulatorView: View {
    private enum Endpoint: String, Identifiable {
        case single = "搜尋模擬地點"
        case origin = "搜尋起始點"
        case destination = "搜尋目的地"
        var id: String { rawValue }
    }

    @StateObject private var model = RouteSimulationModel()
    @EnvironmentObject private var adMob: AdMobService
    @EnvironmentObject private var deviceConnection: DeviceConnectionService
    @EnvironmentObject private var backgroundLocation: BackgroundLocationService
    @State private var activeEndpoint: Endpoint?
    @State private var camera: MapCameraPosition = .automatic
    @State private var showingSettings = false
    @State private var controlPanelHeight: CGFloat = 0
    @State private var isResolvingCurrentOrigin = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                MapReader { proxy in
                    GeometryReader { geometry in
                        map(proxy: proxy, availableSize: geometry.size)
                    }
                }

                if model.cooldownRemaining > 0 {
                    cooldownCapsule
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                HStack {
                    Spacer()
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.headline)
                            .frame(width: 40, height: 40)
                            .background(.regularMaterial, in: Circle())
                            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("更多與設定")
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
            }

            if adMob.canRequestAds {
                bannerBar
            }
        }
        .animation(.snappy, value: model.cooldownRemaining > 0)
        .sheet(item: $activeEndpoint) { endpoint in
            PlaceSearchView(title: endpoint.rawValue) { place in
                switch endpoint {
                case .single:
                    model.setSingleTarget(place)
                    camera = closeCamera(place.coordinate)
                case .origin:
                    model.setOrigin(place)
                    camera = .automatic
                case .destination:
                    model.setDestination(place)
                    camera = .automatic
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            AppSettingsView()
                .environmentObject(adMob)
        }
        .alert("無法繼續", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("好") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "請稍後再試。")
        }
    }

    private func map(proxy: MapProxy, availableSize: CGSize) -> some View {
        Map(position: $camera) {
            if model.mode == .single {
                if let target = model.singleTarget {
                    Marker("模擬地點", coordinate: target.coordinate)
                        .tint(.red)
                }
            } else {
                if let origin = model.origin {
                    Marker("起始點", coordinate: origin.coordinate)
                        .tint(.green)
                }
                if let destination = model.destination {
                    Marker("目的地", coordinate: destination.coordinate)
                        .tint(.red)
                }
                if let route = model.route {
                    MapPolyline(route.polyline)
                        .stroke(.blue, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                }
            }

            if let coordinate = model.simulatedCoordinate {
                Annotation("目前模擬位置", coordinate: coordinate) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(10)
                        .background(.blue.gradient, in: Circle())
                        .overlay(Circle().stroke(.white, lineWidth: 3))
                        .shadow(radius: 6, y: 3)
                }
            }
        }
        .gesture(
            SpatialTapGesture().onEnded { value in
                guard model.mode == .single,
                      value.location.y < availableSize.height - controlPanelHeight,
                      let coordinate = proxy.convert(value.location, from: .local) else { return }
                model.setSingleCoordinate(coordinate)
            }
        )
        .mapStyle(.standard(elevation: .realistic))
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .safeAreaInset(edge: .bottom) {
            controlPanel
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: ControlPanelHeightPreferenceKey.self,
                            value: geometry.size.height
                        )
                    }
                }
        }
        .onPreferenceChange(ControlPanelHeightPreferenceKey.self) {
            controlPanelHeight = $0
        }
    }

    private var controlPanel: some View {
        VStack(spacing: 14) {
            Capsule()
                .fill(.tertiary)
                .frame(width: 42, height: 5)

            Picker("模擬模式", selection: Binding(
                get: { model.mode },
                set: { model.changeMode($0) }
            )) {
                ForEach(RouteSimulationModel.Mode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            deviceConnectionCard

            if model.mode == .single {
                singlePointControls
            } else {
                routeControls
            }

            if adMob.privacyOptionsRequired {
                Button {
                    adMob.presentPrivacyOptions()
                } label: {
                    Label("廣告隱私設定", systemImage: "hand.raised.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
                .accessibilityHint("開啟 Google 廣告隱私選項")
            }

            Text("模擬中會持續維持選定位置；再次點擊停止後，會恢復裝置的實際定位。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(.regularMaterial)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26))
    }

    private var deviceConnectionCard: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Label {
                    Text(tunnelStatusText)
                } icon: {
                    Image(systemName: tunnelStatusIcon)
                        .foregroundStyle(tunnelStatusColor)
                }
                if let issue = model.deviceSyncIssue {
                    Label {
                        Text("尚未套用到 iPhone，重試中：\(issue)")
                    } icon: {
                        Image(systemName: "location.slash.fill")
                            .foregroundStyle(.red)
                    }
                }
                Label {
                    Text(pairingStatusText)
                } icon: {
                    Image(systemName: pairingStatusIcon)
                        .foregroundStyle(pairingStatusColor)
                }
                Label {
                    Text(backgroundLocationText)
                } icon: {
                    Image(systemName: backgroundLocationIcon)
                        .foregroundStyle(backgroundLocationColor)
                }
            }
            .font(.caption.weight(.semibold))

            Spacer()

            Button {
                deviceConnection.refresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("重新檢查連線與配對檔")
        }
        .padding(10)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
    }

    private var tunnelStatusText: String {
        switch deviceConnection.tunnelStatus {
        case .checking: "正在檢查連線…"
        case .connected: "連線正常（\(DeviceConnectionService.activeIP):\(DeviceConnectionService.activePort)）"
        case .disconnected(let message): message
        }
    }

    private var tunnelStatusIcon: String {
        switch deviceConnection.tunnelStatus {
        case .checking: "ellipsis.circle"
        case .connected: "checkmark.shield.fill"
        case .disconnected: "exclamationmark.triangle.fill"
        }
    }

    private var tunnelStatusColor: Color {
        switch deviceConnection.tunnelStatus {
        case .checking: .secondary
        case .connected: .green
        case .disconnected: .orange
        }
    }

    private var pairingStatusText: String {
        switch deviceConnection.pairingStatus {
        case .missing: "尚未載入配對檔"
        case .ready: "配對檔已安全載入"
        case .invalid: "配對檔無法安全載入"
        }
    }

    private var pairingStatusIcon: String {
        switch deviceConnection.pairingStatus {
        case .ready: "checkmark.circle.fill"
        case .missing: "doc.badge.plus"
        case .invalid: "xmark.circle.fill"
        }
    }

    private var pairingStatusColor: Color {
        switch deviceConnection.pairingStatus {
        case .ready: .green
        case .missing: .secondary
        case .invalid: .red
        }
    }

    private var backgroundLocationText: String {
        switch backgroundLocation.authorizationStatus {
        case .authorizedAlways:
            return backgroundLocation.isMaintaining ? "背景定位維持中" : "僅會在模擬時啟用定位"
        case .authorizedWhenInUse:
            return "請將位置權限改為永遠"
        case .denied, .restricted:
            return "背景定位權限未開啟"
        case .notDetermined:
            return "啟動模擬時會詢問位置權限"
        @unknown default:
            return "背景定位狀態未知"
        }
    }

    private var backgroundLocationIcon: String {
        backgroundLocation.authorizationStatus == .authorizedAlways
            ? "location.fill"
            : "location.slash.fill"
    }

    private var backgroundLocationColor: Color {
        switch backgroundLocation.authorizationStatus {
        case .authorizedAlways: .green
        case .notDetermined: .secondary
        default: .orange
        }
    }

    private var bannerBar: some View {
        VStack(spacing: 0) {
            Divider()
            BannerAdView()
                .frame(width: 320, height: 50)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
                .padding(.bottom, 4)
        }
        .background(Color(uiColor: .systemBackground))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("廣告")
    }

    private var singlePointControls: some View {
        VStack(spacing: 12) {
            Button {
                activeEndpoint = .single
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.singleTarget?.name ?? "搜尋地點或點擊地圖")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let coordinate = model.singleTarget?.coordinate {
                            Text(coordinateText(coordinate))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        } else {
                            Text("使用 Apple 地圖搜尋，或直接點選上方地圖")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.tertiary)
                }
                .padding(12)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)

            if model.state == .running {
                Text("可直接搜尋或點擊地圖切換模擬位置，不會中斷模擬。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            automaticCooldownRow

            Button {
                model.simulateSinglePoint()
            } label: {
                Label(
                    model.state == .running ? "模擬中・點擊停止" : "模擬此位置",
                    systemImage: model.state == .running ? "stop.fill" : "location.fill"
                )
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
            }
            .buttonStyle(.borderedProminent)
            .tint(model.state == .running ? .red : .blue)
            .disabled(model.singleTarget == nil)
        }
    }

    private var routeControls: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                endpointButton(.origin, place: model.origin, icon: "circle.circle.fill", tint: .green)
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                endpointButton(.destination, place: model.destination, icon: "mappin.circle.fill", tint: .red)
            }

            Button {
                isResolvingCurrentOrigin = true
                Task {
                    await model.setOriginToCurrentLocation()
                    isResolvingCurrentOrigin = false
                    if model.origin != nil { camera = .automatic }
                }
            } label: {
                HStack {
                    if isResolvingCurrentOrigin {
                        ProgressView()
                    } else {
                        Image(systemName: "location.circle.fill")
                    }
                    Text("以目前位置作為起點")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isResolvingCurrentOrigin || model.state == .routing)

            if model.route != nil {
                HStack {
                    Label(model.distanceText, systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    Spacer()
                    Label(model.durationText, systemImage: "clock")
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

                ProgressView(value: model.progress)
                    .tint(.blue)
            }

            VStack(spacing: 8) {
                HStack {
                    Text("速度")
                    Spacer()
                    if model.state == .running && model.realisticSpeed {
                        Text("目前 \(Int(model.currentSpeedKPH)) km/h")
                            .foregroundStyle(.secondary)
                    }
                    Text("\(Int(model.targetSpeedKPH)) km/h")
                        .font(.body.monospacedDigit().weight(.semibold))
                }
                Slider(value: $model.targetSpeedKPH, in: 1...100, step: 1)
                    .accessibilityLabel("模擬速度")
            }

            Toggle(isOn: $model.realisticSpeed) {
                Label("自然速度變化與路口減速", systemImage: "waveform.path.ecg")
            }

            automaticCooldownRow
            routePrimaryControls
        }
    }

    private var automaticCooldownRow: some View {
        HStack {
            Label("自動冷卻提醒", systemImage: "timer")
            Spacer()
            Text(model.calculatedCooldownText)
                .font(.subheadline.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    private var routePrimaryControls: some View {
        HStack(spacing: 12) {
            if model.state == .running || model.state == .paused || model.state == .finished {
                Button {
                    model.stop()
                } label: {
                    Image(systemName: "stop.fill")
                        .frame(width: 46, height: 46)
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }

            Button {
                switch model.state {
                case .idle:
                    Task {
                        await model.calculateRoute()
                        if model.state == .ready { camera = .automatic }
                    }
                case .routing:
                    break
                case .running:
                    model.pause()
                case .ready, .paused, .finished:
                    Task {
                        await CompletionNotificationService.requestAuthorization()
                        model.startOrResume()
                    }
                }
            } label: {
                HStack {
                    if model.state == .routing {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: primaryIcon)
                    }
                    Text(primaryTitle)
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
            }
            .buttonStyle(.borderedProminent)
            .disabled((model.origin == nil || model.destination == nil) && model.state == .idle)
        }
    }

    private var primaryTitle: String {
        switch model.state {
        case .idle: "尋找路線"
        case .routing: "正在尋找路線…"
        case .ready: "開始模擬"
        case .running: "暫停"
        case .paused: "繼續"
        case .finished: "重新模擬"
        }
    }

    private var primaryIcon: String {
        switch model.state {
        case .running: "pause.fill"
        case .paused: "play.fill"
        case .finished: "arrow.counterclockwise"
        default: "location.fill"
        }
    }

    private var cooldownCapsule: some View {
        HStack(spacing: 9) {
            Image(systemName: "timer")
            VStack(alignment: .leading, spacing: 1) {
                Text("系統估算冷卻提醒")
                    .font(.caption.weight(.medium))
                Text(model.cooldownText)
                    .font(.body.monospacedDigit().weight(.bold))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(.black.opacity(0.82), in: Capsule())
        .shadow(radius: 10, y: 4)
        .accessibilityElement(children: .combine)
    }

    private func endpointButton(_ endpoint: Endpoint, place: SelectedPlace?, icon: String, tint: Color) -> some View {
        Button {
            activeEndpoint = endpoint
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(endpoint == .origin ? "起始點" : "目的地")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                    Text(place?.name ?? "選擇地點")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(11)
            .frame(maxWidth: .infinity)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func coordinateText(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "緯度 %.5f，經度 %.5f", coordinate.latitude, coordinate.longitude)
    }

    private func closeCamera(_ coordinate: CLLocationCoordinate2D) -> MapCameraPosition {
        .region(MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)
        ))
    }
}

private struct ControlPanelHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
