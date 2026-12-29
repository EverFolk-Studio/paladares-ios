import Charts
import SwiftData
import SwiftUI

/// Native Swift Charts analytics view for cuisines, verdicts, and price distribution.
struct StatsView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Restaurant.lastVisitedAt, order: .reverse)
    private var restaurants: [Restaurant]

    private var totalVisits: Int {
        restaurants.reduce(0) { $0 + max(1, $1.visitCount) }
    }

    private var repeatRatioText: String {
        guard !restaurants.isEmpty else { return "0%" }
        let count = restaurants.count { $0.verdict == .repeatVisit }
        return "\(Int((Double(count) / Double(restaurants.count) * 100).rounded()))%"
    }

    private var cuisineCounts: [(cuisine: String, count: Int)] {
        let grouped = Dictionary(grouping: restaurants, by: \.cuisine)
        return grouped
            .map { (cuisine: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }
            .prefix(6)
            .map { $0 }
    }

    private var priceCounts: [(price: PriceRange, count: Int)] {
        PriceRange.allCases.map { price in
            (price: price, count: restaurants.count { $0.priceRange == price })
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if restaurants.isEmpty {
                    ContentUnavailableView(
                        "Sin estadísticas todavía",
                        systemImage: "chart.bar.xaxis",
                        description: Text("Añade restaurantes a tu diario para ver tus cocinas favoritas, rangos de precio y valoraciones.")
                    )
                    .padding(.top, 60)
                } else {
                    VStack(spacing: 16) {
                        summaryGrid
                        cuisineChartCard
                        priceChartCard
                    }
                    .padding(16)
                }
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Estadísticas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
    }

    private var summaryGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            statCard(title: "Restaurantes", value: "\(restaurants.count)", icon: "fork.knife", color: .orange)
            statCard(title: "Visitas totales", value: "\(totalVisits)", icon: "clock.arrow.circlepath", color: .blue)
            statCard(title: "Repetiría", value: repeatRatioText, icon: "heart.fill", color: .green)
            statCard(
                title: "Cocina top",
                value: cuisineCounts.first?.cuisine ?? "—",
                icon: "star.fill",
                color: .purple
            )
        }
    }

    private func statCard(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(color)
            Text(value)
                .font(.title2.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .liquidGlassContentCard(cornerRadius: 16)
    }

    private var cuisineChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cocinas más guardadas")
                .font(.headline)

            Chart(cuisineCounts, id: \.cuisine) { item in
                BarMark(
                    x: .value("Sitios", item.count),
                    y: .value("Cocina", item.cuisine)
                )
                .foregroundStyle(Color.accentColor.gradient)
                .cornerRadius(6)
                .annotation(position: .trailing) {
                    Text("\(item.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: CGFloat(max(120, cuisineCounts.count * 34)))
            .chartXAxis(.hidden)
        }
        .padding(16)
        .liquidGlassContentCard(cornerRadius: 18)
    }

    private var priceChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Distribución por precio")
                .font(.headline)

            Chart(priceCounts, id: \.price.id) { item in
                BarMark(
                    x: .value("Rango", item.price.rawValue),
                    y: .value("Sitios", item.count)
                )
                .foregroundStyle(.orange.gradient)
                .cornerRadius(6)
            }
            .frame(height: 160)
        }
        .padding(16)
        .liquidGlassContentCard(cornerRadius: 18)
    }
}
