import CoreLocation
import Foundation

/// Verdict presets available in the "¿Dónde comemos hoy?" quick picker.
enum RouletteVerdictFilter: String, CaseIterable, Identifiable, Sendable {
    case wantToTry
    case repeatVisit
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wantToTry: "Por probar"
        case .repeatVisit: "Repetiría"
        case .all: "Todos"
        }
    }

    var verdict: Verdict? {
        switch self {
        case .wantToTry: .wantToTry
        case .repeatVisit: .repeatVisit
        case .all: nil
        }
    }
}

/// Pure, testable filter backing the "¿Dónde comemos hoy?" random selector.
struct FoodRouletteFilter: Sendable, Equatable {
    var verdict: RouletteVerdictFilter = .wantToTry
    var maxPrice: PriceRange?
    var maxDistanceMeters: Double?

    func candidates(from restaurants: [Restaurant], userCoordinate: CLLocationCoordinate2D?) -> [Restaurant] {
        var pool = restaurants

        if let targetVerdict = verdict.verdict {
            pool = pool.filter { $0.verdict == targetVerdict }
        }

        if let maxPrice {
            let maxRank = Self.priceRank(maxPrice)
            pool = pool.filter { Self.priceRank($0.priceRange) <= maxRank }
        }

        if let maxDistanceMeters, maxDistanceMeters > 0, let userCoordinate {
            pool = pool.filter { restaurant in
                guard let coordinate = restaurant.coordinate else { return false }
                return Self.distanceMeters(from: userCoordinate, to: coordinate) <= maxDistanceMeters
            }
        }

        return pool
    }

    static func distanceMeters(from origin: CLLocationCoordinate2D, to destination: CLLocationCoordinate2D) -> Double {
        let originLocation = CLLocation(latitude: origin.latitude, longitude: origin.longitude)
        let destinationLocation = CLLocation(latitude: destination.latitude, longitude: destination.longitude)
        return originLocation.distance(from: destinationLocation)
    }

    static func priceRank(_ range: PriceRange) -> Int {
        switch range {
        case .budget: 0
        case .moderate: 1
        case .upscale: 2
        case .fineDining: 3
        }
    }
}
