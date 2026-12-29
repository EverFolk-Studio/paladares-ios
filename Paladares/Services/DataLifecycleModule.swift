import CoreLocation
import Foundation
import SwiftData

/// Snapshot of user privacy and notification toggle states returned after lifecycle changes.
struct DataLifecycleState: Equatable, Sendable {
    var spotlightEnabled: Bool
    var rankingEnabled: Bool
    var reminderEnabled: Bool
    var proximityEnabled: Bool

    @MainActor
    static func current() -> DataLifecycleState {
        DataLifecycleState(
            spotlightEnabled: SpotlightIndexer.isEnabled,
            rankingEnabled: RankingService.isParticipationEnabled,
            reminderEnabled: ReminderService.isEnabled,
            proximityEnabled: ProximityReminderService.isEnabled
        )
    }
}

/// Deep module unifying backup export/import, permission toggles, and atomic local data deletion.
@MainActor
enum DataLifecycleModule {
    static func exportBackup(from restaurants: [Restaurant]) -> URL? {
        guard !restaurants.isEmpty else { return nil }
        return RestaurantExporter.exportJSON(from: restaurants)
    }

    static func cleanupBackupPreview() {
        RestaurantExporter.cleanupBackupFile()
    }

    static func importBackup(
        from url: URL,
        modelContext: ModelContext,
        existing: [Restaurant]
    ) throws -> Int {
        let store = RestaurantStore(modelContext: modelContext)
        return try RestaurantExporter.importJSON(from: url, into: store, existing: existing)
    }

    static func setSpotlightEnabled(_ enabled: Bool, restaurants: [Restaurant]) {
        SpotlightIndexer.setEnabled(enabled, restaurants: restaurants)
    }

    static func setRankingEnabled(_ enabled: Bool) {
        RankingService.setParticipationEnabled(enabled)
    }

    static func setWeeklyRemindersEnabled(_ enabled: Bool, restaurants: [Restaurant]) async -> Bool {
        await ReminderService.setEnabled(enabled, restaurants: restaurants)
    }

    static func setProximityRemindersEnabled(
        _ enabled: Bool,
        restaurants: [Restaurant],
        around coordinate: CLLocationCoordinate2D?
    ) async -> Bool {
        await ProximityReminderService.shared.setEnabled(
            enabled,
            restaurants: restaurants,
            around: coordinate
        )
    }

    /// Atomically removes all local SwiftData records, exported files, Spotlight index,
    /// anonymous ranking token, shared inbox items, and local notification schedules.
    static func wipeAllLocalData(modelContext: ModelContext) async throws -> DataLifecycleState {
        let visits = try modelContext.fetch(FetchDescriptor<VisitLog>())
        for visit in visits {
            modelContext.delete(visit)
        }
        let allRestaurants = try modelContext.fetch(FetchDescriptor<Restaurant>())
        for restaurant in allRestaurants {
            modelContext.delete(restaurant)
        }
        try modelContext.save()

        RestaurantExporter.cleanupExportedFiles()
        SpotlightIndexer.removeAll()
        RankingService.resetAnonymousVoterToken()
        SharedInboxStore.clearAll()
        RestaurantStore.syncWidgetSnapshot(from: modelContext)

        _ = await ReminderService.setEnabled(false, restaurants: [])
        _ = await ProximityReminderService.shared.setEnabled(false, restaurants: [])
        AnalyticsService.shared.record(.dataDeleted)

        return DataLifecycleState(
            spotlightEnabled: SpotlightIndexer.isEnabled,
            rankingEnabled: false,
            reminderEnabled: false,
            proximityEnabled: false
        )
    }
}
