import Foundation

/// Lightweight inbox stored in the App Group container for Share Extension imports.
struct PendingSharedPlace: Codable, Sendable, Equatable {
    let name: String
    let websiteURL: String
    let notes: String
    let createdAt: Date
}

enum SharedInboxStore {
    static let appGroupID = "group.es.everfolkstudio.paladares"
    private static let fileName = "paladares-shared-inbox.json"

    private static var inboxURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(fileName)
    }

    static func savePending(_ place: PendingSharedPlace) {
        guard let url = inboxURL,
              let data = try? JSONEncoder().encode(place) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    static func consumePending() -> PendingSharedPlace? {
        guard let url = inboxURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(PendingSharedPlace.self, from: data) else {
            return nil
        }
        try? FileManager.default.removeItem(at: url)
        return decoded
    }

    /// Removes any pending shared place from the App Group inbox.
    static func clearAll() {
        guard let url = inboxURL else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
