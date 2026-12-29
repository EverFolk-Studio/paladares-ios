import MapKit
import SwiftData
import SwiftUI
import UIKit

private enum VisitSheetMode: Identifiable {
    case create
    case edit(VisitLog)

    var id: String {
        switch self {
        case .create: "create"
        case let .edit(visit): visit.id.uuidString
        }
    }
}

/// Full detail view for a saved restaurant, including map preview, notes, and visit log.
struct RestaurantDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(UserLocationProvider.self) private var locationProvider

    let restaurant: Restaurant

    @State private var showingEditSheet = false
    @State private var visitSheetMode: VisitSheetMode?
    @State private var showingDeleteConfirmation = false
    @State private var heroImage: Image?
    @State private var saveErrorMessage: String?

    private var sortedVisits: [VisitLog] {
        (restaurant.visits ?? []).sorted { $0.date > $1.date }
    }

    private var latestFavoriteDishNote: String? {
        sortedVisits.first { !$0.favoriteDishes.isEmpty }?.favoriteDishes
    }

    private var latestAvoidDishNote: String? {
        sortedVisits.first { !$0.avoidDishes.isEmpty }?.avoidDishes
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroSection

                VStack(alignment: .leading, spacing: 16) {
                    headerMetadata
                    quickActions

                    if latestFavoriteDishNote != nil || latestAvoidDishNote != nil {
                        dishHighlightsCard
                    }

                    if !restaurant.favoriteDishes.isEmpty {
                        infoCard(
                            title: "Qué pedir",
                            systemImage: "fork.knife",
                            content: restaurant.favoriteDishes
                        )
                    }

                    if !restaurant.notes.isEmpty {
                        infoCard(
                            title: "Notas",
                            systemImage: "note.text",
                            content: restaurant.notes
                        )
                    }

                    locationSection
                    visitsSection
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle(restaurant.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        showingEditSheet = true
                    } label: {
                        Label("Editar", systemImage: "pencil")
                    }

                    Button {
                        visitSheetMode = .create
                    } label: {
                        Label("Registrar visita", systemImage: "calendar.badge.plus")
                    }

                    Divider()

                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Eliminar restaurante", systemImage: "trash")
                    }
                } label: {
                    Label("Opciones", systemImage: "ellipsis.circle")
                        .labelStyle(.iconOnly)
                }
            }
        }
        .task(id: restaurant.photoData) {
            heroImage = ImageProcessor.swiftUIImage(from: restaurant.photoData)
        }
        .sheet(isPresented: $showingEditSheet) {
            RestaurantFormView(restaurant: restaurant)
        }
        .sheet(item: $visitSheetMode) { mode in
            switch mode {
            case .create:
                VisitFormSheet(restaurant: restaurant, visit: nil)
            case let .edit(visit):
                VisitFormSheet(restaurant: restaurant, visit: visit)
            }
        }
        .confirmationDialog(
            "¿Eliminar \(restaurant.name)?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Eliminar", role: .destructive) {
                let store = RestaurantStore(modelContext: modelContext)
                do {
                    try store.deleteRestaurant(restaurant)
                    dismiss()
                } catch {
                    saveErrorMessage = error.localizedDescription
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se eliminará el restaurante y su historial de visitas.")
        }
        .persistenceErrorAlert($saveErrorMessage)
    }

    @ViewBuilder
    private var heroSection: some View {
        if let heroImage {
            heroImage
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .clipped()
        }
    }

    private var headerMetadata: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Verdict + cuisine + price pills - stack vertically at accessibility sizes
            ViewThatFits(in: .horizontal) {
                // Compact horizontal layout
                HStack(alignment: .center, spacing: 8) {
                    VerdictBadge(verdict: restaurant.verdict)

                    Text(restaurant.cuisine)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.fill.tertiary, in: Capsule())

                    Text(restaurant.priceRange.rawValue)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.fill.tertiary, in: Capsule())

                    Spacer(minLength: 0)
                }

                // Stacked layout for accessibility sizes
                VStack(alignment: .leading, spacing: 6) {
                    VerdictBadge(verdict: restaurant.verdict)

                    HStack(spacing: 8) {
                        Text(restaurant.cuisine)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.fill.tertiary, in: Capsule())

                        Text(restaurant.priceRange.rawValue)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.fill.tertiary, in: Capsule())
                    }
                }
            }

            if !restaurant.neighborhood.isEmpty {
                Label(restaurant.neighborhood, systemImage: "location.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let coordinate = restaurant.coordinate,
               let distance = locationProvider.formattedDistance(to: coordinate) {
                Label("A \(distance) de ti", systemImage: "location.north.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text("Última visita: \(restaurant.lastVisitedAt.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var quickActions: some View {
        let isAccessibility = dynamicTypeSize.isAccessibilitySize
        let columns = isAccessibility
            ? [GridItem(.flexible(), spacing: 10)]
            : [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

        return LazyVGrid(columns: columns, spacing: 10) {
            if let coordinate = restaurant.coordinate {
                Menu {
                    ForEach(DirectionsApp.allCases) { app in
                        Button {
                            openDirections(app, coordinate: coordinate)
                        } label: {
                            Label(app.title, systemImage: app.systemImage)
                        }
                    }
                } label: {
                    Label("Cómo llegar", systemImage: "map.fill")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Cómo llegar")
            }

            Button {
                visitSheetMode = .create
            } label: {
                Label("Nueva visita", systemImage: "plus.circle")
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            if let shareImage = ShareCardRenderer.renderImage(for: restaurant) {
                ShareLink(
                    item: shareImage,
                    subject: Text(restaurant.name),
                    message: Text(shareSummary),
                    preview: SharePreview(restaurant.name, image: shareImage)
                ) {
                    Label("Compartir", systemImage: "square.and.arrow.up")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            } else {
                ShareLink(item: shareSummary) {
                    Label("Compartir", systemImage: "square.and.arrow.up")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            if let phoneURL = restaurant.safePhoneURL {
                Link(destination: phoneURL) {
                    Label("Llamar", systemImage: "phone.fill")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            if let websiteURL = restaurant.safeWebsiteURL {
                Link(destination: websiteURL) {
                    Label("Web", systemImage: "safari")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var dishHighlightsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Resumen de platos", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            if let latestFavoriteDishNote {
                dishBadge(text: latestFavoriteDishNote, systemImage: "star.fill", tint: .orange)
            }

            if let latestAvoidDishNote {
                dishBadge(text: latestAvoidDishNote, systemImage: "hand.thumbsdown.fill", tint: .red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 14))
    }

    private func dishBadge(text: String, systemImage: String, tint: Color) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(tint.opacity(0.12), in: Capsule())
            .fixedSize(horizontal: false, vertical: true)
    }

    private func openDirections(_ app: DirectionsApp, coordinate: CLLocationCoordinate2D) {
        let latitude = coordinate.latitude
        let longitude = coordinate.longitude

        switch app {
        case .appleMaps:
            PlaceSearchEngine.openInAppleMaps(name: restaurant.name, latitude: latitude, longitude: longitude)
        case .googleMaps:
            if let appURL = DirectionsService.googleMapsAppURL(latitude: latitude, longitude: longitude),
               UIApplication.shared.canOpenURL(appURL) {
                openURL(appURL)
            } else if let webURL = DirectionsService.googleMapsWebURL(latitude: latitude, longitude: longitude) {
                openURL(webURL)
            }
        case .waze:
            if let appURL = DirectionsService.wazeAppURL(latitude: latitude, longitude: longitude),
               UIApplication.shared.canOpenURL(appURL) {
                openURL(appURL)
            } else if let webURL = DirectionsService.wazeWebURL(latitude: latitude, longitude: longitude) {
                openURL(webURL)
            }
        }
    }

    private var shareSummary: String {
        var lines = ["\(restaurant.name) (\(restaurant.cuisine) • \(restaurant.priceRange.rawValue)) — \(restaurant.verdict.title)"]
        if !restaurant.favoriteDishes.isEmpty {
            lines.append("Qué pedir: \(restaurant.favoriteDishes)")
        }
        if !restaurant.address.isEmpty {
            lines.append("Dirección: \(restaurant.address)")
        }
        return lines.joined(separator: "\n")
    }

    private func infoCard(title: String, systemImage: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(content)
                .font(.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private var locationSection: some View {
        if let coordinate = restaurant.coordinate {
            VStack(alignment: .leading, spacing: 8) {
                Label("Ubicación", systemImage: "mappin.and.ellipse")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                if !restaurant.address.isEmpty {
                    Text(restaurant.address)
                        .font(.subheadline)
                }

                Map(initialPosition: .region(MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
                ))) {
                    Marker(restaurant.name, coordinate: coordinate)
                        .tint(restaurant.verdict.tintColor)
                }
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .allowsHitTesting(false)
                .accessibilityLabel("Mapa de ubicación de \(restaurant.name)")
            }
        } else if !restaurant.address.isEmpty {
            infoCard(title: "Dirección", systemImage: "mappin.and.ellipse", content: restaurant.address)
        }
    }

    private var visitsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Historial de visitas (\(sortedVisits.count))", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            if sortedVisits.isEmpty {
                Text("Todavía no hay visitas registradas.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(sortedVisits) { visit in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(visit.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            VerdictBadge(verdict: visit.verdict)

                            Button {
                                visitSheetMode = .edit(visit)
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(minWidth: 36, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Editar visita")

                            Button(role: .destructive) {
                                deleteVisit(visit)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(minWidth: 36, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Eliminar visita")
                        }

                        if !visit.dishesOrdered.isEmpty {
                            Text("Platos: \(visit.dishesOrdered)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if !visit.favoriteDishes.isEmpty {
                            dishBadge(text: "Estrella: \(visit.favoriteDishes)", systemImage: "star.fill", tint: .orange)
                        }

                        if !visit.avoidDishes.isEmpty {
                            dishBadge(text: "Evitar: \(visit.avoidDishes)", systemImage: "hand.thumbsdown.fill", tint: .red)
                        }

                        if let cost = visit.costPerPerson {
                            Label("\(CostFormatter.perPerson(cost)) por persona", systemImage: "eurosign.circle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.fill.tertiary, in: Capsule())
                        }

                        if !visit.notes.isEmpty {
                            Text(visit.notes)
                                .font(.subheadline)
                        }
                    }
                    .padding()
                    .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func deleteVisit(_ visit: VisitLog) {
        let store = RestaurantStore(modelContext: modelContext)
        do {
            try store.deleteVisit(visit, from: restaurant)
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }
}

/// Sheet to log a new visit or edit an existing one for a restaurant.
private struct VisitFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let restaurant: Restaurant
    let visit: VisitLog?

    @State private var date: Date
    @State private var verdict: Verdict
    @State private var dishesOrdered: String
    @State private var favoriteDishes: String
    @State private var avoidDishes: String
    @State private var costText: String
    @State private var notes: String
    @State private var saveErrorMessage: String?

    private var isEditing: Bool { visit != nil }

    init(restaurant: Restaurant, visit: VisitLog?) {
        self.restaurant = restaurant
        self.visit = visit

        if let visit {
            _date = State(initialValue: visit.date)
            _verdict = State(initialValue: visit.verdict)
            _dishesOrdered = State(initialValue: visit.dishesOrdered)
            _favoriteDishes = State(initialValue: visit.favoriteDishes)
            _avoidDishes = State(initialValue: visit.avoidDishes)
            _costText = State(initialValue: Self.costInputString(visit.costPerPerson))
            _notes = State(initialValue: visit.notes)
        } else {
            _date = State(initialValue: .now)
            _verdict = State(initialValue: restaurant.verdict)
            _dishesOrdered = State(initialValue: "")
            _favoriteDishes = State(initialValue: "")
            _avoidDishes = State(initialValue: "")
            _costText = State(initialValue: "")
            _notes = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Visita") {
                    DatePicker("Fecha", selection: $date, displayedComponents: .date)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Valoración")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        VerdictPickerGrid(selection: $verdict)
                    }
                }

                Section {
                    TextField("Platos pedidos", text: $dishesOrdered, axis: .vertical)
                        .lineLimit(2...4)

                    TextField("Platos estrella (pedir siempre)", text: $favoriteDishes, axis: .vertical)
                        .lineLimit(1...3)

                    TextField("Mejor evitar", text: $avoidDishes, axis: .vertical)
                        .lineLimit(1...3)

                    TextField("Gasto aprox. por persona (€)", text: $costText)
                        .keyboardType(.decimalPad)
                } header: {
                    Text("Platos y gasto")
                } footer: {
                    Text("Estos datos aparecen como insignias en el historial de visitas y en el resumen de la ficha.")
                }

                Section("Notas") {
                    TextField("Comentarios de esta visita", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle(isEditing ? "Editar visita" : "Nueva visita")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        save()
                    }
                    .fontWeight(.semibold)
                }
            }
            .persistenceErrorAlert($saveErrorMessage)
        }
    }

    private func save() {
        let store = RestaurantStore(modelContext: modelContext)
        let cost = parsedCost()
        do {
            if let visit {
                try store.updateVisit(
                    visit,
                    for: restaurant,
                    date: date,
                    verdict: verdict,
                    dishesOrdered: dishesOrdered,
                    favoriteDishes: favoriteDishes,
                    avoidDishes: avoidDishes,
                    costPerPerson: cost,
                    notes: notes
                )
            } else {
                try store.logVisit(
                    for: restaurant,
                    date: date,
                    verdict: verdict,
                    dishesOrdered: dishesOrdered,
                    favoriteDishes: favoriteDishes,
                    avoidDishes: avoidDishes,
                    costPerPerson: cost,
                    notes: notes
                )
            }
            dismiss()
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }

    private func parsedCost() -> Double? {
        let normalized = costText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(normalized), value.isFinite, value > 0 else { return nil }
        return value
    }

    private static func costInputString(_ value: Double?) -> String {
        guard let value, value.isFinite, value > 0 else { return "" }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = false
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
