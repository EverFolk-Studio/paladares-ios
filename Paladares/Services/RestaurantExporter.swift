import Foundation

/// Codable representation of a visit log entry for JSON backup export.
struct ExportedVisitLog: Codable, Sendable {
    let id: UUID
    let date: Date
    let verdict: String
    let dishesOrdered: String
    let notes: String
}

/// Codable representation of a restaurant for JSON backup export.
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
    let notes: String
    let phoneNumber: String
    let websiteURL: String
    let lastVisitedAt: Date
    let visits: [ExportedVisitLog]
}

/// Generates a protected JSON backup file in the temporary directory for sharing/exporting.
enum RestaurantExporter {
    static var backupFileURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("paladares-backup.json")
    }

    @MainActor
    static func exportJSON(from restaurants: [Restaurant]) -> URL? {
        let payload = restaurants.map { restaurant in
            let exportedVisits = (restaurant.visits ?? [])
                .sorted { $0.date > $1.date }
                .map {
                    ExportedVisitLog(
                        id: $0.id,
                        date: $0.date,
                        verdict: $0.verdict.title,
                        dishesOrdered: $0.dishesOrdered,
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
                notes: restaurant.notes,
                phoneNumber: restaurant.phoneNumber,
                websiteURL: restaurant.websiteURL,
                lastVisitedAt: restaurant.lastVisitedAt,
                visits: exportedVisits
            )
        }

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

    static func cleanupBackupFile() {
        try? FileManager.default.removeItem(at: backupFileURL)
    }

    static let maxImportBytes = 25 * 1024 * 1024

    enum ImportError: LocalizedError, Sendable {
        case fileTooLarge
        case unreadableFile
        case invalidFormat

        var errorDescription: String? {
            switch self {
            case .fileTooLarge: "El archivo supera el límite máximo permitido (25 MB)."
            case .unreadableFile: "No se pudo leer el archivo seleccionado."
            case .invalidFormat: "El archivo no tiene el formato de copia de seguridad de Paladares."
            }
        }
    }

    @MainActor
    static func importJSON(from url: URL, into store: RestaurantStore, existing: [Restaurant]) throws -> Int {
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
        var existingSignatures = Set(existing.map {
            "\($0.name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))|\($0.address.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))"
        })

        var importedCount = 0
        for item in items {
            let trimmedName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else { continue }

            let sig = "\(trimmedName.lowercased())|\(item.address.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))"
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

        return importedCount
    }
}
