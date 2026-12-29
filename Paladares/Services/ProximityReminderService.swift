import CoreLocation
import Foundation
import UserNotifications

/// Local-only geofencing reminders for restaurants saved as "Por probar".
///
/// Monitors up to 20 circular regions (~350 m) around the nearest `wantToTry` restaurants and
/// delivers a local notification on entry, with a 24 h cooldown per restaurant. No location data
/// ever leaves the device.
@MainActor
final class ProximityReminderService: NSObject, CLLocationManagerDelegate {
    static let shared = ProximityReminderService()

    static let enabledKey = "paladares.proximityReminderEnabled"
    static let maxRegions = 20
    static let regionRadius: CLLocationDistance = 350
    static let cooldownInterval: TimeInterval = 24 * 60 * 60
    private static let cooldownKeyPrefix = "paladares.proximity.lastNotified."
    private static let regionNamesKey = "paladares.proximity.regionNames"

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    private struct RegionCandidate: Sendable {
        let id: UUID
        let name: String
        let latitude: Double
        let longitude: Double
        let lastVisitedAt: Date
    }

    private let locationManager = CLLocationManager()
    private var candidates: [RegionCandidate] = []
    private var appliedWithLocationFix = false

    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    // MARK: - Public API

    /// Enables or disables proximity reminders, requesting notification and location permissions as needed.
    func setEnabled(
        _ enabled: Bool,
        restaurants: [Restaurant],
        around coordinate: CLLocationCoordinate2D? = nil
    ) async -> Bool {
        if !enabled {
            UserDefaults.standard.set(false, forKey: Self.enabledKey)
            stopAllRegions()
            candidates = []
            return false
        }

        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else {
            UserDefaults.standard.set(false, forKey: Self.enabledKey)
            return false
        }

        ensureLocationAuthorization()
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        appliedWithLocationFix = false
        syncRegions(with: restaurants, around: coordinate)
        return true
    }

    /// Synchronizes monitored regions with the current restaurant collection. No-op when disabled.
    func syncRegions(with restaurants: [Restaurant], around coordinate: CLLocationCoordinate2D? = nil) {
        guard Self.isEnabled else {
            stopAllRegions()
            return
        }

        candidates = restaurants.compactMap { restaurant in
            guard restaurant.verdict == .wantToTry,
                  let lat = restaurant.latitude,
                  let lon = restaurant.longitude,
                  Self.validatedCoordinate(latitude: lat, longitude: lon) != nil else {
                return nil
            }
            return RegionCandidate(
                id: restaurant.id,
                name: restaurant.name,
                latitude: lat,
                longitude: lon,
                lastVisitedAt: restaurant.lastVisitedAt
            )
        }

        applyDesiredRegions(around: coordinate)
    }

    // MARK: - Pure helpers

    static func validatedCoordinate(latitude: Double, longitude: Double) -> CLLocationCoordinate2D? {
        guard latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude),
              (-180...180).contains(longitude) else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Selects up to `limit` nearest `wantToTry` restaurants with valid coordinates as circular regions.
    static func regionsToMonitor(
        for restaurants: [Restaurant],
        around coordinate: CLLocationCoordinate2D?,
        limit: Int = maxRegions
    ) -> [CLCircularRegion] {
        let valid: [(restaurant: Restaurant, coordinate: CLLocationCoordinate2D)] = restaurants.compactMap { restaurant in
            guard restaurant.verdict == .wantToTry,
                  let lat = restaurant.latitude,
                  let lon = restaurant.longitude,
                  let validated = validatedCoordinate(latitude: lat, longitude: lon) else {
                return nil
            }
            return (restaurant, validated)
        }

        let sorted: [(restaurant: Restaurant, coordinate: CLLocationCoordinate2D)]
        if let coordinate {
            sorted = valid.sorted { lhs, rhs in
                let lhsDistance = CLLocation(latitude: lhs.coordinate.latitude, longitude: lhs.coordinate.longitude)
                    .distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
                let rhsDistance = CLLocation(latitude: rhs.coordinate.latitude, longitude: rhs.coordinate.longitude)
                    .distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
                if lhsDistance != rhsDistance { return lhsDistance < rhsDistance }
                return lhs.restaurant.name.localizedCaseInsensitiveCompare(rhs.restaurant.name) == .orderedAscending
            }
        } else {
            sorted = valid.sorted { lhs, rhs in
                if lhs.restaurant.lastVisitedAt != rhs.restaurant.lastVisitedAt {
                    return lhs.restaurant.lastVisitedAt > rhs.restaurant.lastVisitedAt
                }
                return lhs.restaurant.name.localizedCaseInsensitiveCompare(rhs.restaurant.name) == .orderedAscending
            }
        }

        let cappedLimit = max(0, min(limit, maxRegions))
        return sorted.prefix(cappedLimit).map { item in
            let region = CLCircularRegion(
                center: item.coordinate,
                radius: regionRadius,
                identifier: item.restaurant.id.uuidString
            )
            region.notifyOnEntry = true
            region.notifyOnExit = false
            return region
        }
    }

    static func canNotify(
        restaurantID: UUID,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> Bool {
        guard let last = defaults.object(forKey: cooldownKeyPrefix + restaurantID.uuidString) as? Date else {
            return true
        }
        return now.timeIntervalSince(last) >= cooldownInterval
    }

    static func markNotified(
        restaurantID: UUID,
        at date: Date = .now,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(date, forKey: cooldownKeyPrefix + restaurantID.uuidString)
    }

    // MARK: - Region management

    private func ensureLocationAuthorization() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestAlwaysAuthorization()
        case .authorizedWhenInUse:
            locationManager.requestAlwaysAuthorization()
        case .authorizedAlways:
            locationManager.requestLocation()
        default:
            break
        }
    }

    private func applyDesiredRegions(around coordinate: CLLocationCoordinate2D?) {
        guard Self.isEnabled else { return }
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }

        let referenceCoordinate = coordinate ?? locationManager.location?.coordinate
        let sortedCandidates: [RegionCandidate]
        if let referenceCoordinate {
            let reference = CLLocation(latitude: referenceCoordinate.latitude, longitude: referenceCoordinate.longitude)
            sortedCandidates = candidates.sorted { lhs, rhs in
                let lhsDistance = reference.distance(from: CLLocation(latitude: lhs.latitude, longitude: lhs.longitude))
                let rhsDistance = reference.distance(from: CLLocation(latitude: rhs.latitude, longitude: rhs.longitude))
                if lhsDistance != rhsDistance { return lhsDistance < rhsDistance }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        } else {
            sortedCandidates = candidates.sorted { lhs, rhs in
                if lhs.lastVisitedAt != rhs.lastVisitedAt {
                    return lhs.lastVisitedAt > rhs.lastVisitedAt
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }

        let selected = Array(sortedCandidates.prefix(Self.maxRegions))
        let desiredIdentifiers = Set(selected.map(\.id.uuidString))

        for monitored in locationManager.monitoredRegions where !desiredIdentifiers.contains(monitored.identifier) {
            locationManager.stopMonitoring(for: monitored)
        }

        let monitoredIdentifiers = Set(locationManager.monitoredRegions.map(\.identifier))
        var names = storedRegionNames()
        for candidate in selected {
            let identifier = candidate.id.uuidString
            names[identifier] = candidate.name
            guard !monitoredIdentifiers.contains(identifier) else { continue }
            guard let center = Self.validatedCoordinate(latitude: candidate.latitude, longitude: candidate.longitude) else {
                continue
            }
            let region = CLCircularRegion(center: center, radius: Self.regionRadius, identifier: identifier)
            region.notifyOnEntry = true
            region.notifyOnExit = false
            locationManager.startMonitoring(for: region)
        }
        UserDefaults.standard.set(names, forKey: Self.regionNamesKey)
        appliedWithLocationFix = true
    }

    private func stopAllRegions() {
        for region in locationManager.monitoredRegions {
            locationManager.stopMonitoring(for: region)
        }
    }

    private func storedRegionNames() -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: Self.regionNamesKey) as? [String: String]) ?? [:]
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let status = self.locationManager.authorizationStatus
            if status == .authorizedAlways || status == .authorizedWhenInUse {
                self.locationManager.requestLocation()
                if Self.isEnabled {
                    self.applyDesiredRegions(around: nil)
                }
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            if Self.isEnabled, !self.appliedWithLocationFix {
                self.applyDesiredRegions(around: coordinate)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Non-fatal: proximity reminders remain configured with the last available ordering.
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let identifier = region.identifier
        Task { @MainActor [weak self] in
            await self?.handleRegionEntry(identifier: identifier)
        }
    }

    private func handleRegionEntry(identifier: String) async {
        guard Self.isEnabled, let restaurantID = UUID(uuidString: identifier) else { return }
        guard Self.canNotify(restaurantID: restaurantID) else { return }

        let name = storedRegionNames()[identifier]
            ?? candidates.first(where: { $0.id == restaurantID })?.name
            ?? "un restaurante"

        let content = UNMutableNotificationContent()
        content.title = "¿Sigues por aquí?"
        content.body = "Tienes «\(name)» en Por probar. ¿Te apetece probarlo?"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "paladares.proximity.\(identifier)",
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(request)
        Self.markNotified(restaurantID: restaurantID)
    }
}
