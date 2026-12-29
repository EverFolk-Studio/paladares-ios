import Foundation
import OSLog

private let analyticsLogger = Logger(subsystem: "es.everfolkstudio.paladares", category: "Analytics")

/// Privacy-preserving key funnel events (no PII, no restaurant names or IDs).
enum AnalyticsEvent: String, Sendable, CaseIterable {
    case addRestaurantStarted = "add_restaurant_started"
    case addRestaurantSaved = "add_restaurant_saved"
    case visitLogged = "visit_logged"
    case rouletteUsed = "roulette_used"
    case backupExported = "backup_exported"
    case dataDeleted = "data_deleted"
    case tipPurchased = "tip_purchased"
}

/// Abstract telemetry sink so analytics stays decoupled from any external SDK.
protocol AnalyticsSink: Sendable {
    func record(_ event: AnalyticsEvent)
}

/// Default no-op sink ensuring zero telemetry unless explicitly enabled.
struct NoOpAnalyticsSink: AnalyticsSink {
    func record(_ event: AnalyticsEvent) {}
}

/// Local-only OSLog sink for debugging key feature usage without network calls.
struct OSLogAnalyticsSink: AnalyticsSink {
    func record(_ event: AnalyticsEvent) {
        analyticsLogger.info("Analytics event: \(event.rawValue, privacy: .public)")
    }
}

/// Lightweight, decoupled analytics facade (no external SDKs or tracking).
@MainActor
final class AnalyticsService {
    static let shared = AnalyticsService()
    static let localLoggingKey = "paladares.analytics.localLoggingEnabled"

    private let defaults: UserDefaults
    private var customSink: (any AnalyticsSink)?

    init(defaults: UserDefaults = .standard, sink: (any AnalyticsSink)? = nil) {
        self.defaults = defaults
        self.customSink = sink
    }

    var isLocalLoggingEnabled: Bool {
        get { defaults.bool(forKey: Self.localLoggingKey) }
        set { defaults.set(newValue, forKey: Self.localLoggingKey) }
    }

    func record(_ event: AnalyticsEvent) {
        if let customSink {
            customSink.record(event)
            return
        }
        let sink: any AnalyticsSink = isLocalLoggingEnabled ? OSLogAnalyticsSink() : NoOpAnalyticsSink()
        sink.record(event)
    }
}
