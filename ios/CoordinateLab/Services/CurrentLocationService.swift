import CoreLocation
import Foundation

/// Performs a single, user-initiated physical-location lookup. It never starts
/// continuous or significant-change monitoring.
@MainActor
final class CurrentLocationService: NSObject, CLLocationManagerDelegate {
    static let shared = CurrentLocationService()

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocationCoordinate2D, Error>?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestCoordinate() async throws -> CLLocationCoordinate2D {
        guard continuation == nil else { throw LocationError.requestInProgress }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            switch manager.authorizationStatus {
            case .denied, .restricted:
                finish(with: .failure(LocationError.permissionDenied))
            case .notDetermined:
                manager.requestWhenInUseAuthorization()
            case .authorizedAlways, .authorizedWhenInUse:
                manager.requestLocation()
            @unknown default:
                finish(with: .failure(LocationError.unavailable))
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard continuation != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        case .denied, .restricted:
            finish(with: .failure(LocationError.permissionDenied))
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate,
              CLLocationCoordinate2DIsValid(coordinate) else {
            finish(with: .failure(LocationError.unavailable))
            return
        }
        finish(with: .success(coordinate))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(with: .failure(error))
    }

    private func finish(with result: Result<CLLocationCoordinate2D, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        manager.stopUpdatingLocation()
        continuation.resume(with: result)
    }

    private enum LocationError: LocalizedError {
        case permissionDenied
        case requestInProgress
        case unavailable

        var errorDescription: String? {
            switch self {
            case .permissionDenied: "請在系統設定中允許位置權限，才能使用目前的真實位置。"
            case .requestInProgress: "正在取得目前位置，請稍候。"
            case .unavailable: "目前無法取得位置，請稍後再試。"
            }
        }
    }
}
