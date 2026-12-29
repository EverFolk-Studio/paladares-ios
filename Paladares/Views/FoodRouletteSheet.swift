import SwiftUI

/// Quick "¿Dónde comemos hoy?" selector that picks a filtered restaurant at random.
struct FoodRouletteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(UserLocationProvider.self) private var locationProvider

    let restaurants: [Restaurant]

    @State private var filter = FoodRouletteFilter()
    @State private var picked: Restaurant?
    @State private var detailRestaurant: Restaurant?

    private let distanceOptions: [Double] = [500, 1_000, 2_000, 5_000, 10_000]

    private var candidates: [Restaurant] {
        filter.candidates(from: restaurants, userCoordinate: locationProvider.currentCoordinate)
    }

    private var hasUserLocation: Bool {
        locationProvider.currentCoordinate != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    filterCard

                    if let picked {
                        resultCard(for: picked)
                        actionButtons
                    } else {
                        ContentUnavailableView {
                            Label("Sin candidatos", systemImage: "dice")
                        } description: {
                            Text("Prueba a ampliar el veredicto, el precio o la distancia.")
                        } actions: {
                            Button("Restablecer filtros") {
                                filter = FoodRouletteFilter()
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.top, 12)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .background(LiquidGlassBackground().ignoresSafeArea())
            .navigationTitle("¿Dónde comemos hoy?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .navigationDestination(item: $detailRestaurant) { restaurant in
                RestaurantDetailView(restaurant: restaurant)
            }
            .onAppear {
                locationProvider.requestPermissionIfNeeded()
                pickIfNeeded()
            }
            .onChange(of: filter) { _, _ in
                pickIfNeeded(forceNew: true)
            }
            .onChange(of: locationProvider.currentCoordinate?.latitude) { _, _ in
                pickIfNeeded(forceNew: false)
            }
            .onChange(of: locationProvider.currentCoordinate?.longitude) { _, _ in
                pickIfNeeded(forceNew: false)
            }
        }
    }

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Filtros rápidos", systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("Veredicto")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Veredicto", selection: $filter.verdict) {
                    ForEach(RouletteVerdictFilter.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }

            Picker("Precio máximo", selection: $filter.maxPrice) {
                Text("Sin límite").tag(PriceRange?.none)
                ForEach(PriceRange.allCases) { tier in
                    Text("Hasta \(tier.rawValue)").tag(PriceRange?.some(tier))
                }
            }
            .pickerStyle(.menu)

            VStack(alignment: .leading, spacing: 4) {
                Picker("Distancia máxima", selection: $filter.maxDistanceMeters) {
                    Text("Sin límite").tag(Double?.none)
                    ForEach(distanceOptions, id: \.self) { meters in
                        Text(DistanceFormatter.string(meters: meters)).tag(Double?.some(meters))
                    }
                }
                .pickerStyle(.menu)
                .disabled(!hasUserLocation)

                if !hasUserLocation {
                    Label("Activa la ubicación para filtrar por distancia.", systemImage: "location.slash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let distance = filter.maxDistanceMeters, distance > 0 {
                    Label("Hasta \(DistanceFormatter.string(meters: distance)) a la redonda", systemImage: "location.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(candidates.count == 1 ? "1 restaurante candidato" : "\(candidates.count) restaurantes candidatos")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassContentCard()
    }

    private func resultCard(for restaurant: Restaurant) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Hoy toca…", systemImage: "dice.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Label(restaurant.verdict.title, systemImage: restaurant.verdict.systemImage)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.22), in: Capsule())
            }

            Text(restaurant.name)
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            let meta = [restaurant.cuisine, restaurant.priceRange.rawValue, restaurant.neighborhood]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            Text(meta)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.88))

            if let coordinate = restaurant.coordinate,
               let distance = locationProvider.formattedDistance(to: coordinate) {
                Label("A \(distance)", systemImage: "location.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }

            if !restaurant.favoriteDishes.isEmpty {
                Label(restaurant.favoriteDishes, systemImage: "star.fill")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(2)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: restaurant.verdict.walletGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: shape
        )
        .overlay(shape.stroke(Color.white.opacity(0.24), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.22), radius: 10, x: 0, y: 5)
        .accessibilityElement(children: .combine)
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button {
                pickIfNeeded(forceNew: true)
            } label: {
                Label("Probar otro", systemImage: "dice")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .disabled(candidates.count <= 1)

            Button {
                detailRestaurant = picked
            } label: {
                Label("Abrir ficha", systemImage: "arrow.up.right.square")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .disabled(picked == nil)
        }
    }

    private func pickIfNeeded(forceNew: Bool = false) {
        let pool = candidates
        guard !pool.isEmpty else {
            picked = nil
            return
        }

        if !forceNew, let picked, pool.contains(where: { $0.id == picked.id }) {
            return
        }

        if forceNew, pool.count > 1, let currentID = picked?.id {
            let others = pool.filter { $0.id != currentID }
            picked = others.randomElement() ?? pool.randomElement()
        } else {
            picked = pool.randomElement()
        }
    }
}
