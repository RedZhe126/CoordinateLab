import CoreLocation
import Foundation

enum CoordinateParser {
    /// Accepts a latitude/longitude pair separated by a comma, full-width comma,
    /// semicolon, whitespace, or common labels such as "lat" and "lng".
    static func parse(_ input: String) -> CLLocationCoordinate2D? {
        let pattern = #"[-+]?\d+(?:\.\d+)?"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(input.startIndex..., in: input)
        let values = expression.matches(in: input, range: range).compactMap { match -> Double? in
            guard let range = Range(match.range, in: input) else { return nil }
            return Double(input[range])
        }
        guard values.count == 2 else { return nil }

        let coordinate = CLLocationCoordinate2D(latitude: values[0], longitude: values[1])
        return CLLocationCoordinate2DIsValid(coordinate) ? coordinate : nil
    }

    static func formatted(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude)
    }
}
