import MapKit
import PhotosUI
import SwiftData
import SwiftUI

/// Form sheet for creating a new restaurant or editing an existing one.
struct RestaurantFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(UserLocationProvider.self) private var locationProvider
    @Query private var existingRestaurants: [Restaurant]

    let restaurant: Restaurant?
    let sharedPlace: PendingSharedPlace?

    @State private var name: String = ""
    @State private var address: String = ""
    @State private var neighborhood: String = ""
    @State private var latitude: Double?
    @State private var longitude: Double?
    @State private var phoneNumber: String = ""
    @State private var websiteURL: String = ""
    @State private var cuisine: String = CuisinePreset.spanish.rawValue
    @State private var verdict: Verdict = .repeatVisit
    @State private var priceRange: PriceRange = .moderate
    @State private var favoriteDishes: String = ""
    @State private var notes: String = ""
    @State private var lastVisitedAt: Date = .now
    @State private var photoData: Data?

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var decodedImage: Image?
    @State private var showingPlaceSearch = false
    @State private var saveErrorMessage: String?

    @State private var inlineSearchEngine = PlaceSearchEngine()
    @FocusState private var isNameFieldFocused: Bool
    @State private var suppressAutocomplete = false

    private var isEditing: Bool { restaurant != nil }

    private var shouldShowInlineAutocomplete: Bool {
        let trimmedCount = name.trimmingCharacters(in: .whitespacesAndNewlines).count
        guard trimmedCount >= 2, !suppressAutocomplete else { return false }
        return !inlineSearchEngine.suggestions.isEmpty || inlineSearchEngine.isSearching
    }

    private var duplicateMatch: Restaurant? {
        guard !isEditing else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return existingRestaurants.first { existing in
            if existing.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame {
                return true
            }
            if let lat = latitude, let lon = longitude,
               let eLat = existing.latitude, let eLon = existing.longitude {
                return abs(lat - eLat) < 0.0005 && abs(lon - eLon) < 0.0005
            }
            return false
        }
    }

    init(restaurant: Restaurant? = nil, sharedPlace: PendingSharedPlace? = nil) {
        self.restaurant = restaurant
        self.sharedPlace = sharedPlace
        if let restaurant {
            _name = State(initialValue: restaurant.name)
            _address = State(initialValue: restaurant.address)
            _neighborhood = State(initialValue: restaurant.neighborhood)
            _latitude = State(initialValue: restaurant.latitude)
            _longitude = State(initialValue: restaurant.longitude)
            _phoneNumber = State(initialValue: restaurant.phoneNumber)
            _websiteURL = State(initialValue: restaurant.websiteURL)
            _cuisine = State(initialValue: restaurant.cuisine)
            _verdict = State(initialValue: restaurant.verdict)
            _priceRange = State(initialValue: restaurant.priceRange)
            _favoriteDishes = State(initialValue: restaurant.favoriteDishes)
            _notes = State(initialValue: restaurant.notes)
            _lastVisitedAt = State(initialValue: restaurant.lastVisitedAt)
            _photoData = State(initialValue: restaurant.photoData)
        } else if let sharedPlace {
            _name = State(initialValue: sharedPlace.name)
            _websiteURL = State(initialValue: sharedPlace.websiteURL)
            _notes = State(initialValue: sharedPlace.notes)
            _verdict = State(initialValue: .wantToTry)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        showingPlaceSearch = true
                    } label: {
                        Label("Buscar restaurante en Apple Maps", systemImage: "map.fill")
                            .fontWeight(.medium)
                    }

                    TextField("Nombre del restaurante", text: $name)
                        .textContentType(.organizationName)
                        .focused($isNameFieldFocused)

                    if shouldShowInlineAutocomplete {
                        if inlineSearchEngine.isSearching && inlineSearchEngine.suggestions.isEmpty {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Buscando sugerencias…")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }

                        ForEach(Array(inlineSearchEngine.suggestions.prefix(5)), id: \.self) { suggestion in
                            Button {
                                selectInlineSuggestion(suggestion)
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "mappin.and.ellipse")
                                        .foregroundStyle(.secondary)
                                        .padding(.top, 2)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(suggestion.title)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(.primary)

                                        if !suggestion.subtitle.isEmpty {
                                            Text(suggestion.subtitle)
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    TextField("Dirección", text: $address)
                        .textContentType(.fullStreetAddress)

                    TextField("Barrio o zona (opcional)", text: $neighborhood)
                } header: {
                    Text("Lugar")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let duplicateMatch {
                            Label("Ya tienes guardado \"\(duplicateMatch.name)\".", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                        if latitude != nil && longitude != nil {
                            Label("Ubicación guardada en el mapa", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                    }
                }

                Section("¿Qué tal la experiencia?") {
                    VerdictPickerGrid(selection: $verdict)

                    Picker("Precio", selection: $priceRange) {
                        ForEach(PriceRange.allCases) { tier in
                            Text(tier.rawValue).tag(tier)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Tipo de cocina", selection: $cuisine) {
                        ForEach(CuisinePreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset.rawValue)
                        }
                    }

                    DatePicker("Fecha de visita", selection: $lastVisitedAt, displayedComponents: .date)
                }

                Section("Platos y notas") {
                    TextField("Qué pedir / platos favoritos", text: $favoriteDishes, axis: .vertical)
                        .lineLimit(2...4)

                    TextField("Notas (ambiente, reservas, si volverías…)", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section("Contacto (opcional)") {
                    TextField("Teléfono", text: $phoneNumber)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)

                    TextField("Web (https://…)", text: $websiteURL)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Foto") {
                    if let decodedImage {
                        decodedImage
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    }

                    let hasPhoto = photoData != nil
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label(hasPhoto ? "Cambiar foto" : "Añadir foto del plato o local", systemImage: "photo.on.rectangle")
                    }

                    if photoData != nil {
                        Button("Quitar foto", role: .destructive) {
                            photoData = nil
                            selectedPhotoItem = nil
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Editar restaurante" : "Nuevo restaurante")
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
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sheet(isPresented: $showingPlaceSearch) {
                PlaceSearchSheet { result in
                    name = result.name
                    address = result.address
                    neighborhood = result.neighborhood
                    latitude = result.latitude
                    longitude = result.longitude
                    phoneNumber = result.phoneNumber
                    websiteURL = result.websiteURL
                }
            }
            .task(id: selectedPhotoItem) {
                guard let selectedPhotoItem else { return }
                if let rawData = try? await selectedPhotoItem.loadTransferable(type: Data.self) {
                    guard !Task.isCancelled else { return }
                    let compressed = await Task.detached(priority: .userInitiated) {
                        ImageProcessor.compressJPEG(rawData)
                    }.value
                    guard !Task.isCancelled else { return }
                    if let compressed {
                        photoData = compressed
                    }
                }
            }
            .task(id: photoData) {
                decodedImage = ImageProcessor.swiftUIImage(from: photoData)
            }
            .task {
                inlineSearchEngine.updateSearchRegion(around: locationProvider.currentCoordinate)
            }
            .onChange(of: locationProvider.currentCoordinate?.latitude) {
                inlineSearchEngine.updateSearchRegion(around: locationProvider.currentCoordinate)
            }
            .onChange(of: locationProvider.currentCoordinate?.longitude) {
                inlineSearchEngine.updateSearchRegion(around: locationProvider.currentCoordinate)
            }
            .onChange(of: name) { _, newValue in
                if suppressAutocomplete {
                    suppressAutocomplete = false
                    return
                }
                guard !isEditing || isNameFieldFocused else { return }
                if newValue.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 {
                    inlineSearchEngine.query = newValue
                } else {
                    inlineSearchEngine.clearSearch()
                }
            }
            .persistenceErrorAlert($saveErrorMessage)
        }
    }

    private func selectInlineSuggestion(_ completion: MKLocalSearchCompletion) {
        suppressAutocomplete = true
        Task {
            guard let resolved = await inlineSearchEngine.resolvePlace(completion) else {
                suppressAutocomplete = false
                return
            }
            name = resolved.name
            address = resolved.address
            neighborhood = resolved.neighborhood
            latitude = resolved.latitude
            longitude = resolved.longitude
            if !resolved.phoneNumber.isEmpty {
                phoneNumber = resolved.phoneNumber
            }
            if !resolved.websiteURL.isEmpty {
                websiteURL = resolved.websiteURL
            }
            inlineSearchEngine.clearSearch()
            isNameFieldFocused = false
        }
    }

    private func save() {
        let draft = RestaurantDraft(
            name: name,
            address: address,
            neighborhood: neighborhood,
            latitude: latitude,
            longitude: longitude,
            cuisine: cuisine,
            verdict: verdict,
            priceRange: priceRange,
            favoriteDishes: favoriteDishes,
            notes: notes,
            phoneNumber: phoneNumber,
            websiteURL: websiteURL,
            photoData: photoData,
            lastVisitedAt: lastVisitedAt
        )

        let store = RestaurantStore(modelContext: modelContext)
        do {
            try store.saveRestaurant(draft, updating: restaurant)
            dismiss()
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }
}
