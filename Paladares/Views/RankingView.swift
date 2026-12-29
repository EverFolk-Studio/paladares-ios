import SwiftUI

/// Global anonymous community rankings for Repetiría, Por probar, and No me gustó.
struct RankingView: View {
    @Environment(RankingService.self) private var rankingService
    @Environment(UserLocationProvider.self) private var locationProvider
    @State private var selectedCategory: RankingCategory = .repeatVisit

    private var entries: [RankingEntry] {
        rankingService.rankings.entries(for: selectedCategory)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Categoría", selection: $selectedCategory) {
                    ForEach(RankingCategory.allCases) { category in
                        Text(category.title).tag(category)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if !rankingService.isConfigured {
                    ContentUnavailableView(
                        "Clasificación global pendiente",
                        systemImage: "trophy",
                        description: Text("Configura RANKING_API_BASE_URL para ver el ranking anónimo de la comunidad.")
                    )
                } else if rankingService.isLoading && entries.isEmpty {
                    Spacer()
                    ProgressView("Cargando clasificación…")
                    Spacer()
                } else if let errorMessage = rankingService.errorMessage, entries.isEmpty {
                    ContentUnavailableView {
                        Label("Sin conexión", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Reintentar") {
                            Task { await rankingService.fetchRankings() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if entries.isEmpty {
                    ContentUnavailableView(
                        "Aún no hay votos",
                        systemImage: selectedCategory.systemImage,
                        description: Text("Los restaurantes verificados con Apple Maps aparecerán aquí cuando reciban votos anónimos.")
                    )
                } else {
                    List {
                        Section {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                                RankingRow(rank: index + 1, entry: entry, category: selectedCategory)
                            }
                        } footer: {
                            Text("Solo se muestran totales agregados de restaurantes verificados con Apple Maps. Ningún usuario puede ver quién ha votado.")
                        }
                    }
                    .listStyle(.insetGrouped)
                    .refreshable {
                        await rankingService.fetchRankings()
                    }
                }
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Clasificación")
            .task {
                locationProvider.requestPermissionIfNeeded()
                await rankingService.fetchRankings()
            }
        }
    }
}

private struct RankingRow: View {
    let rank: Int
    let entry: RankingEntry
    let category: RankingCategory
    @Environment(UserLocationProvider.self) private var locationProvider

    private var distanceText: String? {
        guard let coordinate = entry.coordinate else { return nil }
        return locationProvider.formattedDistance(to: coordinate)
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("#\(rank)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(rankColor)
                .frame(width: 34, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name)
                    .font(.headline)
                    .lineLimit(1)

                let subtitle = [entry.cuisine, entry.neighborhood, distanceText ?? ""]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Label("\(entry.count)", systemImage: category.systemImage)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(tintColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(tintColor.opacity(0.14), in: Capsule())
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var rankColor: Color {
        switch rank {
        case 1: .orange
        case 2: .secondary
        case 3: .brown
        default: .secondary
        }
    }

    private var tintColor: Color {
        switch category {
        case .repeatVisit: .green
        case .wantToTry: .orange
        case .disliked: .red
        }
    }
}
