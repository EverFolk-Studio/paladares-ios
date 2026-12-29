import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Group of restaurants sharing the same route name.
struct RouteGroup: Identifiable {
    let name: String
    let restaurants: [Restaurant]

    var id: String { name.lowercased() }
}

/// Pure helpers to aggregate restaurants into gastronomic routes.
enum RouteGrouping {
    static func groups(from restaurants: [Restaurant]) -> [RouteGroup] {
        var order: [String] = []
        var displayNames: [String: String] = [:]
        var buckets: [String: [Restaurant]] = [:]

        for restaurant in restaurants {
            for routeName in restaurant.routeNames {
                let key = routeName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                if buckets[key] == nil {
                    order.append(key)
                    displayNames[key] = routeName
                    buckets[key] = []
                }
                buckets[key]?.append(restaurant)
            }
        }

        return order
            .compactMap { key in
                guard let name = displayNames[key], let items = buckets[key] else { return nil }
                return RouteGroup(name: name, restaurants: items.sorted {
                    $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
                })
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

/// Screen to manage gastronomic routes: create, assign, share and import route JSON files.
struct RoutesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Restaurant.name) private var restaurants: [Restaurant]

    @State private var showingNewRouteSheet = false
    @State private var showingImporter = false
    @State private var alertMessage: String?
    @State private var errorMessage: String?

    private var groups: [RouteGroup] {
        RouteGrouping.groups(from: restaurants)
    }

    var body: some View {
        NavigationStack {
            List {
                if groups.isEmpty {
                    Section {
                        ContentUnavailableView {
                            Label("Aún no tienes rutas", systemImage: "flag.checkered")
                        } description: {
                            Text("Crea una ruta como «Tapas Centro» o «Escapada Cádiz» para agrupar restaurantes y compartirla con quien quieras.")
                        } actions: {
                            Button("Crear primera ruta") {
                                showingNewRouteSheet = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .listRowBackground(Color.clear)
                } else {
                    Section("Mis rutas") {
                        ForEach(groups) { group in
                            NavigationLink {
                                RouteDetailView(routeName: group.name)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "flag.checkered")
                                        .foregroundStyle(.orange)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(group.name)
                                            .font(.headline)
                                        Text(group.restaurants.count == 1 ? "1 restaurante" : "\(group.restaurants.count) restaurantes")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    removeRoute(group.name, from: group.restaurants)
                                } label: {
                                    Label("Eliminar ruta", systemImage: "trash")
                                }
                            }
                        }
                    }
                }

                Section {
                    Button {
                        showingImporter = true
                    } label: {
                        Label("Importar ruta (JSON)", systemImage: "square.and.arrow.down")
                    }
                } footer: {
                    Text("Al importar una ruta, los restaurantes nuevos se añaden como «Por probar» y se asocian a esa ruta. Los duplicados se omiten.")
                }
            }
            .navigationTitle("Rutas gastronómicas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingNewRouteSheet = true
                    } label: {
                        Label("Nueva ruta", systemImage: "plus")
                    }
                    .disabled(restaurants.isEmpty)
                }
            }
            .sheet(isPresented: $showingNewRouteSheet) {
                RouteEditorSheet(routeNameToEdit: nil)
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            .alert("Rutas", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("Aceptar", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
            .persistenceErrorAlert($errorMessage)
        }
    }

    private func removeRoute(_ routeName: String, from restaurants: [Restaurant]) {
        let store = RestaurantStore(modelContext: modelContext)
        do {
            for restaurant in restaurants {
                let remaining = restaurant.routeNames.filter {
                    $0.caseInsensitiveCompare(routeName) != .orderedSame
                }
                try store.updateRoutes(remaining, for: restaurant)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            guard let url = urls.first else { return }
            let store = RestaurantStore(modelContext: modelContext)
            do {
                let outcome = try RestaurantExporter.importRoute(from: url, into: store, existing: restaurants)
                if outcome.importedCount == 0 {
                    alertMessage = "La ruta «\(outcome.routeTitle)» no tiene restaurantes nuevos que importar."
                } else {
                    alertMessage = "Ruta «\(outcome.routeTitle)»: \(outcome.importedCount) restaurante(s) añadido(s) a «Por probar»."
                }
            } catch {
                alertMessage = error.localizedDescription
            }
        case let .failure(error):
            alertMessage = error.localizedDescription
        }
    }
}

/// Detail of a single route with its restaurants, sharing and adding more places.
private struct RouteDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Restaurant.name) private var allRestaurants: [Restaurant]

    let routeName: String

    @State private var showingAddSheet = false
    @State private var shareURL: URL?
    @State private var errorMessage: String?

    private var members: [Restaurant] {
        allRestaurants.filter { restaurant in
            restaurant.routeNames.contains { $0.caseInsensitiveCompare(routeName) == .orderedSame }
        }
    }

    private var memberSignature: String {
        members.map(\.id.uuidString).joined(separator: ",")
    }

    private var nonMembers: [Restaurant] {
        allRestaurants.filter { restaurant in
            !restaurant.routeNames.contains { $0.caseInsensitiveCompare(routeName) == .orderedSame }
        }
    }

    var body: some View {
        List {
            Section {
                if members.isEmpty {
                    Text("Esta ruta no tiene restaurantes.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(members) { restaurant in
                        NavigationLink {
                            RestaurantDetailView(restaurant: restaurant)
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(restaurant.name)
                                        .font(.headline)
                                    let meta = [restaurant.cuisine, restaurant.priceRange.rawValue, restaurant.neighborhood]
                                        .filter { !$0.isEmpty }
                                        .joined(separator: " · ")
                                    if !meta.isEmpty {
                                        Text(meta)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 4)
                                VerdictBadge(verdict: restaurant.verdict, compact: true)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                removeFromRoute(restaurant)
                            } label: {
                                Label("Quitar de la ruta", systemImage: "minus.circle")
                            }
                        }
                    }
                }
            } header: {
                Text(routeName)
            }

            Section {
                Button {
                    showingAddSheet = true
                } label: {
                    Label("Añadir restaurantes a la ruta", systemImage: "plus.circle")
                }
                .disabled(nonMembers.isEmpty)
            } footer: {
                if nonMembers.isEmpty {
                    Text("Todos tus restaurantes ya forman parte de esta ruta.")
                }
            }
        }
        .navigationTitle(routeName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let shareURL {
                    ShareLink(item: shareURL) {
                        Label("Compartir ruta", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            RouteEditorSheet(routeNameToEdit: routeName)
        }
        .task(id: memberSignature) {
            if members.isEmpty {
                shareURL = nil
            } else {
                shareURL = RestaurantExporter.exportRoute(title: routeName, restaurants: members)
            }
        }
        .persistenceErrorAlert($errorMessage)
    }

    private func removeFromRoute(_ restaurant: Restaurant) {
        let store = RestaurantStore(modelContext: modelContext)
        do {
            let remaining = restaurant.routeNames.filter {
                $0.caseInsensitiveCompare(routeName) != .orderedSame
            }
            try store.updateRoutes(remaining, for: restaurant)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Sheet to create a new route or add restaurants to an existing route.
private struct RouteEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Restaurant.name) private var restaurants: [Restaurant]

    /// When non-nil, adds restaurants to this existing route instead of creating a new one.
    let routeNameToEdit: String?

    @State private var routeName: String = ""
    @State private var selectedIDs: Set<UUID> = []
    @State private var errorMessage: String?

    private var isAddingToExisting: Bool { routeNameToEdit != nil }

    private var selectableRestaurants: [Restaurant] {
        guard let routeNameToEdit else { return restaurants }
        return restaurants.filter { restaurant in
            !restaurant.routeNames.contains { $0.caseInsensitiveCompare(routeNameToEdit) == .orderedSame }
        }
    }

    private var trimmedRouteName: String {
        (routeNameToEdit ?? routeName).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let routeNameToEdit {
                    Section("Ruta") {
                        LabeledContent("Nombre", value: routeNameToEdit)
                    }
                } else {
                    Section {
                        TextField("Nombre de la ruta (ej. Tapas Centro)", text: $routeName)
                    } header: {
                        Text("Nueva ruta")
                    } footer: {
                        Text("Después podrás compartirla como archivo JSON o importar rutas de otras personas.")
                    }
                }

                Section {
                    if selectableRestaurants.isEmpty {
                        Text(isAddingToExisting
                             ? "Todos tus restaurantes ya están en esta ruta."
                             : "Añade restaurantes primero para crear una ruta.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(selectableRestaurants) { restaurant in
                            Button {
                                toggleSelection(restaurant.id)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: selectedIDs.contains(restaurant.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selectedIDs.contains(restaurant.id) ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(restaurant.name)
                                            .foregroundStyle(.primary)
                                        let meta = [restaurant.cuisine, restaurant.neighborhood]
                                            .filter { !$0.isEmpty }
                                            .joined(separator: " · ")
                                        if !meta.isEmpty {
                                            Text(meta)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text(isAddingToExisting ? "Añadir restaurantes" : "Restaurantes de la ruta")
                }
            }
            .navigationTitle(isAddingToExisting ? "Añadir a la ruta" : "Nueva ruta")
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
                    .disabled(trimmedRouteName.isEmpty || selectedIDs.isEmpty)
                }
            }
            .persistenceErrorAlert($errorMessage)
        }
    }

    private func toggleSelection(_ id: UUID) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func save() {
        let name = trimmedRouteName
        guard !name.isEmpty, !selectedIDs.isEmpty else { return }

        let store = RestaurantStore(modelContext: modelContext)
        do {
            for restaurant in selectableRestaurants where selectedIDs.contains(restaurant.id) {
                var names = restaurant.routeNames
                names.append(name)
                try store.updateRoutes(names, for: restaurant)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
