import AppIntents
import Foundation
import SwiftData

/// Shared SwiftData lookup helper for Siri & Shortcuts AppIntents.
@MainActor
enum PaladaresIntentData {
    static func fetchRestaurants() throws -> [Restaurant] {
        let schema = Schema(versionedSchema: PaladaresSchemaV1.self)
        let cloudConfig = ModelConfiguration(
            "PaladaresStore",
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .automatic
        )
        let container: ModelContainer
        if let cloud = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
            container = cloud
        } else {
            let localConfig = ModelConfiguration(
                "PaladaresLocalStore",
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            container = try ModelContainer(for: schema, configurations: [localConfig])
        }
        let descriptor = FetchDescriptor<Restaurant>(sortBy: [SortDescriptor(\.lastVisitedAt, order: .reverse)])
        return try container.mainContext.fetch(descriptor)
    }

    static func pickRecommendation(from restaurants: [Restaurant]) -> Restaurant? {
        let repeatPool = restaurants.filter { $0.verdict == .repeatVisit }
        if let pick = repeatPool.randomElement() {
            return pick
        }
        let likedPool = restaurants.filter { $0.verdict == .liked }
        return (likedPool.isEmpty ? restaurants : likedPool).randomElement()
    }

    static func findBestMatch(named query: String, in restaurants: [Restaurant]) -> Restaurant? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return restaurants.first { $0.name.localizedStandardContains(trimmed) }
    }
}

/// Picks a random favorite restaurant to help decide where to eat.
struct PickRandomRestaurantIntent: AppIntent {
    static let title: LocalizedStringResource = "¿Dónde vamos hoy?"
    static let description = IntentDescription("Elige al azar un restaurante de tu lista de favoritos en Paladares.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let restaurants = try PaladaresIntentData.fetchRestaurants()
        guard let pick = PaladaresIntentData.pickRecommendation(from: restaurants) else {
            return .result(dialog: "Tu diario de Paladares todavía está vacío. Añade un restaurante primero.")
        }

        let place = pick.neighborhood.isEmpty ? pick.cuisine : "\(pick.cuisine) en \(pick.neighborhood)"
        let dishes = pick.favoriteDishes.isEmpty ? "" : " Qué pedir: \(pick.favoriteDishes)."
        return .result(dialog: "Hoy podéis ir a \(pick.name) (\(place), \(pick.priceRange.rawValue)).\(dishes)")
    }
}

/// Reads back saved favorite dishes and verdict for a given restaurant name.
struct WhatToOrderIntent: AppIntent {
    static let title: LocalizedStringResource = "¿Qué pedir en un restaurante?"
    static let description = IntentDescription("Consulta tus platos favoritos y valoración guardados en Paladares.")

    @Parameter(title: "Restaurante")
    var restaurantName: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let restaurants = try PaladaresIntentData.fetchRestaurants()
        guard let match = PaladaresIntentData.findBestMatch(named: restaurantName, in: restaurants) else {
            return .result(dialog: "No encontré ningún restaurante llamado \(restaurantName) en Paladares.")
        }

        if match.favoriteDishes.isEmpty {
            return .result(dialog: "\(match.name) está marcado como \(match.verdict.title), pero aún no tienes platos guardados.")
        }
        return .result(dialog: "En \(match.name) (\(match.verdict.title)): \(match.favoriteDishes).")
    }
}

/// Exposes ready-to-use Siri & Spotlight shortcuts.
struct PaladaresShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PickRandomRestaurantIntent(),
            phrases: [
                "¿Dónde vamos hoy con \(.applicationName)?",
                "Elige un restaurante en \(.applicationName)"
            ],
            shortTitle: "¿Dónde vamos hoy?",
            systemImageName: "dice"
        )
        AppShortcut(
            intent: WhatToOrderIntent(),
            phrases: [
                "Qué pedir en \(.applicationName)",
                "Consulta mis platos en \(.applicationName)"
            ],
            shortTitle: "¿Qué pedir?",
            systemImageName: "fork.knife"
        )
    }
}
