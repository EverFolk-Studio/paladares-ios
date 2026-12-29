import CoreLocation
import Foundation
import SwiftData
import Testing
@testable import Paladares

@Suite("Paladares Domain & Persistence Tests")
struct PaladaresTests {
    @Test("Restaurant exposes typed verdict, price range, and coordinate")
    func restaurantComputedProperties() {
        let restaurant = Restaurant(
            name: "Casa Lucio",
            address: "Cava Baja 35, Madrid",
            neighborhood: "La Latina",
            latitude: 40.4126,
            longitude: -3.7095,
            cuisine: "Española",
            verdict: .repeatVisit,
            priceRange: .upscale,
            favoriteDishes: "Huevos rotos"
        )

        #expect(restaurant.verdict == .repeatVisit)
        #expect(restaurant.priceRange == .upscale)
        #expect(restaurant.coordinate?.latitude == 40.4126)
        #expect(restaurant.coordinate?.longitude == -3.7095)
    }

    @Test("RestaurantFilter filters by verdict, cuisine, price, and search text")
    func filterCombinations() {
        let r1 = Restaurant(
            name: "Ramen Kagura",
            neighborhood: "Malasaña",
            cuisine: "Japonesa",
            verdict: .repeatVisit,
            priceRange: .budget,
            favoriteDishes: "Tonkotsu ramen"
        )
        let r2 = Restaurant(
            name: "Osteria Bella",
            neighborhood: "Chamberí",
            cuisine: "Italiana",
            verdict: .liked,
            priceRange: .moderate,
            favoriteDishes: "Carbonara"
        )
        let r3 = Restaurant(
            name: "Burger Lab",
            neighborhood: "Centro",
            cuisine: "Hamburguesas",
            verdict: .disliked,
            priceRange: .budget,
            favoriteDishes: "Smash burger"
        )

        let all = [r1, r2, r3]

        var verdictFilter = RestaurantFilter(selectedVerdict: .repeatVisit)
        #expect(verdictFilter.apply(to: all).map(\.name) == ["Ramen Kagura"])

        verdictFilter.selectedVerdict = nil
        verdictFilter.searchText = "tonkotsu"
        #expect(verdictFilter.apply(to: all).map(\.name) == ["Ramen Kagura"])

        let priceFilter = RestaurantFilter(selectedPriceRange: .budget, sortOrder: .alphabetical)
        #expect(priceFilter.apply(to: all).map(\.name) == ["Burger Lab", "Ramen Kagura"])
    }

    @Test("RestaurantFilter sorts by best verdict priority")
    func sortByVerdict() {
        let now = Date.now
        let disliked = Restaurant(name: "Sitio C", verdict: .disliked, lastVisitedAt: now)
        let liked = Restaurant(name: "Sitio B", verdict: .liked, lastVisitedAt: now.addingTimeInterval(-100))
        let repeatPlace = Restaurant(name: "Sitio A", verdict: .repeatVisit, lastVisitedAt: now.addingTimeInterval(-200))

        let filter = RestaurantFilter(sortOrder: .bestVerdict)
        let sorted = filter.apply(to: [disliked, liked, repeatPlace])

        #expect(sorted.map(\.name) == ["Sitio A", "Sitio B", "Sitio C"])
    }

    @Test("SwiftData in-memory container persists restaurant and visit logs")
    @MainActor
    func swiftDataPersistenceAndCascadeDelete() throws {
        let schema = Schema([Restaurant.self, VisitLog.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext

        let restaurant = Restaurant(name: "La Taberna", verdict: .repeatVisit)
        let visit = VisitLog(verdict: .repeatVisit, dishesOrdered: "Croquetas", restaurant: restaurant)

        context.insert(restaurant)
        context.insert(visit)
        try context.save()

        let fetchedRestaurants = try context.fetch(FetchDescriptor<Restaurant>())
        #expect(fetchedRestaurants.count == 1)
        let saved = try #require(fetchedRestaurants.first)
        #expect(saved.visits?.count == 1)

        context.delete(saved)
        try context.save()

        let remainingVisits = try context.fetch(FetchDescriptor<VisitLog>())
        #expect(remainingVisits.isEmpty)
    }

    @Test("ImageProcessor handles nil, invalid, and oversized data safely")
    @MainActor
    func imageProcessorHandlesInvalidData() {
        #expect(ImageProcessor.swiftUIImage(from: nil) == nil)
        #expect(ImageProcessor.thumbnailImage(from: nil) == nil)
        #expect(ImageProcessor.compressJPEG(Data()) == nil)

        let invalidData = Data("not-an-image".utf8)
        #expect(ImageProcessor.swiftUIImage(from: invalidData) == nil)
        #expect(ImageProcessor.thumbnailImage(from: invalidData) == nil)
        #expect(ImageProcessor.compressJPEG(invalidData) == nil)

        let oversizedData = Data(count: ImageProcessor.maxInputByteSize + 1)
        #expect(ImageProcessor.compressJPEG(oversizedData) == nil)
    }

    @Test("Restaurant.safeWebsiteURL enforces HTTPS and rejects unsafe schemes")
    func safeWebsiteURLValidation() {
        let httpsPlace = Restaurant(name: "A", websiteURL: "https://paladares.app")
        #expect(httpsPlace.safeWebsiteURL?.absoluteString == "https://paladares.app")

        let httpPlace = Restaurant(name: "B", websiteURL: "http://example.com")
        #expect(httpPlace.safeWebsiteURL?.absoluteString == "https://example.com")

        let jsPlace = Restaurant(name: "C", websiteURL: "javascript:alert(1)")
        #expect(jsPlace.safeWebsiteURL == nil)

        let filePlace = Restaurant(name: "D", websiteURL: "file:///etc/passwd")
        #expect(filePlace.safeWebsiteURL == nil)

        let noHost = Restaurant(name: "E", websiteURL: "https:///path")
        #expect(noHost.safeWebsiteURL == nil)

        let embeddedCreds = Restaurant(name: "F", websiteURL: "https://user:pass@paladares.app")
        #expect(embeddedCreds.safeWebsiteURL == nil)

        let noDotHost = Restaurant(name: "G", websiteURL: "https://intranet")
        #expect(noDotHost.safeWebsiteURL == nil)
    }

    @Test("Restaurant.safePhoneURL validates E.164 bounds and rejects malformed inputs")
    func safePhoneURLValidation() {
        let valid = Restaurant(name: "A", phoneNumber: "+34 913 65 42 52")
        #expect(valid.safePhoneURL?.absoluteString == "tel:+34913654252")

        let midPlus = Restaurant(name: "B", phoneNumber: "123+456+789")
        #expect(midPlus.safePhoneURL?.absoluteString == "tel:123456789")

        let tooLong = Restaurant(name: "C", phoneNumber: "+123456789012345678")
        #expect(tooLong.safePhoneURL == nil)

        let tooShort = Restaurant(name: "D", phoneNumber: "123")
        #expect(tooShort.safePhoneURL == nil)

        let empty = Restaurant(name: "E", phoneNumber: "")
        #expect(empty.safePhoneURL == nil)
    }

    @Test("RestaurantExporter writes protected backup and cleans up tmp file")
    @MainActor
    func exporterGeneratesValidJSON() throws {
        let sample = Restaurant(name: "La Tasca", cuisine: "Española", verdict: .repeatVisit, phoneNumber: "+34 600 111 222")
        let visit = VisitLog(verdict: .repeatVisit, dishesOrdered: "Tortilla", restaurant: sample)
        sample.visits = [visit]

        let url = try #require(RestaurantExporter.exportJSON(from: [sample]))
        #expect(FileManager.default.fileExists(atPath: url.path))
        let data = try Data(contentsOf: url)
        #expect(!data.isEmpty)
        let text = String(data: data, encoding: .utf8) ?? ""
        #expect(text.contains("La Tasca"))
        #expect(text.contains("+34 600 111 222"))
        #expect(text.contains("Tortilla"))

        RestaurantExporter.cleanupBackupFile()
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test("SpotlightIndexer respects user privacy preference toggle")
    @MainActor
    func spotlightPrivacyToggle() {
        let original = SpotlightIndexer.isEnabled
        defer { SpotlightIndexer.setEnabled(original) }

        SpotlightIndexer.setEnabled(false)
        #expect(SpotlightIndexer.isEnabled == false)

        SpotlightIndexer.setEnabled(true)
        #expect(SpotlightIndexer.isEnabled == true)
    }

    @MainActor
    private final class SpotlightSpy: RestaurantSpotlightSyncing {
        private(set) var indexedIDs: [UUID] = []
        private(set) var removedIDs: [UUID] = []

        func index(_ restaurant: Restaurant) {
            indexedIDs.append(restaurant.id)
        }

        func remove(id: UUID) {
            removedIDs.append(id)
        }
    }

    @MainActor
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: PaladaresSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test("RestaurantStore trims/truncates fields, creates initial visit, and indexes after save")
    @MainActor
    func storeCreatesAndIndexesRestaurant() throws {
        let container = try makeInMemoryContainer()
        let spy = SpotlightSpy()
        let store = RestaurantStore(modelContext: container.mainContext, spotlight: spy)

        let longName = "  " + String(repeating: "A", count: 140) + "  "
        let draft = RestaurantDraft(
            name: longName,
            address: "  Calle Mayor 1  ",
            favoriteDishes: "  Croquetas  ",
            notes: "  Volver pronto  ",
            phoneNumber: "  +34 600 123 456  "
        )

        let saved = try store.saveRestaurant(draft)
        #expect(saved.name.count == 120)
        #expect(saved.address == "Calle Mayor 1")
        #expect(saved.favoriteDishes == "Croquetas")
        #expect(saved.notes == "Volver pronto")
        #expect(saved.phoneNumber == "+34 600 123 456")
        #expect(saved.visitCount == 1)
        #expect(spy.indexedIDs == [saved.id])
    }

    @Test("RestaurantStore rejects empty or whitespace-only name without indexing")
    @MainActor
    func storeRejectsEmptyName() throws {
        let container = try makeInMemoryContainer()
        let spy = SpotlightSpy()
        let store = RestaurantStore(modelContext: container.mainContext, spotlight: spy)

        do {
            try store.saveRestaurant(RestaurantDraft(name: "   \n  "))
            Issue.record("Expected RestaurantStoreError.emptyName")
        } catch let error as RestaurantStoreError {
            if case .emptyName = error {
                // expected
            } else {
                Issue.record("Unexpected RestaurantStoreError: \(error)")
            }
        }
        let fetched = try container.mainContext.fetch(FetchDescriptor<Restaurant>())
        #expect(fetched.isEmpty)
        #expect(spy.indexedIDs.isEmpty)
    }

    @Test("RestaurantStore toggles verdict, logs/deletes visits, and deletes restaurant with Spotlight sync")
    @MainActor
    func storeLifecycleAndSpotlightSync() throws {
        let container = try makeInMemoryContainer()
        let spy = SpotlightSpy()
        let store = RestaurantStore(modelContext: container.mainContext, spotlight: spy)

        let firstDate = Date(timeIntervalSince1970: 1_700_000_000)
        let secondDate = firstDate.addingTimeInterval(86_400)

        let restaurant = try store.saveRestaurant(
            RestaurantDraft(name: "Bodega Sol", verdict: .liked, lastVisitedAt: firstDate)
        )
        try store.toggleRepeatVerdict(for: restaurant)
        #expect(restaurant.verdict == .repeatVisit)

        let secondVisit = try store.logVisit(
            for: restaurant,
            date: secondDate,
            verdict: .disliked,
            dishesOrdered: "  Paella  ",
            notes: "  Regular  "
        )
        #expect(restaurant.verdict == .disliked)
        #expect(restaurant.lastVisitedAt == secondDate)
        #expect(secondVisit.dishesOrdered == "Paella")
        #expect(restaurant.visitCount == 2)

        try store.deleteVisit(secondVisit, from: restaurant)
        #expect(restaurant.lastVisitedAt == firstDate)
        #expect(restaurant.visitCount == 1)
        #expect(spy.indexedIDs.count == 4)

        let deletedID = restaurant.id
        try store.deleteRestaurant(restaurant)
        let remaining = try container.mainContext.fetch(FetchDescriptor<Restaurant>())
        #expect(remaining.isEmpty)
        #expect(spy.removedIDs == [deletedID])
    }

    @Test("PlaceSearchEngine biases region around injected coordinate and clears search cleanly")
    @MainActor
    func placeSearchEngineRegionAndClear() {
        let engine = PlaceSearchEngine()
        #expect(engine.searchRegion == nil)

        engine.updateSearchRegion(around: nil)
        #expect(engine.searchRegion == nil)

        let madrid = CLLocationCoordinate2D(latitude: 40.4168, longitude: -3.7038)
        engine.updateSearchRegion(around: madrid)
        let region = engine.searchRegion
        #expect(region != nil)
        #expect(abs((region?.center.latitude ?? 0) - 40.4168) < 0.0001)
        #expect(abs((region?.center.longitude ?? 0) - (-3.7038)) < 0.0001)

        engine.query = "Ramen"
        #expect(engine.isSearching == true)

        engine.clearSearch()
        #expect(engine.query.isEmpty)
        #expect(engine.suggestions.isEmpty)
        #expect(engine.isSearching == false)
        #expect(engine.errorMessage == nil)
    }

    @Test("RestaurantCatalog unifies filtered, mappable, and cuisine derivations across updates")
    @MainActor
    func catalogUnifiedFilteringAndCacheInvalidation() {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let withCoords = Restaurant(
            name: "Taberna Sur",
            latitude: 40.41,
            longitude: -3.70,
            cuisine: "Española",
            verdict: .repeatVisit,
            lastVisitedAt: baseDate.addingTimeInterval(200)
        )
        let withoutCoords = Restaurant(
            name: "Sushi Bar",
            cuisine: "Japonesa",
            verdict: .repeatVisit,
            lastVisitedAt: baseDate.addingTimeInterval(100)
        )
        let other = Restaurant(
            name: "Pasta Mia",
            latitude: 40.42,
            longitude: -3.71,
            cuisine: "Italiana",
            verdict: .liked,
            lastVisitedAt: baseDate
        )

        let catalog = RestaurantCatalog()
        let items = [withCoords, withoutCoords, other]

        #expect(catalog.availableCuisines(from: items) == ["Española", "Italiana", "Japonesa"])
        #expect(catalog.filtered(from: items).count == 3)
        #expect(catalog.mappable(from: items).map(\.name) == ["Taberna Sur", "Pasta Mia"])

        catalog.filter.selectedVerdict = .repeatVisit
        #expect(catalog.filtered(from: items).map(\.name).sorted() == ["Sushi Bar", "Taberna Sur"])
        #expect(catalog.mappable(from: items).map(\.name) == ["Taberna Sur"])

        // Mutating an item in place invalidates the memoized snapshot cleanly
        other.verdict = .repeatVisit
        #expect(catalog.mappable(from: items).map(\.name).sorted() == ["Pasta Mia", "Taberna Sur"])
    }

    @Test("CloudMigrationService migrates restaurants and visits idempotently without duplicates")
    @MainActor
    func cloudMigrationPreservesDataAndIsIdempotent() throws {
        let localContainer = try makeInMemoryContainer()
        let cloudContainer = try makeInMemoryContainer()

        let store = RestaurantStore(modelContext: localContainer.mainContext)
        let saved = try store.saveRestaurant(
            RestaurantDraft(
                name: "Casa Brava",
                address: "Calle de Ponzano 42",
                neighborhood: "Chamberí",
                latitude: 40.4398,
                longitude: -3.6992,
                cuisine: "Española",
                verdict: .repeatVisit,
                priceRange: .moderate,
                favoriteDishes: "Torreznos",
                notes: "Reservar"
            )
        )
        try store.logVisit(
            for: saved,
            date: saved.lastVisitedAt.addingTimeInterval(3600),
            verdict: .repeatVisit,
            dishesOrdered: "Croquetas",
            notes: "Segunda visita"
        )

        let firstMigrated = try CloudMigrationService.migrate(
            from: localContainer.mainContext,
            to: cloudContainer.mainContext
        )
        #expect(firstMigrated == 1)

        let cloudRestaurants = try cloudContainer.mainContext.fetch(FetchDescriptor<Restaurant>())
        #expect(cloudRestaurants.count == 1)
        #expect(cloudRestaurants.first?.id == saved.id)
        #expect(cloudRestaurants.first?.name == "Casa Brava")
        #expect(cloudRestaurants.first?.visitCount == 2)

        // Running migration again must not duplicate existing records
        let secondMigrated = try CloudMigrationService.migrate(
            from: localContainer.mainContext,
            to: cloudContainer.mainContext
        )
        #expect(secondMigrated == 0)
        #expect(try cloudContainer.mainContext.fetch(FetchDescriptor<Restaurant>()).count == 1)
    }

    @Test("PaladaresIntentData prioritizes repeatVisit and matches restaurant names")
    @MainActor
    func intentsPickAndLookup() {
        let repeatPlace = Restaurant(name: "Casa Brava", verdict: .repeatVisit, favoriteDishes: "Torreznos")
        let likedPlace = Restaurant(name: "Pasta Mia", verdict: .liked, favoriteDishes: "Carbonara")
        let dislikedPlace = Restaurant(name: "Sitio X", verdict: .disliked)

        let picked = PaladaresIntentData.pickRecommendation(from: [likedPlace, dislikedPlace, repeatPlace])
        #expect(picked?.id == repeatPlace.id)

        let match = PaladaresIntentData.findBestMatch(named: "brava", in: [likedPlace, repeatPlace])
        #expect(match?.id == repeatPlace.id)
        #expect(PaladaresIntentData.findBestMatch(named: "   ", in: [repeatPlace]) == nil)
    }

    @Test("WidgetSnapshot encodes and decodes cleanly")
    func widgetSnapshotRoundTrip() throws {
        let item = WidgetRestaurantItem(
            id: UUID(),
            name: "Kuro Ramen",
            cuisine: "Japonesa",
            neighborhood: "Malasaña",
            priceSymbol: "€",
            verdictRaw: "repeat",
            verdictTitle: "Repetiría"
        )
        let snapshot = WidgetSnapshot(
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            totalCount: 5,
            repeatCount: 2,
            featured: item,
            highlights: [item]
        )

        let encoded = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: encoded)
        #expect(decoded == snapshot)
    }

    @Test("AuthPKCE generates URL-safe S256 challenges and AuthSessionStore signs out cleanly")
    @MainActor
    func authPKCEAndSessionLifecycle() {
        let verifier = AuthPKCE.randomURLSafeString()
        let challenge = AuthPKCE.codeChallenge(for: verifier)
        #expect(!verifier.isEmpty)
        #expect(!challenge.isEmpty)
        #expect(!challenge.contains("="))
        #expect(!challenge.contains("+"))
        #expect(!challenge.contains("/"))

        let emptyConfig = OAuthConfiguration(
            googleClientID: nil,
            googleReversedClientID: nil,
            githubClientID: nil,
            githubTokenExchangeURL: nil
        )
        #expect(!emptyConfig.isGoogleConfigured)
        #expect(!emptyConfig.isGitHubConfigured)

        let store = AuthSessionStore(configuration: emptyConfig)
        store.signOut()
        #expect(store.session == nil)
        store.deleteAccount()
        #expect(store.session == nil)
    }

    @Test("RankingService requires coordinates for placeKey and decodes global rankings")
    @MainActor
    func rankingPlaceKeyAndDecoding() throws {
        #expect(RankingService.placeKey(name: "Manual", latitude: nil, longitude: nil) == nil)

        let key1 = RankingService.placeKey(name: "  Café Bráva ", latitude: 40.43981, longitude: -3.69921)
        let key2 = RankingService.placeKey(name: "cafe brava", latitude: 40.43984, longitude: -3.69924)
        #expect(key1 != nil)
        #expect(key1 == key2)

        let json = """
        {
          "repeat": [{"id": "abc", "name": "Casa Brava", "neighborhood": "Chamberí", "cuisine": "Española", "count": 14}],
          "wantToTry": [{"id": "def", "name": "Asador El Roble", "neighborhood": "Centro", "cuisine": "Carnes", "count": 9}],
          "disliked": [{"id": "ghi", "name": "Sitio X", "neighborhood": "Sol", "cuisine": "Fusión", "count": 3}],
          "updatedAt": "2026-12-29T20:00:00Z"
        }
        """
        let decoded = try JSONDecoder().decode(GlobalRankings.self, from: Data(json.utf8))
        #expect(decoded.entries(for: .repeatVisit).first?.count == 14)
        #expect(decoded.entries(for: .wantToTry).first?.name == "Asador El Roble")
        #expect(decoded.entries(for: .disliked).first?.count == 3)
    }

    @Test("RestaurantExporter imports JSON backup and skips duplicates")
    @MainActor
    func exporterImportsJSONAndSkipsDuplicates() throws {
        let container = try makeInMemoryContainer()
        let store = RestaurantStore(modelContext: container.mainContext)

        let json = """
        [
          {
            "id": "22222222-2222-2222-2222-222222222222",
            "name": "Taberna Importada",
            "address": "Calle Alcalá 10",
            "neighborhood": "Centro",
            "latitude": 40.418,
            "longitude": -3.701,
            "cuisine": "Española",
            "verdict": "Repetiría",
            "priceRange": "€€",
            "favoriteDishes": "Bravas",
            "notes": "Importado",
            "phoneNumber": "",
            "websiteURL": "",
            "lastVisitedAt": "2026-12-01T12:00:00Z",
            "visits": []
          }
        ]
        """
        let data = Data(json.utf8)
        let first = try RestaurantExporter.importJSON(data: data, into: store, existing: [])
        #expect(first == 1)

        let fetched = try container.mainContext.fetch(FetchDescriptor<Restaurant>())
        #expect(fetched.count == 1)
        #expect(fetched.first?.verdict == .repeatVisit)

        // Importing the same backup again must skip duplicates
        let second = try RestaurantExporter.importJSON(data: data, into: store, existing: fetched)
        #expect(second == 0)
    }

    @Test("ShareCardRenderer renders a non-nil SwiftUI Image")
    @MainActor
    func shareCardRenders() {
        let sample = Restaurant(
            name: "Casa Brava",
            neighborhood: "Chamberí",
            cuisine: "Española",
            verdict: .repeatVisit,
            priceRange: .moderate,
            favoriteDishes: "Torreznos"
        )
        #expect(ShareCardRenderer.renderImage(for: sample) != nil)
    }
}
