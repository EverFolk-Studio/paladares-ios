import Foundation
import OSLog
import SwiftData

private let migrationLogger = Logger(subsystem: "es.everfolkstudio.paladares", category: "CloudMigration")

/// One-time, idempotent migration from the local-only SwiftData store to the CloudKit-backed store.
@MainActor
enum CloudMigrationService {
    static let migrationCompletedKey = "paladares.migratedLocalStoreToCloud"

    /// Migrates any restaurants stored in the legacy/local store into `cloudContext` once.
    static func migrateLocalStoreIfNeeded(to cloudContext: ModelContext, schema: Schema) {
        guard !UserDefaults.standard.bool(forKey: migrationCompletedKey) else { return }

        let storeNames = ["PaladaresLocalStore", "PaladarLocalStore"]
        var migratedAny = false

        for storeName in storeNames {
            let localConfig = ModelConfiguration(
                storeName,
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            guard FileManager.default.fileExists(atPath: localConfig.url.path) else { continue }

            do {
                let localContainer = try ModelContainer(for: schema, configurations: [localConfig])
                let count = try migrate(from: localContainer.mainContext, to: cloudContext)
                if count > 0 {
                    migratedAny = true
                    migrationLogger.info("Migrated \(count) restaurant(s) from \(storeName, privacy: .public) to CloudKit store.")
                }
            } catch {
                migrationLogger.error("Failed to migrate \(storeName, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return
            }
        }

        UserDefaults.standard.set(true, forKey: migrationCompletedKey)
        if !migratedAny {
            migrationLogger.debug("No local restaurants needed CloudKit migration.")
        }
    }

    /// Copies missing `Restaurant` and `VisitLog` records from `sourceContext` into `destinationContext`.
    @discardableResult
    static func migrate(from sourceContext: ModelContext, to destinationContext: ModelContext) throws -> Int {
        let sourceRestaurants = try sourceContext.fetch(FetchDescriptor<Restaurant>())
        guard !sourceRestaurants.isEmpty else { return 0 }

        let existingDestination = try destinationContext.fetch(FetchDescriptor<Restaurant>())
        var existingIDs = Set(existingDestination.map(\.id))
        var migratedCount = 0

        for source in sourceRestaurants where !existingIDs.contains(source.id) {
            let copy = Restaurant(
                name: source.name,
                address: source.address,
                neighborhood: source.neighborhood,
                latitude: source.latitude,
                longitude: source.longitude,
                cuisine: source.cuisine,
                verdict: source.verdict,
                priceRange: source.priceRange,
                favoriteDishes: source.favoriteDishes,
                routeNames: source.routeNames,
                notes: source.notes,
                phoneNumber: source.phoneNumber,
                websiteURL: source.websiteURL,
                photoData: source.photoData,
                lastVisitedAt: source.lastVisitedAt
            )
            copy.id = source.id
            copy.createdAt = source.createdAt
            destinationContext.insert(copy)

            for visit in source.visits ?? [] {
                let visitCopy = VisitLog(
                    date: visit.date,
                    verdict: visit.verdict,
                    dishesOrdered: visit.dishesOrdered,
                    favoriteDishes: visit.favoriteDishes,
                    avoidDishes: visit.avoidDishes,
                    costPerPerson: visit.costPerPerson,
                    notes: visit.notes,
                    restaurant: copy
                )
                visitCopy.id = visit.id
                destinationContext.insert(visitCopy)
            }

            existingIDs.insert(copy.id)
            migratedCount += 1
        }

        if migratedCount > 0 {
            try destinationContext.save()
        }
        return migratedCount
    }
}
