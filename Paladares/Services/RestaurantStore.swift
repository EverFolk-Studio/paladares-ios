import Foundation
import OSLog
import SwiftData

private let storeLogger = Logger(subsystem: "es.everfolkstudio.paladares", category: "RestaurantStore")

/// Maximum stored lengths for the free-text restaurant fields.
private enum FieldLimit {
    static let name = 120
    static let address = 250
    static let neighborhood = 100
    static let favoriteDishes = 1000
    static let avoidDishes = 1000
    static let routeNames = 400
    static let notes = 3000
    static let phoneNumber = 40
    static let websiteURL = 300
}

/// Abstraction over Spotlight indexing so the store can be exercised in tests.
@MainActor
protocol RestaurantSpotlightSyncing {
    func index(_ restaurant: Restaurant)
    func remove(id: UUID)
}

/// Production Spotlight synchronization backed by `SpotlightIndexer`.
@MainActor
struct LiveSpotlightSync: RestaurantSpotlightSyncing {
    func index(_ restaurant: Restaurant) {
        SpotlightIndexer.index(restaurant)
    }

    func remove(id: UUID) {
        SpotlightIndexer.remove(id: id)
    }
}

/// Validated, trimmed input for creating or updating a restaurant.
struct RestaurantDraft: Sendable {
    var name: String
    var address: String = ""
    var neighborhood: String = ""
    var latitude: Double?
    var longitude: Double?
    var cuisine: String = CuisinePreset.spanish.rawValue
    var verdict: Verdict = .liked
    var priceRange: PriceRange = .moderate
    var favoriteDishes: String = ""
    var routeNames: [String] = []
    var notes: String = ""
    var phoneNumber: String = ""
    var websiteURL: String = ""
    var photoData: Data?
    var lastVisitedAt: Date = .now
}

/// UI-friendly errors surfaced by `RestaurantStore`.
enum RestaurantStoreError: LocalizedError, Sendable {
    case emptyName
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyName:
            "El nombre del restaurante no puede estar vacío."
        case let .saveFailed(message):
            message
        }
    }
}

/// Deep module that owns every SwiftData mutation for restaurants and visits, plus the
/// post-commit Spotlight synchronization that must never run before persistence succeeds.
@MainActor
final class RestaurantStore {
    private let modelContext: ModelContext
    private let spotlight: any RestaurantSpotlightSyncing

    init(modelContext: ModelContext, spotlight: any RestaurantSpotlightSyncing = LiveSpotlightSync()) {
        self.modelContext = modelContext
        self.spotlight = spotlight
    }

    @discardableResult
    func saveRestaurant(_ draft: RestaurantDraft, updating existing: Restaurant? = nil) throws -> Restaurant {
        let name = trimmed(draft.name, limit: FieldLimit.name)
        guard !name.isEmpty else {
            throw RestaurantStoreError.emptyName
        }

        let address = trimmed(draft.address, limit: FieldLimit.address)
        let neighborhood = trimmed(draft.neighborhood, limit: FieldLimit.neighborhood)
        let favoriteDishes = trimmed(draft.favoriteDishes, limit: FieldLimit.favoriteDishes)
        let routeNamesRaw = String(Restaurant.serializeRouteNames(draft.routeNames).prefix(FieldLimit.routeNames))
        let notes = trimmed(draft.notes, limit: FieldLimit.notes)
        let phoneNumber = trimmed(draft.phoneNumber, limit: FieldLimit.phoneNumber)
        let websiteURL = trimmed(draft.websiteURL, limit: FieldLimit.websiteURL)

        let restaurant: Restaurant
        if let existing {
            existing.name = name
            existing.address = address
            existing.neighborhood = neighborhood
            existing.latitude = draft.latitude
            existing.longitude = draft.longitude
            existing.cuisine = draft.cuisine
            existing.verdict = draft.verdict
            existing.priceRange = draft.priceRange
            existing.favoriteDishes = favoriteDishes
            existing.routeNamesRaw = routeNamesRaw
            existing.notes = notes
            existing.phoneNumber = phoneNumber
            existing.websiteURL = websiteURL
            existing.photoData = draft.photoData
            existing.lastVisitedAt = draft.lastVisitedAt
            restaurant = existing
        } else {
            let created = Restaurant(
                name: name,
                address: address,
                neighborhood: neighborhood,
                latitude: draft.latitude,
                longitude: draft.longitude,
                cuisine: draft.cuisine,
                verdict: draft.verdict,
                priceRange: draft.priceRange,
                favoriteDishes: favoriteDishes,
                routeNames: Restaurant.parseRouteNames(routeNamesRaw),
                notes: notes,
                phoneNumber: phoneNumber,
                websiteURL: websiteURL,
                photoData: draft.photoData,
                lastVisitedAt: draft.lastVisitedAt
            )
            modelContext.insert(created)

            let initialVisit = VisitLog(
                date: draft.lastVisitedAt,
                verdict: draft.verdict,
                dishesOrdered: favoriteDishes,
                notes: notes,
                restaurant: created
            )
            modelContext.insert(initialVisit)

            restaurant = created
        }

        try commit("No se pudo guardar el restaurante.")
        spotlight.index(restaurant)
        syncRankingVote(for: restaurant)
        triggerRollingSnapshot()
        AnalyticsService.shared.record(.addRestaurantSaved)
        return restaurant
    }

    func toggleRepeatVerdict(for restaurant: Restaurant) throws {
        restaurant.verdict = restaurant.verdict == .repeatVisit ? .liked : .repeatVisit
        try commit("No se pudo guardar el cambio de valoración.")
        spotlight.index(restaurant)
        syncRankingVote(for: restaurant)
        triggerRollingSnapshot()
    }

    func deleteRestaurant(_ restaurant: Restaurant) throws {
        let id = restaurant.id
        let placeKey = RankingService.placeKey(
            name: restaurant.name,
            latitude: restaurant.latitude,
            longitude: restaurant.longitude
        )
        modelContext.delete(restaurant)
        try commit("No se pudo eliminar el restaurante.")
        spotlight.remove(id: id)
        if let placeKey {
            Task { await RankingService.shared.removeVote(for: placeKey) }
        }
        triggerRollingSnapshot()
    }

    @discardableResult
    func logVisit(
        for restaurant: Restaurant,
        date: Date,
        verdict: Verdict,
        dishesOrdered: String,
        favoriteDishes: String = "",
        avoidDishes: String = "",
        costPerPerson: Double? = nil,
        notes: String
    ) throws -> VisitLog {
        let visit = VisitLog(
            date: date,
            verdict: verdict,
            dishesOrdered: trimmed(dishesOrdered, limit: FieldLimit.favoriteDishes),
            favoriteDishes: trimmed(favoriteDishes, limit: FieldLimit.favoriteDishes),
            avoidDishes: trimmed(avoidDishes, limit: FieldLimit.avoidDishes),
            costPerPerson: Self.normalizedCost(costPerPerson),
            notes: trimmed(notes, limit: FieldLimit.notes),
            restaurant: restaurant
        )
        modelContext.insert(visit)

        restaurant.verdict = verdict
        if date > restaurant.lastVisitedAt {
            restaurant.lastVisitedAt = date
        }

        try commit("No se pudo guardar la visita.")
        spotlight.index(restaurant)
        syncRankingVote(for: restaurant)
        triggerRollingSnapshot()
        AnalyticsService.shared.record(.visitLogged)
        return visit
    }

    @discardableResult
    func updateVisit(
        _ visit: VisitLog,
        for restaurant: Restaurant,
        date: Date,
        verdict: Verdict,
        dishesOrdered: String,
        favoriteDishes: String = "",
        avoidDishes: String = "",
        costPerPerson: Double? = nil,
        notes: String
    ) throws -> VisitLog {
        visit.date = date
        visit.verdict = verdict
        visit.dishesOrdered = trimmed(dishesOrdered, limit: FieldLimit.favoriteDishes)
        visit.favoriteDishes = trimmed(favoriteDishes, limit: FieldLimit.favoriteDishes)
        visit.avoidDishes = trimmed(avoidDishes, limit: FieldLimit.avoidDishes)
        visit.costPerPerson = Self.normalizedCost(costPerPerson)
        visit.notes = trimmed(notes, limit: FieldLimit.notes)

        restaurant.verdict = verdict
        let latestDate = (restaurant.visits ?? []).map(\.date).max() ?? date
        restaurant.lastVisitedAt = latestDate

        try commit("No se pudo guardar la visita.")
        spotlight.index(restaurant)
        syncRankingVote(for: restaurant)
        triggerRollingSnapshot()
        AnalyticsService.shared.record(.visitLogged)
        return visit
    }

    /// Replaces the route names assigned to a restaurant, trimming and de-duplicating safely.
    func updateRoutes(_ routeNames: [String], for restaurant: Restaurant) throws {
        let raw = String(Restaurant.serializeRouteNames(routeNames).prefix(FieldLimit.routeNames))
        restaurant.routeNamesRaw = raw
        try commit("No se pudieron guardar las rutas.")
        triggerRollingSnapshot()
    }

    private static func normalizedCost(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    func deleteVisit(_ visit: VisitLog, from restaurant: Restaurant) throws {
        let visitID = visit.id
        modelContext.delete(visit)

        let remaining = (restaurant.visits ?? []).filter { $0.id != visitID }
        if let latest = remaining.map(\.date).max() {
            restaurant.lastVisitedAt = latest
        }

        try commit("No se pudo eliminar la visita.")
        spotlight.index(restaurant)
        syncRankingVote(for: restaurant)
        triggerRollingSnapshot()
    }

    private func triggerRollingSnapshot() {
        let allRestaurants = (try? modelContext.fetch(FetchDescriptor<Restaurant>())) ?? []
        RestaurantExporter.saveRollingSnapshotIfNeeded(from: allRestaurants)
    }

    private func syncRankingVote(for restaurant: Restaurant) {
        let name = restaurant.name
        let neighborhood = restaurant.neighborhood
        let cuisine = restaurant.cuisine
        let latitude = restaurant.latitude
        let longitude = restaurant.longitude
        let verdict = restaurant.verdict
        Task {
            await RankingService.shared.syncVote(
                name: name,
                neighborhood: neighborhood,
                cuisine: cuisine,
                latitude: latitude,
                longitude: longitude,
                verdict: verdict
            )
        }
    }

    // MARK: - Helpers

    private func trimmed(_ value: String, limit: Int) -> String {
        String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
    }

    /// Persists pending changes before any Spotlight or Widget side effect runs.
    private func commit(_ failureMessage: String) throws {
        do {
            try modelContext.save()
        } catch {
            storeLogger.error("SwiftData save failed: \(error.localizedDescription, privacy: .public)")
            throw RestaurantStoreError.saveFailed(failureMessage)
        }
        Self.syncWidgetSnapshot(from: modelContext)
        syncProximityRegionsIfNeeded()
    }

    private func syncProximityRegionsIfNeeded() {
        guard ProximityReminderService.isEnabled else { return }
        let descriptor = FetchDescriptor<Restaurant>()
        guard let restaurants = try? modelContext.fetch(descriptor) else { return }
        ProximityReminderService.shared.syncRegions(with: restaurants)
    }

    static func syncWidgetSnapshot(from modelContext: ModelContext) {
        let descriptor = FetchDescriptor<Restaurant>(sortBy: [SortDescriptor(\.lastVisitedAt, order: .reverse)])
        guard let restaurants = try? modelContext.fetch(descriptor) else { return }

        let toWidgetItem: (Restaurant) -> WidgetRestaurantItem = { restaurant in
            WidgetRestaurantItem(
                id: restaurant.id,
                name: restaurant.name,
                cuisine: restaurant.cuisine,
                neighborhood: restaurant.neighborhood,
                priceSymbol: restaurant.priceRange.rawValue,
                verdictRaw: restaurant.verdict.rawValue,
                verdictTitle: restaurant.verdict.title
            )
        }

        let repeatItems = restaurants.filter { $0.verdict == .repeatVisit }
        let featuredSource = repeatItems.first ?? restaurants.first(where: { $0.verdict == .liked }) ?? restaurants.first
        let snapshot = WidgetSnapshot(
            updatedAt: .now,
            totalCount: restaurants.count,
            repeatCount: repeatItems.count,
            featured: featuredSource.map(toWidgetItem),
            highlights: restaurants.prefix(3).map(toWidgetItem)
        )
        WidgetSnapshotStore.save(snapshot)
    }
}
