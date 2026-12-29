import OSLog
import SwiftData
import SwiftUI

private let appLogger = Logger(subsystem: "es.everfolkstudio.paladares", category: "AppInit")

@main
struct PaladaresApp: App {
    private let modelContainer: ModelContainer
    @State private var locationProvider = UserLocationProvider()
    @State private var authStore = AuthSessionStore()
    @State private var rankingService = RankingService.shared

    init() {
        DiagnosticsMonitor.shared.start()

        let schema = Schema(versionedSchema: PaladaresSchemaV1.self)
        let cloudConfig = ModelConfiguration(
            "PaladaresStore",
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .automatic
        )

        if let container = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
            self.modelContainer = container
            Self.applyCompleteFileProtection(to: cloudConfig.url)
            CloudMigrationService.migrateLocalStoreIfNeeded(to: container.mainContext, schema: schema)
        } else {
            // Fallback to local-only persistence when CloudKit entitlements are not enabled (e.g., Personal Team / Simulator / CI).
            let localConfig = ModelConfiguration(
                "PaladaresLocalStore",
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            if let localContainer = try? ModelContainer(for: schema, configurations: [localConfig]) {
                self.modelContainer = localContainer
                Self.applyCompleteFileProtection(to: localConfig.url)
            } else {
                appLogger.error("Disk ModelContainer initialization failed; falling back to in-memory store.")
                let memoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                do {
                    self.modelContainer = try ModelContainer(for: schema, configurations: [memoryConfig])
                } catch {
                    fatalError("Failed to initialize in-memory SwiftData ModelContainer: \(error)")
                }
            }
        }
        RestaurantStore.syncWidgetSnapshot(from: modelContainer.mainContext)
    }

    private static func applyCompleteFileProtection(to storeURL: URL) {
        let directoryURL = storeURL.deletingLastPathComponent()
        let fileManager = FileManager.default
        try? fileManager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: directoryURL.path)
        let baseName = storeURL.lastPathComponent
        if let siblings = try? fileManager.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) {
            for item in siblings where item.lastPathComponent.hasPrefix(baseName) {
                try? fileManager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: item.path)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(locationProvider)
                .environment(authStore)
                .environment(rankingService)
        }
        .modelContainer(modelContainer)
    }
}
