import StoreKit
import SwiftData
import SwiftUI

/// Main searchable and filterable list of visited restaurants.
struct RestaurantListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @Environment(RestaurantCatalog.self) private var catalog
    @Environment(AuthSessionStore.self) private var authStore

    @Binding var spotlightRestaurantID: UUID?

    @Query(sort: \Restaurant.lastVisitedAt, order: .reverse)
    private var restaurants: [Restaurant]

    @State private var showingAddSheet = false
    @State private var showingPrivacySheet = false
    @State private var showingAccountSheet = false
    @State private var showingStatsSheet = false
    @State private var showingRouletteSheet = false
    @State private var showingRoutesSheet = false
    @State private var showingTipJarSheet = false
    @State private var pendingSharedPlace: PendingSharedPlace?
    @State private var randomPick: Restaurant?
    @State private var saveErrorMessage: String?

    init(spotlightRestaurantID: Binding<UUID?> = .constant(nil)) {
        _spotlightRestaurantID = spotlightRestaurantID
    }

    private var filteredRestaurants: [Restaurant] {
        catalog.filtered(from: restaurants)
    }

    private var availableCuisines: [String] {
        catalog.availableCuisines(from: restaurants)
    }

    private var filterBinding: Binding<RestaurantFilter> {
        Binding(get: { catalog.filter }, set: { catalog.filter = $0 })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: DesignTokens.Spacing.sm) {
                    if !restaurants.isEmpty {
                        BentoStatsHeader(
                            totalCount: restaurants.count,
                            repeatCount: restaurants.count { $0.verdict == .repeatVisit },
                            wantToTryCount: restaurants.count { $0.verdict == .wantToTry },
                            isRepeatFilterActive: catalog.filter.selectedVerdict == .repeatVisit,
                            isWantToTryFilterActive: catalog.filter.selectedVerdict == .wantToTry,
                            onTapTotal: { catalog.filter.selectedVerdict = nil },
                            onTapRepeat: {
                                catalog.filter.selectedVerdict = (catalog.filter.selectedVerdict == .repeatVisit) ? nil : .repeatVisit
                            },
                            onTapWantToTry: {
                                catalog.filter.selectedVerdict = (catalog.filter.selectedVerdict == .wantToTry) ? nil : .wantToTry
                            }
                        )

                        verdictFilterStrip
                    }

                    if filteredRestaurants.isEmpty {
                        emptyStateView
                            .padding(.top, 20)
                    } else {
                        LazyVStack(spacing: -14) {
                            ForEach(Array(filteredRestaurants.enumerated()), id: \.element.id) { index, restaurant in
                                NavigationLink {
                                    RestaurantDetailView(restaurant: restaurant)
                                } label: {
                                    RestaurantRowView(restaurant: restaurant)
                                }
                                .buttonStyle(.plain)
                                .paladaresParallax()
                                .zIndex(Double(index))
                                .contextMenu {
                                    Button {
                                        toggleRepeatVerdict(for: restaurant)
                                    } label: {
                                        Label(
                                            restaurant.verdict == .repeatVisit ? "Marcar como Me gustó" : "Marcar como Repetiría",
                                            systemImage: restaurant.verdict == .repeatVisit ? "hand.thumbsup.fill" : "heart.fill"
                                        )
                                    }

                                    Button(role: .destructive) {
                                        deleteRestaurant(restaurant)
                                    } label: {
                                        Label("Eliminar", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(.top, DesignTokens.Spacing.micro)
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.sm)
                .padding(.vertical, DesignTokens.Spacing.xs)
            }
            .background {
                LiquidGlassBackground()
            }
            .overlay(alignment: .bottomTrailing) {
                floatingTipJarButton
            }
            .navigationTitle("Paladares")
            .searchable(text: filterBinding.searchText, prompt: "Nombre, barrio, cocina o plato")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    filterAndSortMenu
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !restaurants.isEmpty {
                        Button {
                            showingRouletteSheet = true
                        } label: {
                            Image(systemName: "dice.fill")
                        }
                        .accessibilityLabel("¿Dónde comemos hoy?")

                        Button {
                            showingRoutesSheet = true
                        } label: {
                            Image(systemName: "flag.checkered")
                        }
                        .accessibilityLabel("Rutas gastronómicas")

                        Button {
                            showingStatsSheet = true
                        } label: {
                            Image(systemName: "chart.bar.xaxis")
                        }
                        .accessibilityLabel("Estadísticas")
                    }

                    Button {
                        showingAccountSheet = true
                    } label: {
                        Image(systemName: authStore.session == nil ? "person.crop.circle" : "person.crop.circle.badge.checkmark")
                    }
                    .accessibilityLabel("Cuenta")

                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Añadir restaurante")
                }
            }
            .navigationDestination(item: $randomPick) { restaurant in
                RestaurantDetailView(restaurant: restaurant)
            }
            .onChange(of: spotlightRestaurantID) { _, newID in
                openSpotlightRestaurant(id: newID)
            }
            .onAppear {
                openSpotlightRestaurant(id: spotlightRestaurantID)
                checkSharedInbox()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    checkSharedInbox()
                }
            }
            .onChange(of: restaurants.count) { oldCount, newCount in
                evaluateReviewPrompt(oldCount: oldCount, newCount: newCount)
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: randomPick?.id)
            .sensoryFeedback(.selection, trigger: catalog.filter.selectedVerdict)
            .sheet(isPresented: $showingAddSheet) {
                RestaurantFormView()
            }
            .sheet(isPresented: $showingPrivacySheet) {
                PrivacyInfoSheet()
            }
            .sheet(isPresented: $showingTipJarSheet) {
                TipJarSheet()
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showingAccountSheet) {
                AccountSheet()
            }
            .sheet(isPresented: $showingStatsSheet) {
                StatsView()
            }
            .sheet(isPresented: $showingRouletteSheet) {
                FoodRouletteSheet(restaurants: restaurants)
            }
            .sheet(isPresented: $showingRoutesSheet) {
                RoutesView()
            }
            .sheet(item: Binding(
                get: { pendingSharedPlace.map { SharedPlaceBox(place: $0) } },
                set: { if $0 == nil { pendingSharedPlace = nil } }
            )) { box in
                RestaurantFormView(sharedPlace: box.place)
            }
            .persistenceErrorAlert($saveErrorMessage)
        }
    }

    private var verdictFilterStrip: some View {
        let counts = Dictionary(restaurants.map { ($0.verdict, 1) }, uniquingKeysWith: +)

        return ViewThatFits(in: .horizontal) {
            // Try horizontal grid first (wider minimum)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], alignment: .leading, spacing: 8) {
                filterChips(counts: counts)
            }

            // Fallback: horizontal scrolling chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChips(counts: counts)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private func filterChips(counts: [Verdict: Int]) -> some View {
        filterChip(title: "Todos (\(restaurants.count))", isSelected: catalog.filter.selectedVerdict == nil) {
            catalog.filter.selectedVerdict = nil
        }

        ForEach(Verdict.allCases) { verdict in
            let count = counts[verdict, default: 0]
            filterChip(
                title: "\(verdict.title) (\(count))",
                systemImage: verdict.systemImage,
                tint: verdict.tintColor,
                isSelected: catalog.filter.selectedVerdict == verdict
            ) {
                catalog.filter.selectedVerdict = (catalog.filter.selectedVerdict == verdict) ? nil : verdict
            }
        }
    }

    private func filterChip(
        title: String,
        systemImage: String? = nil,
        tint: Color = .accentColor,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .liquidGlassChip(tint: tint, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var floatingTipJarButton: some View {
        Button {
            showingTipJarSheet = true
        } label: {
            Image(systemName: "cup.and.saucer.fill")
                .font(PaladaresType.bodyData.weight(.semibold))
                .foregroundStyle(.orange)
                .frame(width: DesignTokens.Size.floatingButton, height: DesignTokens.Size.floatingButton)
                .background(.regularMaterial, in: Circle())
                .overlay(
                    Circle()
                        .strokeBorder(Color.orange.opacity(0.28), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .padding(.trailing, DesignTokens.Spacing.sm)
        .padding(.bottom, DesignTokens.Spacing.sm)
        .accessibilityLabel("Invitar a un café")
        .accessibilityHint("Abre las opciones voluntarias para apoyar a Paladares")
    }

    private var filterAndSortMenu: some View {
        Menu {
            Picker("Ordenar por", selection: filterBinding.sortOrder) {
                ForEach(RestaurantSortOrder.allCases) { order in
                    Text(order.title).tag(order)
                }
            }

            if !availableCuisines.isEmpty {
                Menu("Tipo de cocina") {
                    Button("Todas") { catalog.filter.selectedCuisine = nil }
                    ForEach(availableCuisines, id: \.self) { cuisine in
                        Button {
                            catalog.filter.selectedCuisine = cuisine
                        } label: {
                            if catalog.filter.selectedCuisine == cuisine {
                                Label(cuisine, systemImage: "checkmark")
                            } else {
                                Text(cuisine)
                            }
                        }
                    }
                }
            }

            Menu("Precio") {
                Button("Todos") { catalog.filter.selectedPriceRange = nil }
                ForEach(PriceRange.allCases) { price in
                    Button {
                        catalog.filter.selectedPriceRange = price
                    } label: {
                        if catalog.filter.selectedPriceRange == price {
                            Label("\(price.rawValue) — \(price.description)", systemImage: "checkmark")
                        } else {
                            Text("\(price.rawValue) — \(price.description)")
                        }
                    }
                }
            }

            if catalog.filter.hasActiveFilters {
                Divider()
                Button("Limpiar filtros", role: .destructive) {
                    catalog.filter.resetFilters()
                }
            }

            Divider()
            Button {
                showingRoutesSheet = true
            } label: {
                Label("Rutas gastronómicas", systemImage: "flag.checkered")
            }

            Button {
                showingPrivacySheet = true
            } label: {
                Label("Privacidad e información", systemImage: "hand.raised")
            }
        } label: {
            Label(
                "Filtros",
                systemImage: catalog.filter.hasActiveFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
            )
        }
    }

    @ViewBuilder
    private var emptyStateView: some View {
        if restaurants.isEmpty {
            ContentUnavailableView {
                Label("Tu diario está vacío", systemImage: "fork.knife")
            } description: {
                Text("Guarda los restaurantes que visitas para recordar qué pedir y si merece la pena repetir.")
            } actions: {
                Button("Añadir primer restaurante") {
                    showingAddSheet = true
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 40)
        } else {
            ContentUnavailableView {
                Label("Sin resultados", systemImage: "magnifyingglass")
            } description: {
                Text("Prueba a cambiar la búsqueda o los filtros activos.")
            } actions: {
                Button("Limpiar filtros") {
                    catalog.filter.searchText = ""
                    catalog.filter.resetFilters()
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 40)
        }
    }

    private func toggleRepeatVerdict(for restaurant: Restaurant) {
        let store = RestaurantStore(modelContext: modelContext)
        do {
            try store.toggleRepeatVerdict(for: restaurant)
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }

    private func deleteRestaurant(_ restaurant: Restaurant) {
        let store = RestaurantStore(modelContext: modelContext)
        do {
            try store.deleteRestaurant(restaurant)
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }

    private func checkSharedInbox() {
        if let pending = SharedInboxStore.consumePending() {
            pendingSharedPlace = pending
        }
    }

    private func openSpotlightRestaurant(id: UUID?) {
        guard let id else { return }
        if let match = restaurants.first(where: { $0.id == id }) {
            randomPick = match
            spotlightRestaurantID = nil
        }
    }

    private func evaluateReviewPrompt(oldCount: Int, newCount: Int) {
        guard newCount > oldCount else { return }
        let totalVisits = restaurants.reduce(0) { $0 + ($1.visits?.count ?? 0) }
        if ReviewPromptManager.shared.shouldRequestReview(
            restaurantCount: newCount,
            visitCount: totalVisits
        ) {
            requestReview()
            ReviewPromptManager.shared.markReviewPrompted()
        }
    }

}

private struct SharedPlaceBox: Identifiable {
    let id = UUID()
    let place: PendingSharedPlace
}
