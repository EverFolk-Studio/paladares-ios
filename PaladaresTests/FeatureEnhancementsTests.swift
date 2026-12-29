import CoreLocation
import Foundation
import SwiftData
import Testing
@testable import Paladares

@Suite("Paladares Feature Enhancements Tests", .serialized)
struct FeatureEnhancementsTests {
    @MainActor
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: PaladaresSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    // MARK: - RestaurantExporter rolling snapshots

    @MainActor
    private func resetRollingSnapshotState(testKey: String) {
        RestaurantExporter.testLastSnapshotDateKeyOverride = testKey
        let testDir = RestaurantExporter.rollingSnapshotsDirectory
        RestaurantExporter.deleteRollingSnapshots()
        // Ensure directory is clean
        let fileManager = FileManager.default
        if let items = try? fileManager.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil) {
            for item in items where item.lastPathComponent.hasPrefix("paladares-auto-") {
                try? fileManager.removeItem(at: item)
            }
        }
    }

    @Test("RestaurantExporter rolling snapshot keeps max 3 files and cleans up with deleteRollingSnapshots")
    @MainActor
    func rollingSnapshotRotation() throws {
        let testKey = "test.rollingSnapshotRotation"
        resetRollingSnapshotState(testKey: testKey)
        defer { RestaurantExporter.testLastSnapshotDateKeyOverride = nil }

        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let store = RestaurantStore(modelContext: context)

        // Create a few restaurants
        let r1 = try store.saveRestaurant(RestaurantDraft(name: "Restaurante Uno", verdict: .liked))
        let r2 = try store.saveRestaurant(RestaurantDraft(name: "Restaurante Dos", verdict: .repeatVisit))
        let allRestaurants = [r1, r2]
        resetRollingSnapshotState(testKey: testKey)

        let testDir = RestaurantExporter.rollingSnapshotsDirectory

        // Clean up any existing test snapshots first
        #expect((try? FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil))?.filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }.count == 0)

        // Day 1: Create first snapshot
        let day1 = Date(timeIntervalSince1970: 1_700_000_000) // 2023-11-14
        let day1Str = RestaurantExporter.snapshotDateFormatter.string(from: day1)
        RestaurantExporter.saveRollingSnapshot(from: allRestaurants, date: day1)
        var snapshots = try FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }
        #expect(snapshots.count == 1)
        #expect(snapshots[0].lastPathComponent == "paladares-auto-\(day1Str).json")

        // Day 2: Create second snapshot
        let day2 = Date(timeIntervalSince1970: 1_700_086_400) // 2023-11-15
        let day2Str = RestaurantExporter.snapshotDateFormatter.string(from: day2)
        RestaurantExporter.saveRollingSnapshot(from: allRestaurants, date: day2)
        snapshots = try FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }
        #expect(snapshots.count == 2)
        let names2 = Set(snapshots.map(\.lastPathComponent))
        #expect(names2 == Set(["paladares-auto-\(day1Str).json", "paladares-auto-\(day2Str).json"]))

        // Day 3: Create third snapshot
        let day3 = Date(timeIntervalSince1970: 1_700_172_800) // 2023-11-16
        let day3Str = RestaurantExporter.snapshotDateFormatter.string(from: day3)
        RestaurantExporter.saveRollingSnapshot(from: allRestaurants, date: day3)
        snapshots = try FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }
        #expect(snapshots.count == 3)

        // Day 4: Create fourth snapshot -> should prune oldest (day1)
        let day4 = Date(timeIntervalSince1970: 1_700_259_200) // 2023-11-17
        let day4Str = RestaurantExporter.snapshotDateFormatter.string(from: day4)
        RestaurantExporter.saveRollingSnapshot(from: allRestaurants, date: day4)
        snapshots = try FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }
        #expect(snapshots.count == 3, "Should keep only 3 most recent snapshots")
        let names4 = Set(snapshots.map(\.lastPathComponent))
        #expect(!names4.contains("paladares-auto-\(day1Str).json"), "Oldest snapshot should be pruned")
        #expect(names4 == Set(["paladares-auto-\(day2Str).json", "paladares-auto-\(day3Str).json", "paladares-auto-\(day4Str).json"]))

        // Day 5: Create fifth snapshot -> should prune day2
        let day5 = Date(timeIntervalSince1970: 1_700_345_600) // 2023-11-18
        let day5Str = RestaurantExporter.snapshotDateFormatter.string(from: day5)
        RestaurantExporter.saveRollingSnapshot(from: allRestaurants, date: day5)
        snapshots = try FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }
        #expect(snapshots.count == 3)
        let names5 = Set(snapshots.map(\.lastPathComponent))
        #expect(!names5.contains("paladares-auto-\(day2Str).json"))
        #expect(names5 == Set(["paladares-auto-\(day3Str).json", "paladares-auto-\(day4Str).json", "paladares-auto-\(day5Str).json"]))

        // Test deleteRollingSnapshots removes all
        RestaurantExporter.deleteRollingSnapshots()
        snapshots = try FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }
        #expect(snapshots.isEmpty, "deleteRollingSnapshots should remove all snapshot files")

        // Verify UserDefaults key is cleared
        #expect(UserDefaults.standard.string(forKey: testKey) == nil)
    }

    @Test("RestaurantExporter saveRollingSnapshotIfNeeded runs at most once per day")
    @MainActor
    func rollingSnapshotOncePerDay() throws {
        let testKey = "test.rollingSnapshotOncePerDay"
        resetRollingSnapshotState(testKey: testKey)
        defer { RestaurantExporter.testLastSnapshotDateKeyOverride = nil }

        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let store = RestaurantStore(modelContext: context)

        let restaurant = try store.saveRestaurant(RestaurantDraft(name: "Test", verdict: .liked))
        resetRollingSnapshotState(testKey: testKey)

        let testDate = Date(timeIntervalSince1970: 1_700_000_000)

        // Force first snapshot
        RestaurantExporter.saveRollingSnapshotIfNeeded(from: [restaurant], date: testDate)

        let testDir = RestaurantExporter.rollingSnapshotsDirectory
        var snapshots = try FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }
        let firstCount = snapshots.count
        #expect(firstCount == 1)

        // Call again with same date -> should NOT create another snapshot
        RestaurantExporter.saveRollingSnapshotIfNeeded(from: [restaurant], date: testDate)
        snapshots = try FileManager.default.contentsOfDirectory(at: testDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("paladares-auto-") }
        #expect(snapshots.count == firstCount, "Should not create duplicate snapshot on same day")

        // Clean up
        RestaurantExporter.deleteRollingSnapshots()
    }

    // MARK: - VisitLog new fields

    @Test("VisitLog exposes favoriteDishes, avoidDishes and costPerPerson with safe CloudKit defaults")
    func visitLogDefaults() {
        let visit = VisitLog()
        #expect(visit.favoriteDishes.isEmpty)
        #expect(visit.avoidDishes.isEmpty)
        #expect(visit.costPerPerson == nil)
    }

    @Test("RestaurantStore persists, trims and edits visit dish highlights and per-person cost")
    @MainActor
    func visitLogPersistsNewFields() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let store = RestaurantStore(modelContext: context)

        let restaurant = try store.saveRestaurant(RestaurantDraft(name: "Casa Lucio", verdict: .liked))

        let visit = try store.logVisit(
            for: restaurant,
            date: .now,
            verdict: .repeatVisit,
            dishesOrdered: "  Huevos rotos  ",
            favoriteDishes: "  Huevos rotos  ",
            avoidDishes: "  Postre casero  ",
            costPerPerson: 28.5,
            notes: "  Muy bien  "
        )

        #expect(visit.favoriteDishes == "Huevos rotos")
        #expect(visit.avoidDishes == "Postre casero")
        #expect(visit.costPerPerson == 28.5)

        try store.updateVisit(
            visit,
            for: restaurant,
            date: visit.date,
            verdict: .repeatVisit,
            dishesOrdered: "Huevos rotos",
            favoriteDishes: "  Croquetas  ",
            avoidDishes: "",
            costPerPerson: -10,
            notes: "Actualizada"
        )

        #expect(visit.favoriteDishes == "Croquetas")
        #expect(visit.avoidDishes.isEmpty)
        #expect(visit.costPerPerson == nil)

        let fetched = try context.fetch(FetchDescriptor<VisitLog>())
        let savedVisit = try #require(fetched.first { $0.id == visit.id })
        #expect(savedVisit.favoriteDishes == "Croquetas")
        #expect(savedVisit.costPerPerson == nil)

        // Export includes the new fields for future backups.
        try store.updateVisit(
            visit,
            for: restaurant,
            date: visit.date,
            verdict: .repeatVisit,
            dishesOrdered: "Huevos rotos",
            favoriteDishes: "Croquetas",
            avoidDishes: "Postre",
            costPerPerson: 32,
            notes: ""
        )
        let url = try #require(RestaurantExporter.exportJSON(from: [restaurant]))
        let json = try String(contentsOf: url, encoding: .utf8)
        #expect(json.contains("Croquetas"))
        #expect(json.contains("Postre"))
        #expect(json.contains("32"))
        RestaurantExporter.cleanupBackupFile()
    }

    // MARK: - Food roulette

    @Test("FoodRouletteFilter filters candidates by verdict, max price and max distance")
    @MainActor
    func rouletteFiltering() {
        let origin = CLLocationCoordinate2D(latitude: 40.4168, longitude: -3.7038)
        let nearCoordinate = CLLocationCoordinate2D(latitude: 40.4188, longitude: -3.7038) // ~220 m
        let farCoordinate = CLLocationCoordinate2D(latitude: 40.4668, longitude: -3.7038) // ~5.5 km

        let cheapNearWant = Restaurant(
            name: "Barato Cerca Por Probar",
            latitude: nearCoordinate.latitude,
            longitude: nearCoordinate.longitude,
            verdict: .wantToTry,
            priceRange: .budget
        )
        let expensiveNearWant = Restaurant(
            name: "Caro Cerca Por Probar",
            latitude: nearCoordinate.latitude,
            longitude: nearCoordinate.longitude,
            verdict: .wantToTry,
            priceRange: .fineDining
        )
        let cheapFarWant = Restaurant(
            name: "Barato Lejos Por Probar",
            latitude: farCoordinate.latitude,
            longitude: farCoordinate.longitude,
            verdict: .wantToTry,
            priceRange: .budget
        )
        let moderateRepeat = Restaurant(
            name: "Moderado Cerca Repetiria",
            latitude: nearCoordinate.latitude,
            longitude: nearCoordinate.longitude,
            verdict: .repeatVisit,
            priceRange: .moderate
        )
        let noCoordinatesWant = Restaurant(
            name: "Sin Coordenadas Por Probar",
            verdict: .wantToTry,
            priceRange: .budget
        )
        let disliked = Restaurant(
            name: "Descartado",
            latitude: nearCoordinate.latitude,
            longitude: nearCoordinate.longitude,
            verdict: .disliked,
            priceRange: .budget
        )

        let all = [cheapNearWant, expensiveNearWant, cheapFarWant, moderateRepeat, noCoordinatesWant, disliked]

        let wantToTry = FoodRouletteFilter(verdict: .wantToTry)
            .candidates(from: all, userCoordinate: origin)
        #expect(Set(wantToTry.map(\.name)) == Set([
            cheapNearWant.name, expensiveNearWant.name, cheapFarWant.name, noCoordinatesWant.name
        ]))

        let repeatOnly = FoodRouletteFilter(verdict: .repeatVisit)
            .candidates(from: all, userCoordinate: origin)
        #expect(repeatOnly.map(\.name) == [moderateRepeat.name])

        let everything = FoodRouletteFilter(verdict: .all)
            .candidates(from: all, userCoordinate: origin)
        #expect(everything.count == all.count)

        let maxModerate = FoodRouletteFilter(verdict: .wantToTry, maxPrice: .moderate)
            .candidates(from: all, userCoordinate: origin)
        #expect(Set(maxModerate.map(\.name)) == Set([
            cheapNearWant.name, cheapFarWant.name, noCoordinatesWant.name
        ]))

        let withinOneKm = FoodRouletteFilter(
            verdict: .wantToTry,
            maxPrice: nil,
            maxDistanceMeters: 1_000
        ).candidates(from: all, userCoordinate: origin)
        #expect(Set(withinOneKm.map(\.name)) == Set([cheapNearWant.name, expensiveNearWant.name]))

        // Without user location the distance filter is ignored rather than discarding everything.
        let noLocation = FoodRouletteFilter(
            verdict: .wantToTry,
            maxPrice: nil,
            maxDistanceMeters: 1_000
        ).candidates(from: all, userCoordinate: nil)
        #expect(noLocation.count == 4)
    }

    @Test("Distance and cost formatters use Spanish conventions")
    func distanceAndCostFormatting() {
        #expect(DistanceFormatter.string(meters: 420) == "420 m")
        #expect(DistanceFormatter.string(meters: 1_800) == "1,8 km")
        #expect(DistanceFormatter.string(meters: 1_000) == "1 km")
        #expect(DistanceFormatter.string(meters: -5).isEmpty)

        #expect(CostFormatter.perPerson(25) == "25 €")
        #expect(CostFormatter.perPerson(25.5) == "25,5 €")
    }

    // MARK: - Routes

    @Test("Restaurant routeNames parses separators and removes case-insensitive duplicates")
    func routeNamesParsing() {
        let restaurant = Restaurant(name: "La Tasca")
        restaurant.routeNames = ["Tapas Centro", " escapada Cádiz ", "tapas centro", "", "Tapas Centro"]
        #expect(restaurant.routeNamesRaw == "Tapas Centro, escapada Cádiz")
        #expect(restaurant.routeNames == ["Tapas Centro", "escapada Cádiz"])

        restaurant.routeNamesRaw = "Ruta 1; Ruta 2 | ruta 1\nRuta 3,  "
        #expect(restaurant.routeNames == ["Ruta 1", "Ruta 2", "Ruta 3"])
    }

    @Test("RoutePackage export/import creates wantToTry restaurants on the route and skips duplicates")
    @MainActor
    func routePackageExportImport() throws {
        let sourceContainer = try makeInMemoryContainer()
        let sourceStore = RestaurantStore(modelContext: sourceContainer.mainContext)

        let r1 = try sourceStore.saveRestaurant(RestaurantDraft(
            name: "Casa Brava",
            address: "Calle de Ponzano 42",
            neighborhood: "Chamberí",
            latitude: 40.4398,
            longitude: -3.6992,
            cuisine: "Española",
            verdict: .repeatVisit,
            priceRange: .moderate,
            favoriteDishes: "Torreznos",
            routeNames: ["Tapas Centro"]
        ))
        let r2 = try sourceStore.saveRestaurant(RestaurantDraft(
            name: "La Venencia",
            address: "Calle de Echegaray 7",
            neighborhood: "Barrio de las Letras",
            verdict: .liked,
            priceRange: .budget,
            favoriteDishes: "Manzanilla",
            routeNames: ["Tapas Centro"]
        ))

        let url = try #require(RestaurantExporter.exportRoute(title: "Tapas Centro", restaurants: [r1, r2]))
        #expect(FileManager.default.fileExists(atPath: url.path))

        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let package = try decoder.decode(RoutePackage.self, from: data)
        #expect(package.title == "Tapas Centro")
        #expect(package.restaurants.count == 2)
        #expect(package.restaurants.first?.routeNames == ["Tapas Centro"])

        let destinationContainer = try makeInMemoryContainer()
        let destinationContext = destinationContainer.mainContext
        let destinationStore = RestaurantStore(modelContext: destinationContext)

        let firstImport = try RestaurantExporter.importRoute(data: data, into: destinationStore, existing: [])
        #expect(firstImport.routeTitle == "Tapas Centro")
        #expect(firstImport.importedCount == 2)
        #expect(firstImport.skippedCount == 0)

        let imported = try destinationContext.fetch(FetchDescriptor<Restaurant>())
        #expect(imported.count == 2)
        #expect(imported.allSatisfy { $0.verdict == .wantToTry })
        #expect(imported.allSatisfy { $0.routeNames == ["Tapas Centro"] })
        #expect(Set(imported.map(\.name)) == Set(["Casa Brava", "La Venencia"]))

        // Re-importing the same route must not duplicate restaurants.
        let secondImport = try RestaurantExporter.importRoute(data: data, into: destinationStore, existing: imported)
        #expect(secondImport.importedCount == 0)
        #expect(secondImport.skippedCount == 2)
        #expect(try destinationContext.fetch(FetchDescriptor<Restaurant>()).count == 2)

        // A pre-existing restaurant with the same name and address (different id) is also skipped.
        let existingRestaurant = Restaurant(name: "Casa Brava", address: "Calle de Ponzano 42")
        destinationContext.insert(existingRestaurant)
        try destinationContext.save()
        let existing = try destinationContext.fetch(FetchDescriptor<Restaurant>())
        let thirdImport = try RestaurantExporter.importRoute(data: data, into: destinationStore, existing: existing)
        #expect(thirdImport.importedCount == 0)
        #expect(try destinationContext.fetch(FetchDescriptor<Restaurant>()).count == 3)

        try? FileManager.default.removeItem(at: url)
    }

    @Test("RouteGrouping aggregates restaurants into case-insensitive routes")
    func routeGrouping() {
        let a = Restaurant(name: "A", routeNames: ["Tapas Centro"])
        let b = Restaurant(name: "B", routeNames: ["tapas centro", "Escapada Cádiz"])
        let c = Restaurant(name: "C", routeNames: ["Escapada Cádiz"])

        let groups = RouteGrouping.groups(from: [a, b, c])
        #expect(groups.count == 2)
        #expect(groups.first(where: { $0.name == "Tapas Centro" })?.restaurants.map(\.name) == ["A", "B"])
        #expect(groups.first(where: { $0.name == "Escapada Cádiz" })?.restaurants.map(\.name) == ["B", "C"])
    }

    // MARK: - Directions & proximity

    @Test("DirectionsService builds app and web fallback URLs for Google Maps and Waze")
    func directionsURLs() {
        let googleApp = DirectionsService.googleMapsAppURL(latitude: 40.4168, longitude: -3.7038)
        #expect(googleApp?.scheme == "comgooglemaps")
        #expect(googleApp?.absoluteString.contains("40.416800,-3.703800") == true)

        let googleWeb = DirectionsService.googleMapsWebURL(latitude: 40.4168, longitude: -3.7038)
        #expect(googleWeb?.host == "www.google.com")
        let googleComponents = URLComponents(url: googleWeb!, resolvingAgainstBaseURL: false)
        #expect(googleComponents?.queryItems?.first(where: { $0.name == "api" })?.value == "1")

        let wazeApp = DirectionsService.wazeAppURL(latitude: 40.4168, longitude: -3.7038)
        #expect(wazeApp?.scheme == "waze")
        #expect(wazeApp?.absoluteString == "waze://?ll=40.416800,-3.703800&navigate=yes")

        let wazeWeb = DirectionsService.wazeWebURL(latitude: 40.4168, longitude: -3.7038)
        #expect(wazeWeb?.host == "www.waze.com")
        #expect(wazeWeb?.absoluteString.contains("navigate=yes") == true)

        #expect(DirectionsService.wazeAppURL(latitude: .nan, longitude: 0) == nil)
    }

    @Test("ProximityReminderService selects up to 20 nearest wantToTry regions with 350 m radius")
    @MainActor
    func proximityRegionSelection() {
        let origin = CLLocationCoordinate2D(latitude: 40.4168, longitude: -3.7038)
        var restaurants: [Restaurant] = []
        for index in 0..<25 {
            let offset = Double(index + 1) * 0.001
            restaurants.append(Restaurant(
                name: "Por probar \(index)",
                latitude: origin.latitude + offset,
                longitude: origin.longitude,
                verdict: .wantToTry
            ))
        }
        // Non-candidates must never be monitored.
        restaurants.append(Restaurant(
            name: "Repetiría Cerca",
            latitude: origin.latitude,
            longitude: origin.longitude,
            verdict: .repeatVisit
        ))
        restaurants.append(Restaurant(
            name: "Sin Coordenadas",
            verdict: .wantToTry
        ))

        let regions = ProximityReminderService.regionsToMonitor(for: restaurants, around: origin)
        #expect(regions.count == 20)
        #expect(regions.allSatisfy { $0.radius == 350 })
        #expect(regions.allSatisfy { $0.notifyOnEntry && !$0.notifyOnExit })
        let noCoordinatesID = try! #require(restaurants.last).id.uuidString
        #expect(regions.allSatisfy { $0.identifier != noCoordinatesID })

        let closest = restaurants[0]
        #expect(regions.first?.identifier == closest.id.uuidString)
        #expect(!regions.contains(where: { $0.identifier == restaurants[24].id.uuidString }))
    }

    // MARK: - RankingEntry coordinates

    @Test("RankingEntry decodes with and without coordinates and validates its coordinate")
    func rankingEntryCoordinatesDecoding() throws {
        let withCoordinates = """
        {"id":"a","name":"Casa Brava","neighborhood":"Chamberí","cuisine":"Española","count":14,"latitude":40.4398,"longitude":-3.6992}
        """
        let entryWith = try JSONDecoder().decode(RankingEntry.self, from: Data(withCoordinates.utf8))
        #expect(entryWith.latitude == 40.4398)
        #expect(entryWith.longitude == -3.6992)
        let coordinate = try #require(entryWith.coordinate)
        #expect(coordinate.latitude == 40.4398)
        #expect(coordinate.longitude == -3.6992)

        let withoutCoordinates = """
        {"id":"b","name":"Asador El Roble","neighborhood":"Centro","cuisine":"Carnes","count":9}
        """
        let entryWithout = try JSONDecoder().decode(RankingEntry.self, from: Data(withoutCoordinates.utf8))
        #expect(entryWithout.latitude == nil)
        #expect(entryWithout.longitude == nil)
        #expect(entryWithout.coordinate?.latitude == nil)

        let zeroCoordinates = RankingEntry(
            id: "c", name: "Null Island", neighborhood: "", cuisine: "", count: 1,
            latitude: 0, longitude: 0
        )
        #expect(zeroCoordinates.coordinate?.latitude == nil)

        let nonFinite = RankingEntry(
            id: "d", name: "NaN", neighborhood: "", cuisine: "", count: 1,
            latitude: .nan, longitude: -3.7
        )
        #expect(nonFinite.coordinate?.latitude == nil)
    }

    @Test("ProximityReminderService enforces a 24 hour cooldown per restaurant")
    @MainActor
    func proximityCooldown() throws {
        let suiteName = "paladares-proximity-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let restaurantID = UUID()
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        #expect(ProximityReminderService.canNotify(restaurantID: restaurantID, now: now, defaults: defaults))

        ProximityReminderService.markNotified(restaurantID: restaurantID, at: now, defaults: defaults)
        #expect(!ProximityReminderService.canNotify(
            restaurantID: restaurantID,
            now: now.addingTimeInterval(23 * 3_600),
            defaults: defaults
        ))
        #expect(ProximityReminderService.canNotify(
            restaurantID: restaurantID,
            now: now.addingTimeInterval(24 * 3_600),
            defaults: defaults
        ))
    }

    // MARK: - Tip Jar (StoreKit 2)

    @Test("TipJarStore exposes the three consumable product identifiers in order")
    @MainActor
    func tipJarProductIdentifiers() {
        #expect(TipJarStore.productIDs == [
            "es.everfolkstudio.paladares.tip.coffee",
            "es.everfolkstudio.paladares.tip.tapas",
            "es.everfolkstudio.paladares.tip.dinner",
        ])
        #expect(TipJarStore.tiers.map(\.id) == TipJarStore.productIDs)
        #expect(TipJarStore.tiers.count == 3)

        let store = TipJarStore(defaults: UserDefaults(suiteName: "tip-tests-\(UUID().uuidString)")!, startsListening: false)
        #expect(store.products.isEmpty)
        #expect(store.isLoading == false)
        #expect(store.isPurchasing == false)
        #expect(store.thankYouMessage == nil)
        #expect(store.errorMessage == nil)
    }

    @Test("TipJarStore tiers are ordered by ascending price and carry expected metadata")
    @MainActor
    func tipJarTierMetadataAndOrdering() throws {
        let tiers = TipJarStore.tiers
        let prices = tiers.map { ($0.fallbackPrice as NSDecimalNumber).doubleValue }
        #expect(prices == prices.sorted())
        let expectedPrices = [1.99, 4.99, 9.99]
        #expect(prices.count == expectedPrices.count)
        #expect(zip(prices, expectedPrices).allSatisfy { abs($0 - $1) < 0.0001 })
        #expect(tiers.map { $0.fallbackPriceText.replacingOccurrences(of: "\u{00A0}", with: " ") } == ["1,99 €", "4,99 €", "9,99 €"])

        let coffee = try #require(TipJarStore.tier(for: TipJarStore.coffeeID))
        #expect(coffee.title == "Café para Paladares")
        #expect(coffee.icon == "cup.and.saucer.fill")

        let tapas = try #require(TipJarStore.tier(for: TipJarStore.tapasID))
        #expect(tapas.title == "Ración de tapas")
        #expect(tapas.icon == "fork.knife")

        let dinner = try #require(TipJarStore.tier(for: TipJarStore.dinnerID))
        #expect(dinner.title == "Cena completa")
        #expect(dinner.icon == "sparkles")

        #expect(TipJarStore.tier(for: "es.everfolkstudio.paladares.unknown") == nil)

        // Local StoreKit configuration mirrors the three consumables and ascending prices.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let configURL = root.appendingPathComponent("Paladares/App/Paladares.storekit")
        let data = try Data(contentsOf: configURL)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let products = try #require(json["products"] as? [[String: Any]])
        #expect(products.count == 3)
        let configIDs = products.compactMap { $0["productID"] as? String }
        #expect(Set(configIDs) == Set(TipJarStore.productIDs))
        #expect(products.allSatisfy { ($0["type"] as? String) == "Consumable" })
        let configPrices = products.compactMap { $0["displayPrice"] as? String }.compactMap { Double($0) }
        #expect(configPrices == [1.99, 4.99, 9.99])
        #expect(configPrices == configPrices.sorted())
    }

    @Test("TipJarStore contains no secrets or local paths")
    func tipJarHasNoSecretsOrLocalPaths() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = root.appendingPathComponent("Paladares/Services/TipJarStore.swift")
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        let forbidden = [
            "/Users/",
            "/private/var/",
            "sk_live_",
            "sk_test_",
            "BEGIN PRIVATE KEY",
            "Bearer ",
            "secret",
            "password",
        ]
        for needle in forbidden {
            #expect(!source.lowercased().contains(needle.lowercased()), "TipJarStore must not contain \(needle)")
        }

        let metadata = TipJarStore.tiers.map { "\($0.id) \($0.title) \($0.icon)" }.joined(separator: "\n")
        for needle in forbidden {
            #expect(!metadata.lowercased().contains(needle.lowercased()))
        }
    }

    // MARK: - Consent, legal documents and deletion

    @Test("AuthSessionStore records consent timestamp and clears it on account deletion")
    @MainActor
    func authConsentLifecycle() throws {
        let suiteName = "paladares-consent-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let emptyConfig = OAuthConfiguration(
            googleClientID: nil,
            googleReversedClientID: nil,
            githubClientID: nil,
            githubTokenExchangeURL: nil
        )

        let store = AuthSessionStore(configuration: emptyConfig, defaults: defaults)
        #expect(store.consentAcceptedAt == nil)
        #expect(!store.hasAcceptedConsent)

        let acceptedAt = Date(timeIntervalSince1970: 1_800_000_000)
        store.recordConsent(acceptedAt: acceptedAt)
        #expect(store.consentAcceptedAt == acceptedAt)
        #expect(store.hasAcceptedConsent)
        #expect(defaults.object(forKey: AuthSessionStore.consentAcceptedAtKey) as? Date == acceptedAt)

        // Consent persists across store instances until the account is deleted.
        let reloaded = AuthSessionStore(configuration: emptyConfig, defaults: defaults)
        #expect(reloaded.consentAcceptedAt == acceptedAt)
        #expect(reloaded.hasAcceptedConsent)

        store.deleteAccount()
        #expect(store.consentAcceptedAt == nil)
        #expect(!store.hasAcceptedConsent)
        #expect(defaults.object(forKey: AuthSessionStore.consentAcceptedAtKey) == nil)
    }

    @Test("AuthUserSession expires based on expiresAt and decodes legacy sessions without expiresAt")
    func authUserSessionExpiration() throws {
        let expired = AuthUserSession(
            provider: .apple,
            userID: "user-1",
            displayName: "Usuario",
            email: "user@example.com",
            expiresAt: Date.now.addingTimeInterval(-60)
        )
        #expect(expired.isExpired)

        let valid = AuthUserSession(
            provider: .google,
            userID: "user-2",
            displayName: "Usuario",
            email: nil
        )
        #expect(!valid.isExpired)
        #expect(valid.expiresAt > Date.now)

        // Legacy JSON payload persisted before expiresAt existed.
        let legacyJSON = """
        {"provider":"github","userID":"42","displayName":"Octocat","email":"octo@example.com"}
        """
        let decodedLegacy = try JSONDecoder().decode(AuthUserSession.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.provider == .github)
        #expect(decodedLegacy.userID == "42")
        #expect(decodedLegacy.displayName == "Octocat")
        #expect(decodedLegacy.email == "octo@example.com")
        #expect(!decodedLegacy.isExpired)
        #expect(decodedLegacy.expiresAt.timeIntervalSinceNow > AuthUserSession.defaultTTL - 60)

        // Round-trip encoding preserves expiresAt.
        let encoded = try JSONEncoder().encode(expired)
        let decodedExpired = try JSONDecoder().decode(AuthUserSession.self, from: encoded)
        #expect(decodedExpired == expired)
        #expect(decodedExpired.isExpired)
    }

    @Test("Legal documents TermsOfService.md and PrivacyPolicy.md exist without sensitive data")
    func legalDocumentsExistWithoutSensitiveData() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let forbidden = [
            "/Users/",
            "/private/var/",
            "sk_live_",
            "sk_test_",
            "BEGIN PRIVATE KEY",
            "Bearer ",
            "secret",
            "password",
        ]

        var contents: [String: String] = [:]
        for fileName in ["TermsOfService.md", "PrivacyPolicy.md"] {
            let url = root.appendingPathComponent(fileName)
            #expect(FileManager.default.fileExists(atPath: url.path), "\(fileName) must exist at repo root")
            let content = try String(contentsOf: url, encoding: .utf8)
            #expect(content.count > 200)
            for needle in forbidden {
                #expect(
                    !content.lowercased().contains(needle.lowercased()),
                    "\(fileName) must not contain \(needle)"
                )
            }
            contents[fileName] = content
        }

        #expect(contents["TermsOfService.md"]?.contains("reportaproblem.apple.com") == true)
        #expect(contents["PrivacyPolicy.md"]?.contains("contact@everfolkstudio.es") == true)
    }

    // MARK: - Export / import round-trip of visits

    @Test("RestaurantExporter exportJSON + importJSON restores visits with dish highlights and cost")
    @MainActor
    func exportImportRestoresVisitFields() throws {
        let sourceContainer = try makeInMemoryContainer()
        let sourceStore = RestaurantStore(modelContext: sourceContainer.mainContext)

        let sourceRestaurant = try sourceStore.saveRestaurant(RestaurantDraft(
            name: "Casa Lucio",
            address: "Calle Cava Baja 35",
            neighborhood: "La Latina",
            latitude: 40.4116,
            longitude: -3.7094,
            cuisine: "Española",
            verdict: .repeatVisit,
            priceRange: .moderate,
            favoriteDishes: "Huevos rotos",
            notes: "Imprescindible"
        ))

        let firstDate = Date(timeIntervalSince1970: 1_700_000_000)
        let secondDate = Date(timeIntervalSince1970: 1_710_000_000)
        _ = try sourceStore.logVisit(
            for: sourceRestaurant,
            date: firstDate,
            verdict: .repeatVisit,
            dishesOrdered: "Huevos rotos, tarta de queso",
            favoriteDishes: "Huevos rotos",
            avoidDishes: "Postre casero",
            costPerPerson: 28.5,
            notes: "Muy bien"
        )
        _ = try sourceStore.logVisit(
            for: sourceRestaurant,
            date: secondDate,
            verdict: .liked,
            dishesOrdered: "Croquetas",
            favoriteDishes: "Croquetas",
            avoidDishes: "Salsa picante",
            costPerPerson: 19.95,
            notes: "Repetir"
        )

        let url = try #require(RestaurantExporter.exportJSON(from: [sourceRestaurant]))
        let data = try Data(contentsOf: url)

        let destinationContainer = try makeInMemoryContainer()
        let destinationContext = destinationContainer.mainContext
        let destinationStore = RestaurantStore(modelContext: destinationContext)

        let importedCount = try RestaurantExporter.importJSON(data: data, into: destinationStore, existing: [])
        #expect(importedCount == 1)

        let imported = try destinationContext.fetch(FetchDescriptor<Restaurant>())
        #expect(imported.count == 1)
        let restoredRestaurant = try #require(imported.first)
        let restoredVisits = restoredRestaurant.visits ?? []
        // saveRestaurant creates an initial synthetic visit; both explicit visits plus that one are exported.
        #expect(restoredVisits.count == 3)

        let firstVisit = try #require(restoredVisits.first { $0.date == firstDate })
        #expect(firstVisit.verdict == .repeatVisit)
        #expect(firstVisit.dishesOrdered == "Huevos rotos, tarta de queso")
        #expect(firstVisit.favoriteDishes == "Huevos rotos")
        #expect(firstVisit.avoidDishes == "Postre casero")
        #expect(firstVisit.costPerPerson == 28.5)
        #expect(firstVisit.notes == "Muy bien")

        let secondVisit = try #require(restoredVisits.first { $0.date == secondDate })
        #expect(secondVisit.verdict == .liked)
        #expect(secondVisit.dishesOrdered == "Croquetas")
        #expect(secondVisit.favoriteDishes == "Croquetas")
        #expect(secondVisit.avoidDishes == "Salsa picante")
        #expect(secondVisit.costPerPerson == 19.95)
        #expect(secondVisit.notes == "Repetir")

        RestaurantExporter.cleanupBackupFile()
    }

    // MARK: - Shared inbox & anonymous voter reset

    @Test("SharedInboxStore.clearAll removes any pending shared place")
    @MainActor
    func sharedInboxClearAll() {
        SharedInboxStore.savePending(PendingSharedPlace(
            name: "Bar de Prueba",
            websiteURL: "https://example.com",
            notes: "Compartido",
            createdAt: .now
        ))
        SharedInboxStore.clearAll()
        #expect(SharedInboxStore.consumePending() == nil)
        // Clearing an already empty inbox is a safe no-op.
        SharedInboxStore.clearAll()
        #expect(SharedInboxStore.consumePending() == nil)
    }

    @Test("RankingService.resetAnonymousVoterToken disables ranking participation")
    @MainActor
    func resetAnonymousVoterTokenDisablesParticipation() {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: RankingService.participationKey)
        defer {
            if let previous {
                defaults.set(previous, forKey: RankingService.participationKey)
            } else {
                defaults.removeObject(forKey: RankingService.participationKey)
            }
        }

        defaults.set(true, forKey: RankingService.participationKey)
        #expect(RankingService.isParticipationEnabled)

        RankingService.resetAnonymousVoterToken()
        #expect(defaults.object(forKey: RankingService.participationKey) as? Bool == false)
        #expect(!RankingService.isParticipationEnabled)
    }

    @Test("AnalyticsService routes events to sink and defaults to NoOp")
    @MainActor
    func analyticsServiceRecording() {
        final class MemorySink: AnalyticsSink, @unchecked Sendable {
            var events: [AnalyticsEvent] = []
            func record(_ event: AnalyticsEvent) {
                events.append(event)
            }
        }

        let suiteName = "test.analytics.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sink = MemorySink()
        let service = AnalyticsService(defaults: defaults, sink: sink)
        #expect(service.isLocalLoggingEnabled == false)

        service.record(.addRestaurantSaved)
        service.record(.visitLogged)
        #expect(sink.events == [.addRestaurantSaved, .visitLogged])
    }

    @Test("ReviewPromptManager requires milestone and enforces 90-day cooldown")
    @MainActor
    func reviewPromptMilestoneAndCooldown() {
        let suiteName = "test.review.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = ReviewPromptManager(defaults: defaults)
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        #expect(manager.shouldRequestReview(restaurantCount: 2, visitCount: 1, now: now) == false)
        #expect(manager.shouldRequestReview(restaurantCount: 3, visitCount: 0, now: now) == true)

        manager.markReviewPrompted(at: now)
        let thirtyDaysLater = now.addingTimeInterval(30 * 24 * 60 * 60)
        #expect(manager.shouldRequestReview(restaurantCount: 5, visitCount: 4, now: thirtyDaysLater) == false)

        let ninetyOneDaysLater = now.addingTimeInterval(91 * 24 * 60 * 60)
        #expect(manager.shouldRequestReview(restaurantCount: 5, visitCount: 4, now: ninetyOneDaysLater) == true)
    }

    @Test("DataLifecycleModule wipes SwiftData records and resets lifecycle state")
    @MainActor
    func dataLifecycleWipeRemovesAllLocalData() async throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let store = RestaurantStore(modelContext: context)

        _ = try store.saveRestaurant(RestaurantDraft(name: "Local Uno", verdict: .repeatVisit))
        RankingService.setParticipationEnabled(true)

        let state = try await DataLifecycleModule.wipeAllLocalData(modelContext: context)
        let remainingRestaurants = try context.fetch(FetchDescriptor<Restaurant>())
        let remainingVisits = try context.fetch(FetchDescriptor<VisitLog>())

        #expect(remainingRestaurants.isEmpty)
        #expect(remainingVisits.isEmpty)
        #expect(state.rankingEnabled == false)
        #expect(state.reminderEnabled == false)
        #expect(state.proximityEnabled == false)
    }

    @Test("PlaceSearchEngine enforces minimum inline length and clears search cleanly")
    @MainActor
    func placeSearchEngineInlineQueryGating() {
        let engine = PlaceSearchEngine()
        engine.updateInlineQuery("A", isActive: true)
        #expect(engine.isSearching == false)
        #expect(engine.suggestions.isEmpty)

        engine.updateInlineQuery("La", isActive: true)
        #expect(engine.isSearching == true)

        engine.clearSearch()
        #expect(engine.isSearching == false)
        #expect(engine.query.isEmpty)
    }

    @Test("AuthSessionStore executes PKCE flow via OAuthProviderAdapter seam")
    @MainActor
    func authSessionStoreUsesOAuthAdapterSeam() async {
        struct MockAdapter: OAuthProviderAdapter {
            let provider: AuthProvider = .github
            let callbackScheme = "paladares"
            let redirectURI = "paladares://oauth/github"
            let failureMessage = "Mock failed"

            func authorizationURL(challenge: String, state: String) -> URL? {
                URL(string: "https://example.com/auth?state=\(state)&challenge=\(challenge)")
            }

            func exchangeCode(_ code: String, verifier: String) async throws -> AuthUserSession {
                #expect(code == "mock_code_123")
                #expect(!verifier.isEmpty)
                return AuthUserSession(provider: .github, userID: "u_mock", displayName: "Mock User", email: nil)
            }
        }

        let suiteName = "test.oauth.adapter.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AuthSessionStore(configuration: .fromBundle(), defaults: defaults)
        defer { store.deleteAccount() }

        await store.signIn(using: MockAdapter()) { authURL, _ in
            let state = URLComponents(url: authURL, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "state" })?.value ?? ""
            return URL(string: "paladares://oauth/github?code=mock_code_123&state=\(state)")!
        }

        #expect(store.session?.userID == "u_mock")
        #expect(store.errorMessage == nil)
    }
}
