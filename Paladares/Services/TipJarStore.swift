import Foundation
import Observation
import OSLog
import StoreKit

private let tipJarLogger = Logger(subsystem: "es.everfolkstudio.paladares", category: "TipJar")

/// Metadata for each consumable tip level shown in the Tip Jar.
struct TipTier: Identifiable, Sendable, Equatable {
    let id: String
    let title: String
    let icon: String
    let fallbackPrice: Decimal

    var fallbackPriceText: String {
        fallbackPrice.formatted(.currency(code: "EUR").locale(Locale(identifier: "es_ES")))
    }
}

/// Native StoreKit 2 Tip Jar backed by consumable products.
@MainActor
@Observable
final class TipJarStore {
    static let shared = TipJarStore()

    nonisolated static let coffeeID = "es.everfolkstudio.paladares.tip.coffee"
    nonisolated static let tapasID = "es.everfolkstudio.paladares.tip.tapas"
    nonisolated static let dinnerID = "es.everfolkstudio.paladares.tip.dinner"

    /// Tip levels ordered from lowest to highest price.
    nonisolated static let tiers: [TipTier] = [
        TipTier(id: coffeeID, title: "Café para Paladares", icon: "cup.and.saucer.fill", fallbackPrice: Decimal(199) / Decimal(100)),
        TipTier(id: tapasID, title: "Ración de tapas", icon: "fork.knife", fallbackPrice: Decimal(499) / Decimal(100)),
        TipTier(id: dinnerID, title: "Cena completa", icon: "sparkles", fallbackPrice: Decimal(999) / Decimal(100)),
    ]

    nonisolated static let productIDs: [String] = tiers.map(\.id)

    private static let completedCountKey = "paladares.tipJar.completedCount"

    private(set) var products: [Product] = []
    private(set) var isLoading = false
    private(set) var isPurchasing = false
    private(set) var thankYouMessage: String?
    private(set) var errorMessage: String?
    private(set) var completedTipsCount: Int

    private var updatesTask: Task<Void, Never>?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, startsListening: Bool = true) {
        self.defaults = defaults
        self.completedTipsCount = defaults.integer(forKey: Self.completedCountKey)
        guard startsListening else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.handleTransactionUpdate(result)
            }
        }
    }

    nonisolated static func tier(for productID: String) -> TipTier? {
        tiers.first { $0.id == productID }
    }

    /// Loads the consumable products from StoreKit and sorts them by ascending price.
    func loadProducts() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let loaded = try await Product.products(for: Self.productIDs)
            products = loaded.sorted { $0.price < $1.price }
            tipJarLogger.info("Loaded \(loaded.count, privacy: .public) tip products")
        } catch {
            products = []
            errorMessage = "No se pudieron cargar las propinas. Inténtalo de nuevo en unos instantes."
            tipJarLogger.error("Failed to load tip products: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Purchases the selected consumable product and updates the feedback state.
    func purchase(_ product: Product) async {
        guard !isPurchasing else { return }
        isPurchasing = true
        errorMessage = nil
        thankYouMessage = nil
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    registerCompletedTip(for: product)
                case .unverified(_, let error):
                    errorMessage = "No pudimos verificar esta compra: \(error.localizedDescription)"
                    tipJarLogger.error("Unverified tip transaction: \(error.localizedDescription, privacy: .public)")
                }
            case .userCancelled:
                break
            case .pending:
                errorMessage = "Tu propina está pendiente de aprobación. Te avisaremos cuando se complete."
            @unknown default:
                errorMessage = "No se pudo completar la compra. Inténtalo de nuevo."
            }
        } catch {
            errorMessage = "No se pudo completar la propina: \(error.localizedDescription)"
            tipJarLogger.error("Tip purchase failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func handleTransactionUpdate(_ result: VerificationResult<Transaction>) async {
        switch result {
        case .verified(let transaction):
            await transaction.finish()
            tipJarLogger.info("Finished verified tip transaction \(transaction.id, privacy: .public)")
        case .unverified(_, let error):
            tipJarLogger.error("Unverified transaction update: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func registerCompletedTip(for product: Product) {
        completedTipsCount += 1
        defaults.set(completedTipsCount, forKey: Self.completedCountKey)
        let title = Self.tier(for: product.id)?.title ?? product.displayName
        thankYouMessage = "¡Gracias por invitar al estudio a «\(title)»! Tu apoyo mantiene Paladares gratis y sin anuncios."
    }
}
