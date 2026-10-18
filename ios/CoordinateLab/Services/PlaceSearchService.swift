import MapKit

@MainActor
final class PlaceSearchService: NSObject, ObservableObject, @preconcurrency MKLocalSearchCompleterDelegate {
    @Published var query = "" {
        didSet { completer.queryFragment = query }
    }
    @Published private(set) var suggestions: [MKLocalSearchCompletion] = []
    @Published private(set) var isResolving = false
    @Published var errorMessage: String?

    private let completer = MKLocalSearchCompleter()
    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        completer.region = MKCoordinateRegion(.world)
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        suggestions = Array(completer.results.prefix(15))
        errorMessage = nil
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        // A rapidly changing query can be throttled by MapKit. This is transient,
        // so keep the current suggestions instead of presenting an error alert.
        let nsError = error as NSError
        guard nsError.domain != MKError.errorDomain ||
                nsError.code != MKError.Code.loadingThrottled.rawValue else { return }
        if suggestions.isEmpty, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = Self.message(for: error)
        }
    }

    func resolve(_ completion: MKLocalSearchCompletion) async -> SelectedPlace? {
        isResolving = true
        defer { isResolving = false }

        do {
            let item = try await mapItem(for: completion)
            return SelectedPlace(
                name: item.name ?? completion.title,
                subtitle: completion.subtitle,
                coordinate: item.placemark.coordinate
            )
        } catch {
            errorMessage = Self.message(for: error)
            return nil
        }
    }

    private func mapItem(for completion: MKLocalSearchCompletion) async throws -> MKMapItem {
        do {
            let request = MKLocalSearch.Request(completion: completion)
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else { throw SearchError.noResult }
            return item
        } catch {
            // Completion tokens can expire and MapKit sometimes reports error 5.
            // Retrying as a plain-text local search avoids depending on that token.
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = [completion.title, completion.subtitle]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else { throw error }
            return item
        }
    }

    private static func message(for error: Error) -> String {
        let nsError = error as NSError
        guard nsError.domain == MKError.errorDomain else { return error.localizedDescription }
        switch MKError.Code(rawValue: UInt(nsError.code)) {
        case .serverFailure, .loadingThrottled:
            return "Apple 地圖服務暫時忙碌，請稍候幾秒再試。"
        case .placemarkNotFound, .directionsNotFound:
            return "找不到這個地點。請換一組關鍵字，或切換到「輸入座標」。"
        default:
            return "Apple 地圖目前無法完成搜尋，請確認網路連線後再試。"
        }
    }

    private enum SearchError: Error {
        case noResult
    }
}
