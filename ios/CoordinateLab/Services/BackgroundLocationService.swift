import CoreLocation
import Foundation

/// Keeps an active simulation reachable while iOS moves the app to the
/// background. Core Location is the system-supported background execution
/// mechanism; iOS may still terminate an app when the user force-quits it.
@MainActor
final class BackgroundLocationService: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    static let shared = BackgroundLocationService()

    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var isMaintaining = false

    private let manager = CLLocationManager()
    private var requestedAlwaysAuthorization = false

    private override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.activityType = .other
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
        manager.allowsBackgroundLocationUpdates = true
    }

    func beginMaintaining(_ coordinate: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        isMaintaining = true
        requestAuthorizationIfNeeded()
        startLocationUpdatesIfAuthorized()
    }

    func updateSimulatedCoordinate(_ coordinate: CLLocationCoordinate2D) {
        guard isMaintaining, CLLocationCoordinate2DIsValid(coordinate) else { return }
    }

    func endMaintaining() {
        isMaintaining = false
        manager.stopUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if authorizationStatus == .authorizedWhenInUse, !requestedAlwaysAuthorization {
            requestedAlwaysAuthorization = true
            manager.requestAlwaysAuthorization()
        }
        startLocationUpdatesIfAuthorized()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Physical coordinates are intentionally ignored. Core Location is active
        // only to keep an in-progress simulation alive in the background.
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // A temporary real-location failure must not stop the simulated location.
        // The next Core Location wake or foreground retry will reconnect it.
    }

    private func requestAuthorizationIfNeeded() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse where !requestedAlwaysAuthorization:
            requestedAlwaysAuthorization = true
            manager.requestAlwaysAuthorization()
        default:
            break
        }
    }

    private func startLocationUpdatesIfAuthorized() {
        guard isMaintaining else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.startUpdatingLocation()
        default:
            break
        }
    }
}
