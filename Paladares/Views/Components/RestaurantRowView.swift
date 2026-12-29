import SwiftUI

/// Apple Wallet-style pass card summarizing a saved restaurant.
struct RestaurantRowView: View {
    let restaurant: Restaurant
    @State private var thumbnailImage: Image?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(UserLocationProvider.self) private var locationProvider

    private var distanceText: String? {
        guard let coordinate = restaurant.coordinate else { return nil }
        return locationProvider.formattedDistance(to: coordinate)
    }

    private var isAccessibilitySize: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        HStack(spacing: 12) {
            thumbnail

            VStack(alignment: .leading, spacing: 4) {
                if isAccessibilitySize {
                    // Stack verdict badge below title at accessibility sizes
                    VStack(alignment: .leading, spacing: 4) {
                        Text(restaurant.name)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        VerdictBadge(verdict: restaurant.verdict, compact: true)
                    }
                } else {
                    // Compact horizontal layout with verdict inline
                    HStack(alignment: .center, spacing: 8) {
                        Text(restaurant.name)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        Label(restaurant.verdict.title, systemImage: restaurant.verdict.systemImage)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.22), in: Capsule())
                    }
                }

                HStack(spacing: 5) {
                    Text(restaurant.cuisine)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .lineLimit(1)

                    Text("•")
                        .foregroundStyle(Color.white.opacity(0.55))

                    Text(restaurant.priceRange.rawValue)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.88))
                        .lineLimit(1)

                    if !restaurant.neighborhood.isEmpty {
                        Text("•")
                            .foregroundStyle(Color.white.opacity(0.55))
                        Text(restaurant.neighborhood)
                            .font(.subheadline)
                            .foregroundStyle(Color.white.opacity(0.82))
                            .lineLimit(1)
                    }
                }

                if let distanceText {
                    Label(distanceText, systemImage: "location.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.86))
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: restaurant.verdict.walletGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: shape
        )
        .overlay(
            shape.stroke(Color.white.opacity(0.24), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.24), radius: 7, x: 0, y: -3)
        .accessibilityElement(children: .combine)
        .task(id: restaurant.photoData) {
            if let data = restaurant.photoData {
                if let cached = ImageProcessor.cachedThumbnail(for: restaurant.id, byteCount: data.count) {
                    thumbnailImage = cached
                } else {
                    thumbnailImage = await ImageProcessor.loadThumbnailAsync(from: data, cacheID: restaurant.id)
                }
            } else {
                thumbnailImage = nil
            }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let image = thumbnailImage ?? restaurant.photoData.flatMap({ ImageProcessor.cachedThumbnail(for: restaurant.id, byteCount: $0.count) }) {
            image
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.30), lineWidth: 1)
                )
        } else {
            placeholderIcon
        }
    }

    private var placeholderIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.18))
                .frame(width: 44, height: 44)

            Image(systemName: "fork.knife")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
        }
    }
}
