import Foundation
import WidgetKit

/// Lightweight, Codable snapshot shared between Paladares and PaladaresWidget via App Groups.
struct WidgetRestaurantItem: Codable, Identifiable, Sendable, Equatable {
    let id: UUID
    let name: String
    let cuisine: String
    let neighborhood: String
    let priceSymbol: String
    let verdictRaw: String
    let verdictTitle: String
}

struct WidgetSnapshot: Codable, Sendable, Equatable {
    let updatedAt: Date
    let totalCount: Int
    let repeatCount: Int
    let featured: WidgetRestaurantItem?
    let highlights: [WidgetRestaurantItem]

    static let empty = WidgetSnapshot(
        updatedAt: .now,
        totalCount: 0,
        repeatCount: 0,
        featured: nil,
        highlights: []
    )
}

enum WidgetSnapshotStore {
    static let appGroupID = "group.es.everfolkstudio.paladares"
    private static let fileName = "paladares-widget-snapshot.json"

    static var containerDirectoryURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    private static var snapshotFileURL: URL? {
        containerDirectoryURL?.appendingPathComponent(fileName)
    }

    static func save(_ snapshot: WidgetSnapshot, reloadTimelines: Bool = true) {
        guard let url = snapshotFileURL else { return }
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: [.atomic, .completeFileProtection])
            if reloadTimelines {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    static func load() -> WidgetSnapshot {
        guard let url = snapshotFileURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return .empty
        }
        return decoded
    }
}
