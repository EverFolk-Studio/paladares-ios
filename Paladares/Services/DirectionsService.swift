import Foundation

/// Map applications supported for "Cómo llegar" directions.
enum DirectionsApp: String, CaseIterable, Identifiable, Sendable {
    case appleMaps
    case googleMaps
    case waze

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appleMaps: "Apple Maps"
        case .googleMaps: "Google Maps"
        case .waze: "Waze"
        }
    }

    var systemImage: String {
        switch self {
        case .appleMaps: "map.fill"
        case .googleMaps: "mappin.and.ellipse"
        case .waze: "car.fill"
        }
    }
}

/// Builds deep links (with web fallbacks) to open a coordinate in third-party map apps.
enum DirectionsService {
    private static let posix = Locale(identifier: "en_US_POSIX")

    private static func coordinateString(latitude: Double, longitude: Double) -> String? {
        guard latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        return String(format: "%.6f,%.6f", locale: posix, latitude, longitude)
    }

    static func googleMapsAppURL(latitude: Double, longitude: Double) -> URL? {
        guard let pair = coordinateString(latitude: latitude, longitude: longitude) else { return nil }
        return URL(string: "comgooglemaps://?q=\(pair)&center=\(pair)&zoom=16")
    }

    static func googleMapsWebURL(latitude: Double, longitude: Double) -> URL? {
        guard let pair = coordinateString(latitude: latitude, longitude: longitude) else { return nil }
        var components = URLComponents(string: "https://www.google.com/maps/search/")
        components?.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "query", value: pair)
        ]
        return components?.url
    }

    static func wazeAppURL(latitude: Double, longitude: Double) -> URL? {
        guard let pair = coordinateString(latitude: latitude, longitude: longitude) else { return nil }
        return URL(string: "waze://?ll=\(pair)&navigate=yes")
    }

    static func wazeWebURL(latitude: Double, longitude: Double) -> URL? {
        guard let pair = coordinateString(latitude: latitude, longitude: longitude) else { return nil }
        return URL(string: "https://www.waze.com/ul?ll=\(pair)&navigate=yes")
    }
}
