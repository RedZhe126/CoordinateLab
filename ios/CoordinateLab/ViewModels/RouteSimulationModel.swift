import Foundation
import MapKit

@MainActor
final class RouteSimulationModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case single = "單點移動"
        case route = "兩點移動"
        var id: Self { self }
    }

    enum State: Equatable {
        case idle
        case routing
        case ready
        case running
        case paused
        case finished
    }

    @Published var mode: Mode = .single
    @Published var singleTarget: SelectedPlace?
    @Published var origin: SelectedPlace?
    @Published var destination: SelectedPlace?
    @Published private(set) var route: MKRoute?
    @Published private(set) var simulatedCoordinate: CLLocationCoordinate2D?
    @Published private(set) var progress: Double = 0
    @Published private(set) var currentSpeedKPH: Double = 0
    @Published private(set) var state: State = .idle
    @Published var targetSpeedKPH: Double = 30
    @Published var realisticSpeed = true
    @Published private(set) var cooldownRemaining: TimeInterval = 0
    @Published private(set) var calculatedCooldown: TimeInterval = 0
    @Published var errorMessage: String?
    /// Set while the simulated position is not reaching the iPhone and the app
    /// is still retrying, so the map never silently runs ahead of the device.
    @Published private(set) var deviceSyncIssue: String?

    private var simulationTask: Task<Void, Never>?
    private var cooldownTask: Task<Void, Never>?
    private var traversedDistance: CLLocationDistance = 0
    private var polylinePoints: [CLLocationCoordinate2D] = []
    private var segmentLengths: [CLLocationDistance] = []
    private var smoothedSpeedKPH: Double = 0
    private var previousSimulatedCoordinate: CLLocationCoordinate2D?
    private let locationService = DeviceLocationService.shared
    private let backgroundLocationService = BackgroundLocationService.shared
    private let currentLocationService = CurrentLocationService.shared
    private var isSendingDeviceLocation = false
    private var pendingDeviceCoordinate: CLLocationCoordinate2D?
    private var lastDeviceLocationUpdate = ContinuousClock.now

    var distanceText: String {
        guard let route else { return "—" }
        return Measurement(value: route.distance, unit: UnitLength.meters)
            .converted(to: route.distance >= 1_000 ? .kilometers : .meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    var durationText: String {
        guard let route else { return "—" }
        let seconds = route.distance / max(targetSpeedKPH / 3.6, 0.1)
        return Duration.seconds(seconds).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated, maximumUnitCount: 2)
        )
    }

    var cooldownText: String {
        let total = max(Int(cooldownRemaining.rounded(.up)), 0)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    var calculatedCooldownText: String {
        guard calculatedCooldown > 0 else { return "不需冷卻" }
        return Duration.seconds(calculatedCooldown).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated, maximumUnitCount: 2)
        )
    }

    func changeMode(_ newMode: Mode) {
        guard mode != newMode else { return }
        stopSimulation(resetProgress: true)
        mode = newMode
        state = newMode == .route && route != nil ? .ready : .idle
        simulatedCoordinate = newMode == .single ? singleTarget?.coordinate : origin?.coordinate
    }

    func setSingleTarget(_ place: SelectedPlace) {
        guard mode == .single else { return }
        if state == .running {
            replaceActiveSingleTarget(with: place)
            return
        }
        singleTarget = place
        simulatedCoordinate = nil
        progress = 0
        state = .idle
        updateSingleCooldownPreview()
    }

    func setSingleCoordinate(_ coordinate: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        let place = SelectedPlace(
            name: "地圖標記",
            subtitle: String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude),
            coordinate: coordinate
        )
        setSingleTarget(place)
    }

    func simulateSinglePoint() {
        guard let target = singleTarget else { return }

        if state == .running {
            stopSinglePointSimulation()
            return
        }

        simulationTask?.cancel()
        errorMessage = nil
        state = .running
        simulatedCoordinate = target.coordinate
        backgroundLocationService.beginMaintaining(target.coordinate)
        Task { [weak self] in
            guard let self else { return }
            await CompletionNotificationService.requestAuthorization()
            guard state == .running, mode == .single else { return }
            do {
                try await applyToDevice(target.coordinate)
                guard state == .running, mode == .single else { return }
                let distance = previousSimulatedCoordinate?.distance(to: target.coordinate) ?? 0
                simulatedCoordinate = target.coordinate
                previousSimulatedCoordinate = target.coordinate
                progress = 1
                backgroundLocationService.beginMaintaining(target.coordinate)
                startCooldown(distance: distance, appleEstimatedTime: nil)
                startKeepAlive(at: target.coordinate, while: .running)
            } catch {
                if error.isRetryableDeviceConnectionError, state == .running, mode == .single {
                    startKeepAlive(at: target.coordinate, while: .running)
                } else {
                    state = .idle
                    backgroundLocationService.endMaintaining()
                    errorMessage = error.localizedDescription
                    CompletionNotificationService.sendInterrupted(error: error)
                }
            }
        }
    }

    private func stopSinglePointSimulation() {
        let targetName = singleTarget?.name ?? "選定地點"
        stopSimulation(resetProgress: true)
        state = .idle
        CompletionNotificationService.sendSinglePointFinished(target: targetName)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await locationService.clearLocation()
                backgroundLocationService.endMaintaining()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func setOrigin(_ place: SelectedPlace) {
        origin = place
        resetRoute()
    }

    func setDestination(_ place: SelectedPlace) {
        destination = place
        resetRoute()
    }

    func setOriginToCurrentLocation() async {
        errorMessage = nil
        do {
            let coordinate: CLLocationCoordinate2D
            if isActivelySimulating, let simulatedCoordinate {
                coordinate = simulatedCoordinate
            } else {
                coordinate = try await currentLocationService.requestCoordinate()
            }
            setOrigin(SelectedPlace(
                name: isActivelySimulating ? "目前模擬位置" : "我的目前位置",
                subtitle: CoordinateParser.formatted(coordinate),
                coordinate: coordinate
            ))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func calculateRoute() async {
        guard let origin, let destination else { return }
        stopSimulation(resetProgress: true)
        state = .routing
        errorMessage = nil

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
        request.transportType = .automobile
        request.requestsAlternateRoutes = false

        do {
            guard let first = try await MKDirections(request: request).calculate().routes.first else {
                throw RouteError.noRoute
            }
            route = first
            preparePolyline(first.polyline)
            traversedDistance = 0
            progress = 0
            simulatedCoordinate = origin.coordinate
            calculatedCooldown = automaticCooldown(
                distance: first.distance,
                appleEstimatedTime: first.expectedTravelTime
            )
            state = .ready
        } catch {
            state = .idle
            errorMessage = error.localizedDescription
        }
    }

    func startOrResume() {
        guard route != nil else { return }
        let isResuming = state == .paused

        if state == .finished {
            traversedDistance = 0
            progress = 0
            simulatedCoordinate = origin?.coordinate
        }
        smoothedSpeedKPH = targetSpeedKPH
        state = .running
        errorMessage = nil

        let startingCoordinate = isResuming
            ? simulatedCoordinate
            : (simulatedCoordinate ?? origin?.coordinate)
        guard let startingCoordinate else {
            state = .ready
            return
        }

        backgroundLocationService.beginMaintaining(startingCoordinate)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await applyToDevice(startingCoordinate)
                lastDeviceLocationUpdate = .now
                guard state == .running else { return }
                backgroundLocationService.beginMaintaining(startingCoordinate)
                runLoop()
            } catch {
                if error.isRetryableDeviceConnectionError, state == .running {
                    runLoop()
                } else {
                    state = isResuming ? .paused : .ready
                    backgroundLocationService.endMaintaining()
                    errorMessage = error.localizedDescription
                    CompletionNotificationService.sendInterrupted(error: error)
                }
            }
        }
    }

    func pause() {
        guard state == .running else { return }
        simulationTask?.cancel()
        simulationTask = nil
        currentSpeedKPH = 0
        state = .paused
        if let simulatedCoordinate {
            startKeepAlive(at: simulatedCoordinate, while: .paused)
        }
    }

    func stop() {
        let wasActiveRoute = mode == .route && (state == .running || state == .paused)
        stopSimulation(resetProgress: true)
        state = route == nil ? .idle : .ready
        if wasActiveRoute {
            CompletionNotificationService.sendRouteStopped()
        }
        Task { [weak self] in
            guard let self else { return }
            do {
                try await locationService.clearLocation()
                backgroundLocationService.endMaintaining()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func runLoop() {
        simulationTask?.cancel()
        simulationTask = Task { [weak self] in
            guard let self else { return }
            var previous = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                let now = ContinuousClock.now
                let delta = previous.duration(to: now).components
                previous = now
                let seconds = Double(delta.seconds) + Double(delta.attoseconds) / 1e18
                self.advance(by: max(seconds, 0))
            }
        }
    }

    private func advance(by seconds: TimeInterval) {
        guard let route, route.distance > 0 else { return }
        let desiredSpeed = realisticSpeed ? realisticTargetSpeed() : targetSpeedKPH
        smoothedSpeedKPH += (desiredSpeed - smoothedSpeedKPH) * min(seconds * 0.8, 1)
        currentSpeedKPH = min(max(smoothedSpeedKPH, 1), 100)
        traversedDistance += (currentSpeedKPH / 3.6) * seconds
        progress = min(traversedDistance / route.distance, 1)
        simulatedCoordinate = coordinate(at: traversedDistance)
        if let simulatedCoordinate {
            backgroundLocationService.updateSimulatedCoordinate(simulatedCoordinate)
        }

        if let simulatedCoordinate,
           lastDeviceLocationUpdate.duration(to: .now) >= .milliseconds(250) {
            lastDeviceLocationUpdate = .now
            sendDeviceLocation(simulatedCoordinate)
        }

        if progress >= 1 {
            finishRoute()
        }
    }

    private func realisticTargetSpeed() -> Double {
        guard let route else { return targetSpeedKPH }
        let baseVariation = 0.96 + 0.04 * sin(traversedDistance / 75)
        let current = simulatedCoordinate ?? origin?.coordinate
        let distanceToManeuver = route.steps
            .compactMap { step in current.map { $0.distance(to: step.polyline.coordinate) } }
            .min() ?? 1_000
        let maneuverFactor = distanceToManeuver < 45 ? 0.72 : 1
        return min(max(targetSpeedKPH * baseVariation * maneuverFactor, 1), 100)
    }

    private func finishRoute() {
        guard let route else { return }
        simulationTask?.cancel()
        simulationTask = nil
        currentSpeedKPH = 0
        state = .finished
        previousSimulatedCoordinate = destination?.coordinate
        if let finalCoordinate = destination?.coordinate ?? simulatedCoordinate {
            simulatedCoordinate = finalCoordinate
            backgroundLocationService.updateSimulatedCoordinate(finalCoordinate)
            startKeepAlive(at: finalCoordinate, while: .finished)
        }
        if let destination {
            CompletionNotificationService.sendFinished(destination: destination.name)
        }
        startCooldown(distance: route.distance, appleEstimatedTime: route.expectedTravelTime)
    }

    private func sendDeviceLocation(_ coordinate: CLLocationCoordinate2D) {
        // Keep only the newest unsent coordinate. A slow tunnel response must not
        // build a queue of old positions or create a visible pause followed by a
        // burst of stale movement.
        pendingDeviceCoordinate = coordinate
        guard !isSendingDeviceLocation else { return }
        isSendingDeviceLocation = true
        Task { [weak self] in
            guard let self else { return }
            while let coordinate = pendingDeviceCoordinate {
                pendingDeviceCoordinate = nil
                do {
                    try await applyToDevice(coordinate)
                } catch {
                    pendingDeviceCoordinate = nil
                    isSendingDeviceLocation = false
                    if error.isRetryableDeviceConnectionError, state == .running {
                        // The route clock keeps advancing and the next update will
                        // retry using the newest coordinate, not a stale backlog.
                        return
                    }
                    simulationTask?.cancel()
                    simulationTask = nil
                    currentSpeedKPH = 0
                    state = .paused
                    errorMessage = error.localizedDescription
                    CompletionNotificationService.sendInterrupted(error: error)
                    return
                }
            }
            isSendingDeviceLocation = false
        }
    }

    private func applyToDevice(_ coordinate: CLLocationCoordinate2D) async throws {
        do {
            try await locationService.setLocation(coordinate)
            deviceSyncIssue = nil
        } catch {
            if error.isRetryableDeviceConnectionError, !Task.isCancelled {
                if deviceSyncIssue == nil {
                    CompletionNotificationService.sendInterrupted(error: error)
                }
                deviceSyncIssue = error.localizedDescription
            }
            throw error
        }
    }

    private func startKeepAlive(at coordinate: CLLocationCoordinate2D, while expectedState: State) {
        simulationTask?.cancel()
        backgroundLocationService.beginMaintaining(coordinate)
        simulationTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled, state == expectedState {
                do {
                    try await applyToDevice(coordinate)
                } catch {
                    guard !Task.isCancelled else { return }
                    if error.isRetryableDeviceConnectionError {
                        try? await Task.sleep(for: .seconds(2))
                        continue
                    }
                    currentSpeedKPH = 0
                    state = mode == .route && route != nil ? .ready : .idle
                    errorMessage = error.localizedDescription
                    CompletionNotificationService.sendInterrupted(error: error)
                    return
                }

                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var isActivelySimulating: Bool {
        switch (mode, state) {
        case (.single, .running), (.route, .running), (.route, .paused), (.route, .finished):
            true
        default:
            false
        }
    }

    private func replaceActiveSingleTarget(with place: SelectedPlace) {
        let previousCoordinate = simulatedCoordinate ?? previousSimulatedCoordinate
        singleTarget = place
        simulatedCoordinate = place.coordinate
        previousSimulatedCoordinate = place.coordinate
        progress = 1
        if let previousCoordinate {
            startCooldown(distance: previousCoordinate.distance(to: place.coordinate), appleEstimatedTime: nil)
        }
        // Replaces the coordinate in-place. The developer simulation is never
        // cleared, so apps on the device do not briefly fall back to real GPS.
        startKeepAlive(at: place.coordinate, while: .running)
    }

    private func updateSingleCooldownPreview() {
        guard let target = singleTarget, let previousSimulatedCoordinate else {
            calculatedCooldown = 0
            return
        }
        calculatedCooldown = automaticCooldown(
            distance: previousSimulatedCoordinate.distance(to: target.coordinate),
            appleEstimatedTime: nil
        )
    }

    private func startCooldown(distance: CLLocationDistance, appleEstimatedTime: TimeInterval?) {
        cooldownTask?.cancel()
        calculatedCooldown = automaticCooldown(distance: distance, appleEstimatedTime: appleEstimatedTime)
        cooldownRemaining = calculatedCooldown
        guard cooldownRemaining > 0 else { return }
        cooldownTask = Task { [weak self] in
            while let self, self.cooldownRemaining > 0, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self.cooldownRemaining = max(self.cooldownRemaining - 1, 0)
            }
        }
    }

    private func automaticCooldown(
        distance: CLLocationDistance,
        appleEstimatedTime: TimeInterval?
    ) -> TimeInterval {
        guard distance >= 100 else { return 0 }
        let plausibleTravelTime = distance / (100 / 3.6)
        let appleComponent = (appleEstimatedTime ?? 0) * 0.15
        let seconds = max(plausibleTravelTime, appleComponent, 60)
        return min((seconds / 60).rounded(.up) * 60, 2 * 60 * 60)
    }

    private func resetRoute() {
        stopSimulation(resetProgress: true)
        route = nil
        polylinePoints = []
        segmentLengths = []
        calculatedCooldown = 0
        state = .idle
    }

    private func stopSimulation(resetProgress: Bool) {
        simulationTask?.cancel()
        simulationTask = nil
        pendingDeviceCoordinate = nil
        deviceSyncIssue = nil
        backgroundLocationService.endMaintaining()
        currentSpeedKPH = 0
        if resetProgress {
            traversedDistance = 0
            progress = 0
            simulatedCoordinate = mode == .route ? origin?.coordinate : nil
        }
    }

    private func preparePolyline(_ polyline: MKPolyline) {
        let points = polyline.points()
        polylinePoints = (0..<polyline.pointCount).map { points[$0].coordinate }
        segmentLengths = zip(polylinePoints, polylinePoints.dropFirst()).map {
            $0.0.distance(to: $0.1)
        }
    }

    private func coordinate(at distance: CLLocationDistance) -> CLLocationCoordinate2D? {
        guard let first = polylinePoints.first else { return nil }
        var remaining = max(distance, 0)
        for index in segmentLengths.indices {
            let length = segmentLengths[index]
            if remaining <= length {
                let fraction = length > 0 ? remaining / length : 0
                let start = polylinePoints[index]
                let end = polylinePoints[index + 1]
                return CLLocationCoordinate2D(
                    latitude: start.latitude + (end.latitude - start.latitude) * fraction,
                    longitude: start.longitude + (end.longitude - start.longitude) * fraction
                )
            }
            remaining -= length
        }
        return polylinePoints.last ?? first
    }

    private enum RouteError: LocalizedError {
        case noRoute
        var errorDescription: String? { "Apple 地圖找不到可使用的駕車路線。" }
    }
}

extension CLLocationCoordinate2D {
    func distance(to other: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }
}
