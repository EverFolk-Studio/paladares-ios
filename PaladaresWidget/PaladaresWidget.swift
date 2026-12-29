import SwiftUI
import WidgetKit

struct PaladaresWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct PaladaresWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PaladaresWidgetEntry {
        PaladaresWidgetEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (PaladaresWidgetEntry) -> Void) {
        let snapshot = context.isPreview ? WidgetSnapshot.preview : WidgetSnapshotStore.load()
        completion(PaladaresWidgetEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PaladaresWidgetEntry>) -> Void) {
        let entry = PaladaresWidgetEntry(date: .now, snapshot: WidgetSnapshotStore.load())
        let nextUpdate = Calendar.current.date(byAdding: .hour, value: 4, to: .now) ?? .now.addingTimeInterval(14_400)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct PaladaresWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PaladaresWidgetEntry

    var body: some View {
        switch family {
        case .accessoryRectangular:
            accessoryView
        case .systemMedium:
            mediumView
        default:
            smallView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "fork.knife.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)
                Spacer()
                Text("\(entry.snapshot.repeatCount) ★")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if let featured = entry.snapshot.featured {
                Text("¿Dónde vamos hoy?")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(featured.name)
                    .font(.headline)
                    .lineLimit(2)
                Text(subtitle(for: featured))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text("Paladares")
                    .font(.headline)
                Text("Añade tu primer restaurante")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .widgetURL(deepLinkURL(for: entry.snapshot.featured))
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Label("¿Dónde vamos?", systemImage: "dice.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)

                if let featured = entry.snapshot.featured {
                    Text(featured.name)
                        .font(.title3.weight(.bold))
                        .lineLimit(2)
                    Text(subtitle(for: featured))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("Sin restaurantes")
                        .font(.headline)
                    Text("Guarda sitios para ver sugerencias.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
                Text("\(entry.snapshot.totalCount) guardados · \(entry.snapshot.repeatCount) repetiría")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !entry.snapshot.highlights.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(entry.snapshot.highlights.prefix(3)) { item in
                        Link(destination: deepLinkURL(for: item) ?? URL(string: "paladares://list")!) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .foregroundStyle(.primary)
                                Text(item.cuisine)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(deepLinkURL(for: entry.snapshot.featured))
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var accessoryView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Paladares", systemImage: "fork.knife")
                .font(.caption2.weight(.semibold))
            if let featured = entry.snapshot.featured {
                Text(featured.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle(for: featured))
                    .font(.caption2)
                    .lineLimit(1)
            } else {
                Text("\(entry.snapshot.totalCount) restaurantes")
                    .font(.caption)
            }
        }
        .widgetURL(deepLinkURL(for: entry.snapshot.featured))
        .containerBackground(.clear, for: .widget)
    }

    private func subtitle(for item: WidgetRestaurantItem) -> String {
        [item.cuisine, item.priceSymbol, item.neighborhood]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func deepLinkURL(for item: WidgetRestaurantItem?) -> URL? {
        guard let item else { return nil }
        return URL(string: "paladares://restaurant/\(item.id.uuidString)")
    }
}

struct PaladaresWidget: Widget {
    let kind = "PaladaresWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PaladaresWidgetProvider()) { entry in
            PaladaresWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("¿Dónde vamos hoy?")
        .description("Muestra un restaurante recomendado de tu diario Paladares.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

@main
struct PaladaresWidgetBundle: WidgetBundle {
    var body: some Widget {
        PaladaresWidget()
    }
}

private extension WidgetSnapshot {
    static let preview = WidgetSnapshot(
        updatedAt: .now,
        totalCount: 12,
        repeatCount: 5,
        featured: WidgetRestaurantItem(
            id: UUID(),
            name: "Casa Brava",
            cuisine: "Española",
            neighborhood: "Chamberí",
            priceSymbol: "€€",
            verdictRaw: "repeat",
            verdictTitle: "Repetiría"
        ),
        highlights: [
            WidgetRestaurantItem(
                id: UUID(),
                name: "Kuro Ramen",
                cuisine: "Japonesa",
                neighborhood: "Malasaña",
                priceSymbol: "€",
                verdictRaw: "repeat",
                verdictTitle: "Repetiría"
            ),
            WidgetRestaurantItem(
                id: UUID(),
                name: "Trattoria Bellavista",
                cuisine: "Italiana",
                neighborhood: "Salamanca",
                priceSymbol: "€€€",
                verdictRaw: "liked",
                verdictTitle: "Me gustó"
            )
        ]
    )
}
