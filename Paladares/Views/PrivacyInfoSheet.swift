import SwiftData
import SwiftUI

/// In-app privacy, backup export, and app information sheet required for App Store Guideline 5.1.2.
struct PrivacyInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Restaurant.name) private var restaurants: [Restaurant]

    @State private var exportURL: URL?
    @State private var spotlightEnabled: Bool = SpotlightIndexer.isEnabled
    @State private var rankingEnabled: Bool = RankingService.isParticipationEnabled

    private let privacyPolicyURL = URL(string: "https://github.com/EverFolk-Studio/paladares-ios/blob/main/PrivacyPolicy.md")!

    var body: some View {
        NavigationStack {
            List {
                Section("Privacidad y datos") {
                    Label {
                        Text("Tus restaurantes, notas y fotos se guardan de forma privada en tu dispositivo mediante SwiftData.")
                    } icon: {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(.blue)
                    }

                    Label {
                        Text("Paladares no recopila analítica, no incluye rastreadores ni comparte datos con terceros.")
                    } icon: {
                        Image(systemName: "hand.raised.fill")
                            .foregroundStyle(.green)
                    }

                    Label {
                        Text("La ubicación se usa solo mientras utilizas la app para buscar restaurantes en Apple Maps.")
                    } icon: {
                        Image(systemName: "location.fill")
                            .foregroundStyle(.orange)
                    }

                    Link(destination: privacyPolicyURL) {
                        Label("Leer Política de Privacidad completa", systemImage: "doc.text")
                    }

                    Toggle(isOn: $spotlightEnabled) {
                        Label("Indexar en búsqueda Spotlight", systemImage: "magnifyingglass")
                    }
                    .onChange(of: spotlightEnabled) { _, newValue in
                        SpotlightIndexer.setEnabled(newValue, restaurants: restaurants)
                    }

                    Toggle(isOn: $rankingEnabled) {
                        Label("Clasificación global anónima", systemImage: "trophy")
                    }
                    .onChange(of: rankingEnabled) { _, newValue in
                        RankingService.setParticipationEnabled(newValue)
                    }
                }

                Section("Copia de seguridad") {
                    if let exportURL, !restaurants.isEmpty {
                        ShareLink(item: exportURL) {
                            Label("Exportar restaurantes (JSON)", systemImage: "square.and.arrow.up")
                        }
                    } else {
                        Label("Añade restaurantes para poder exportar", systemImage: "square.and.arrow.up")
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Información legal y versión") {
                    LabeledContent("Aplicación", value: "Paladares")
                    LabeledContent("Desarrollador", value: "EverFolk Studio")
                    LabeledContent(
                        "Versión",
                        value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.1"
                    )
                    if let contactMailURL = URL(string: "mailto:contact@everfolkstudio.es") {
                        Link(destination: contactMailURL) {
                            Label("Contacto (contact@everfolkstudio.es) · DMCA (copyright@everfolkstudio.es)", systemImage: "envelope")
                        }
                    }
                }
            }
            .navigationTitle("Privacidad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .task(id: restaurants.count) {
                exportURL = restaurants.isEmpty ? nil : RestaurantExporter.exportJSON(from: restaurants)
            }
            .onDisappear {
                RestaurantExporter.cleanupBackupFile()
            }
        }
    }
}
