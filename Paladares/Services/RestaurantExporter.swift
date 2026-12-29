import Foundation

/// Codable representation of a visit log entry for JSON backup export.
struct ExportedVisitLog: Codable, Sendable {
    let id: UUID
    let date: Date
    let verdict: String
    let dishesOrdered: String
    let favoriteDishes: String
    let avoidDishes: String
    let costPerPerson: Double?
    let notes: String

    init(
        id: UUID,
        date: Date,
        verdict: String,
        dishesOrdered: String,
        favoriteDishes: String = "",
        avoidDishes: String = "",
        costPerPerson: Double? = nil,
        notes: String
    ) {
        self.id = id
        self.date = date
        self.verdict = verdict
        self.dishesOrdered = dishesOrdered
        self.favoriteDishes = favoriteDishes
        self.avoidDishes = avoidDishes
        self.costPerPerson = costPerPerson
        self.notes = notes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        date = try container.decode(Date.self, forKey: .date)
        verdict = try container.decode(String.self, forKey: .verdict)
        dishesOrdered = try container.decodeIfPresent(String.self, forKey: .dishesOrdered) ?? ""
        favoriteDishes = try container.decodeIfPresent(String.self, forKey: .favoriteDishes) ?? ""
        avoidDishes = try container.decodeIfPresent(String.self, forKey: .avoidDishes) ?? ""
        costPerPerson = try container.decodeIfPresent(Double.self, forKey: .costPerPerson)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
    }
}

/// Codable representation of a restaurant for JSON backup and route export.
struct ExportedRestaurant: Codable, Sendable {
    let id: UUID
    let name: String
    let address: String
    let neighborhood: String
    let latitude: Double?
    let longitude: Double?
    let cuisine: String
    let verdict: String
    let priceRange: String
    let favoriteDishes: String
    let routeNames: [String]
    let notes: String
    let phoneNumber: String
    let websiteURL: String
    let lastVisitedAt: Date
    let visits: [ExportedVisitLog]

    init(
        id: UUID,
        name: String,
        address: String,
        neighborhood: String,
        latitude: Double?,
        longitude: Double?,
        cuisine: String,
        verdict: String,
        priceRange: String,
        favoriteDishes: String,
        routeNames: [String] = [],
        notes: String,
        phoneNumber: String,
        websiteURL: String,
        lastVisitedAt: Date,
        visits: [ExportedVisitLog]
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.neighborhood = neighborhood
        self.latitude = latitude
        self.longitude = longitude
        self.cuisine = cuisine
        self.verdict = verdict
        self.priceRange = priceRange
        self.favoriteDishes = favoriteDishes
        self.routeNames = routeNames
        self.notes = notes
        self.phoneNumber = phoneNumber
        self.websiteURL = websiteURL
        self.lastVisitedAt = lastVisitedAt
        self.visits = visits
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        address = try container.decodeIfPresent(String.self, forKey: .address) ?? ""
        neighborhood = try container.decodeIfPresent(String.self, forKey: .neighborhood) ?? ""
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
        cuisine = try container.decodeIfPresent(String.self, forKey: .cuisine) ?? CuisinePreset.spanish.rawValue
        verdict = try container.decodeIfPresent(String.self, forKey: .verdict) ?? Verdict.liked.title
        priceRange = try container.decodeIfPresent(String.self, forKey: .priceRange) ?? PriceRange.moderate.rawValue
        favoriteDishes = try container.decodeIfPresent(String.self, forKey: .favoriteDishes) ?? ""
        routeNames = try container.decodeIfPresent([String].self, forKey: .routeNames) ?? []
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        phoneNumber = try container.decodeIfPresent(String.self, forKey: .phoneNumber) ?? ""
        websiteURL = try container.decodeIfPresent(String.self, forKey: .websiteURL) ?? ""
        lastVisitedAt = try container.decodeIfPresent(Date.self, forKey: .lastVisitedAt) ?? .now
        visits = try container.decodeIfPresent([ExportedVisitLog].self, forKey: .visits) ?? []
    }
}

/// Shareable package representing a gastronomic route (e.g. "Tapas Centro", "Escapada Cádiz").
struct RoutePackage: Codable, Sendable {
    let formatVersion: Int
    let title: String
    let exportedAt: Date
    let restaurants: [ExportedRestaurant]

    init(
        title: String,
        restaurants: [ExportedRestaurant],
        exportedAt: Date = .now,
        formatVersion: Int = 1
    ) {
        self.formatVersion = formatVersion
        self.title = title
        self.exportedAt = exportedAt
        self.restaurants = restaurants
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        formatVersion = try container.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        title = try container.decode(String.self, forKey: .title)
        exportedAt = try container.decodeIfPresent(Date.self, forKey: .exportedAt) ?? .now
        restaurants = try container.decodeIfPresent([ExportedRestaurant].self, forKey: .restaurants) ?? []
    }
}

/// Outcome of importing a shared route package.
struct RouteImportResult: Equatable, Sendable {
    let routeTitle: String
    let importedCount: Int
    let skippedCount: Int
}

/// Generates protected JSON backup and route files in the temporary directory for sharing/exporting.
enum RestaurantExporter {
    static var backupFileURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("paladares-backup.json")
    }

    static let maxImportBytes = 25 * 1024 * 1024

    @MainActor
    static func exportJSON(from restaurants: [Restaurant]) -> URL? {
        let payload = restaurants.map { exportedRestaurant(from: $0) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard let data = try? encoder.encode(payload) else { return nil }
        let url = backupFileURL
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            return nil
        }
    }

    /// Exports the given restaurants as a shareable route JSON package, returning the file URL.
    @MainActor
    static func exportRoute(title: String, restaurants: [Restaurant]) -> URL? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let routeTitle = trimmedTitle.isEmpty ? "Ruta gastronómica" : String(trimmedTitle.prefix(80))
        let package = RoutePackage(
            title: routeTitle,
            restaurants: restaurants.map { exportedRestaurant(from: $0) }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        guard let data = try? encoder.encode(package) else { return nil }
        let url = routeFileURL(for: routeTitle)
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            return nil
        }
    }

    static func cleanupBackupFile() {
        try? FileManager.default.removeItem(at: backupFileURL)
    }

    /// Removes the backup file and every exported route package from the temporary directory.
    static func cleanupExportedFiles() {
        cleanupBackupFile()
        let fileManager = FileManager.default
        let tempDirectory = fileManager.temporaryDirectory
        guard let items = try? fileManager.contentsOfDirectory(
            at: tempDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return }
        for item in items where item.lastPathComponent.hasPrefix("paladares-ruta-") {
            try? fileManager.removeItem(at: item)
        }
    }

    enum ImportError: LocalizedError, Sendable {
        case fileTooLarge
        case unreadableFile
        case invalidFormat
        case invalidRouteFormat

        var errorDescription: String? {
            switch self {
            case .fileTooLarge: "El archivo supera el límite máximo permitido (25 MB)."
            case .unreadableFile: "No se pudo leer el archivo seleccionado."
            case .invalidFormat: "El archivo no tiene el formato de copia de seguridad de Paladares."
            case .invalidRouteFormat: "El archivo no tiene el formato de ruta de Paladares."
            }
        }
    }

    // MARK: - Backup import

    @MainActor
    static func importJSON(from url: URL, into store: RestaurantStore, existing: [Restaurant]) throws -> Int {
        let data = try readData(from: url)
        return try importJSON(data: data, into: store, existing: existing)
    }

    @MainActor
    static func importJSON(data: Data, into store: RestaurantStore, existing: [Restaurant]) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let items = try? decoder.decode([ExportedRestaurant].self, from: data) else {
            throw ImportError.invalidFormat
        }

        var existingIDs = Set(existing.map(\.id))
        var existingSignatures = Set(existing.map { signature(name: $0.name, address: $0.address) })

        var importedCount = 0
        for item in items {
            let trimmedName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else { continue }

            let sig = signature(name: trimmedName, address: item.address)
            if existingIDs.contains(item.id) || existingSignatures.contains(sig) {
                continue
            }

            let verdict = Verdict.allCases.first { $0.title == item.verdict || $0.rawValue == item.verdict } ?? .liked
            let priceRange = PriceRange(rawValue: item.priceRange) ?? .moderate

            let draft = RestaurantDraft(
                name: trimmedName,
                address: item.address,
                neighborhood: item.neighborhood,
                latitude: item.latitude,
                longitude: item.longitude,
                cuisine: item.cuisine.isEmpty ? CuisinePreset.spanish.rawValue : item.cuisine,
                verdict: verdict,
                priceRange: priceRange,
                favoriteDishes: item.favoriteDishes,
                routeNames: item.routeNames,
                notes: item.notes,
                phoneNumber: item.phoneNumber,
                websiteURL: item.websiteURL,
                photoData: nil,
                lastVisitedAt: item.lastVisitedAt
            )

            let saved = try store.saveRestaurant(draft)
            saved.id = item.id

            if !item.visits.isEmpty {
                // `saveRestaurant` creates a synthetic initial visit; replace it with the
                // visits captured in the backup so history is restored faithfully.
                for existingVisit in saved.visits ?? [] {
                    saved.modelContext?.delete(existingVisit)
                }
                saved.visits = []

                var restoredVisits: [VisitLog] = []
                for exportedVisit in item.visits {
                    let visitVerdict = Verdict.allCases.first {
                        $0.title == exportedVisit.verdict || $0.rawValue == exportedVisit.verdict
                    } ?? .liked
                    let visit = VisitLog(
                        date: exportedVisit.date,
                        verdict: visitVerdict,
                        dishesOrdered: exportedVisit.dishesOrdered,
                        favoriteDishes: exportedVisit.favoriteDishes,
                        avoidDishes: exportedVisit.avoidDishes,
                        costPerPerson: exportedVisit.costPerPerson,
                        notes: exportedVisit.notes,
                        restaurant: saved
                    )
                    visit.id = exportedVisit.id
                    saved.modelContext?.insert(visit)
                    restoredVisits.append(visit)
                }
                saved.visits = restoredVisits
                try? saved.modelContext?.save()
            }

            existingIDs.insert(saved.id)
            existingSignatures.insert(sig)
            importedCount += 1
        }

        return importedCount
    }

    // MARK: - Route import

    @MainActor
    static func importRoute(from url: URL, into store: RestaurantStore, existing: [Restaurant]) throws -> RouteImportResult {
        let data = try readData(from: url)
        return try importRoute(data: data, into: store, existing: existing)
    }

    /// Imports a shared route package. New restaurants are always added as `Por probar` and linked to the route;
    /// duplicates (same id or name + address) are skipped.
    @MainActor
    static func importRoute(data: Data, into store: RestaurantStore, existing: [Restaurant]) throws -> RouteImportResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let package = try? decoder.decode(RoutePackage.self, from: data) else {
            throw ImportError.invalidRouteFormat
        }

        let trimmedTitle = package.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let routeTitle = trimmedTitle.isEmpty ? "Ruta importada" : String(trimmedTitle.prefix(80))

        var existingIDs = Set(existing.map(\.id))
        var existingSignatures = Set(existing.map { signature(name: $0.name, address: $0.address) })

        var importedCount = 0
        var skippedCount = 0

        for item in package.restaurants {
            let trimmedName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else { continue }

            let sig = signature(name: trimmedName, address: item.address)
            if existingIDs.contains(item.id) || existingSignatures.contains(sig) {
                skippedCount += 1
                continue
            }

            let priceRange = PriceRange(rawValue: item.priceRange) ?? .moderate
            let draft = RestaurantDraft(
                name: trimmedName,
                address: item.address,
                neighborhood: item.neighborhood,
                latitude: item.latitude,
                longitude: item.longitude,
                cuisine: item.cuisine.isEmpty ? CuisinePreset.spanish.rawValue : item.cuisine,
                verdict: .wantToTry,
                priceRange: priceRange,
                favoriteDishes: item.favoriteDishes,
                routeNames: [routeTitle],
                notes: item.notes,
                phoneNumber: item.phoneNumber,
                websiteURL: item.websiteURL,
                photoData: nil,
                lastVisitedAt: item.lastVisitedAt
            )

            let saved = try store.saveRestaurant(draft)
            saved.id = item.id
            existingIDs.insert(saved.id)
            existingSignatures.insert(sig)
            importedCount += 1
        }

        return RouteImportResult(routeTitle: routeTitle, importedCount: importedCount, skippedCount: skippedCount)
    }

    // MARK: - Helpers

    @MainActor
    private static func exportedRestaurant(from restaurant: Restaurant) -> ExportedRestaurant {
        let exportedVisits = (restaurant.visits ?? [])
            .sorted { $0.date > $1.date }
            .map {
                ExportedVisitLog(
                    id: $0.id,
                    date: $0.date,
                    verdict: $0.verdict.title,
                    dishesOrdered: $0.dishesOrdered,
                    favoriteDishes: $0.favoriteDishes,
                    avoidDishes: $0.avoidDishes,
                    costPerPerson: $0.costPerPerson,
                    notes: $0.notes
                )
            }

        return ExportedRestaurant(
            id: restaurant.id,
            name: restaurant.name,
            address: restaurant.address,
            neighborhood: restaurant.neighborhood,
            latitude: restaurant.latitude,
            longitude: restaurant.longitude,
            cuisine: restaurant.cuisine,
            verdict: restaurant.verdict.title,
            priceRange: restaurant.priceRange.rawValue,
            favoriteDishes: restaurant.favoriteDishes,
            routeNames: restaurant.routeNames,
            notes: restaurant.notes,
            phoneNumber: restaurant.phoneNumber,
            websiteURL: restaurant.websiteURL,
            lastVisitedAt: restaurant.lastVisitedAt,
            visits: exportedVisits
        )
    }

    private static func readData(from url: URL) throws -> Data {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int, size > maxImportBytes {
            throw ImportError.fileTooLarge
        }

        guard let data = try? Data(contentsOf: url) else {
            throw ImportError.unreadableFile
        }
        guard data.count <= maxImportBytes else {
            throw ImportError.fileTooLarge
        }
        return data
    }

    private static func signature(name: String, address: String) -> String {
        let normalizedName = name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedAddress = address.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(normalizedName)|\(normalizedAddress)"
    }

    private static func routeFileURL(for title: String) -> URL {
        let slug = slugify(title)
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("paladares-ruta-\(slug).json")
    }

    private static func slugify(_ title: String) -> String {
        let folded = title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        var slug = ""
        var lastWasDash = false
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                slug.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash, !slug.isEmpty {
                slug.append("-")
                lastWasDash = true
            }
        }
        while slug.hasSuffix("-") { slug.removeLast() }
        return slug.isEmpty ? "ruta" : String(slug.prefix(48))
    }
}
