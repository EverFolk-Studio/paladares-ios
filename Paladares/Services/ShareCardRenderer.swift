import SwiftUI

/// Renders a visual Apple Wallet-inspired pass card for sharing a restaurant recommendation.
@MainActor
enum ShareCardRenderer {
    static func renderImage(for restaurant: Restaurant) -> Image? {
        let card = RestaurantShareCard(
            name: restaurant.name,
            cuisine: restaurant.cuisine,
            neighborhood: restaurant.neighborhood,
            priceSymbol: restaurant.priceRange.rawValue,
            verdict: restaurant.verdict,
            favoriteDishes: restaurant.favoriteDishes
        )

        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0
        guard let uiImage = renderer.uiImage else { return nil }
        return Image(uiImage: uiImage)
    }
}

private struct RestaurantShareCard: View {
    let name: String
    let cuisine: String
    let neighborhood: String
    let priceSymbol: String
    let verdict: Verdict
    let favoriteDishes: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Paladares", systemImage: "fork.knife")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Label(verdict.title, systemImage: verdict.systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.22), in: Capsule())
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                let meta = [cuisine, priceSymbol, neighborhood]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                Text(meta)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
            }

            if !favoriteDishes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("QUÉ PEDIR")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.72))
                    Text(favoriteDishes)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(20)
        .frame(width: 360, alignment: .leading)
        .background(
            LinearGradient(
                colors: verdict.walletGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
    }
}
