import CoreLocation
import Observation

/// Manages CoreLocation When-In-Use authorization and the user's most recent coordinate.
@MainActor
@Observable
final class UserLocationProvider: NSObject, CLLocationManagerDelegate {
    private(set) var currentCoordinate: CLLocationCoordinate2D?

    private let locationManager = CLLocationManager()

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    /// Requests When-In-Use location authorization if undetermined, or fetches a fresh location fix.
    func requestPermissionIfNeeded() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            locationManager.requestLocation()
        default:
            break
        }
    }

    /// Returns the distance in meters from the current user location to a coordinate, when available.
    func distanceMeters(to coordinate: CLLocationCoordinate2D) -> Double? {
        guard let currentCoordinate else { return nil }
        return FoodRouletteFilter.distanceMeters(from: currentCoordinate, to: coordinate)
    }

    /// Returns a formatted distance such as `420 m` or `1,8 km`, when both locations are known.
    func formattedDistance(to coordinate: CLLocationCoordinate2D) -> String? {
        guard let meters = distanceMeters(to: coordinate) else { return nil }
        return DistanceFormatter.string(meters: meters)
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let status = self.locationManager.authorizationStatus
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.locationManager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        Task { @MainActor [weak self] in
            self?.currentCoordinate = coordinate
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Non-fatal: map annotations and place search still work without a GPS fix.
    }
}
