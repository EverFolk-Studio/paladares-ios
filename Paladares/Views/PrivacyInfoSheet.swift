import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// In-app privacy, backup export/import, and app information sheet required for App Store Guideline 5.1.2.
struct PrivacyInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(UserLocationProvider.self) private var locationProvider
    @Query(sort: \Restaurant.name) private var restaurants: [Restaurant]

    @State private var exportURL: URL?
    @State private var spotlightEnabled: Bool = SpotlightIndexer.isEnabled
    @State private var rankingEnabled: Bool = RankingService.isParticipationEnabled
    @State private var reminderEnabled: Bool = ReminderService.isEnabled
    @State private var proximityEnabled: Bool = ProximityReminderService.isEnabled
    @State private var showingImporter = false
    @State private var showingDeleteAllDataConfirmation = false
    @State private var showingProximityPermissionAlert = false
    @State private var importAlertMessage: String?
    @State private var tipJar = TipJarStore.shared
    @State private var copiedSupportEmail = false

    private let privacyPolicyURL = URL(string: "https://github.com/EverFolk-Studio/paladares-ios/blob/main/PrivacyPolicy.md")!
    private let termsOfServiceURL = URL(string: "https://github.com/EverFolk-Studio/paladares-ios/blob/main/TermsOfService.md")!

    var body: some View {
        NavigationStack {
            List {
                privacySection
                backupSection
                tipJarSection
                legalSection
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
            .task {
                if tipJar.products.isEmpty && !tipJar.isLoading {
                    await tipJar.loadProducts()
                }
            }
            .onDisappear {
                RestaurantExporter.cleanupBackupFile()
            }
            .confirmationDialog(
                "¿Borrar todos tus datos locales?",
                isPresented: $showingDeleteAllDataConfirmation,
                titleVisibility: .visible
            ) {
                Button("Borrar todo", role: .destructive) {
                    deleteAllLocalData()
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se eliminarán todos tus restaurantes, visitas y copias de seguridad exportadas de este dispositivo, y se desactivarán los avisos por geovalla. Esta acción no se puede deshacer.")
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            .alert("Copia de seguridad", isPresented: Binding(
                get: { importAlertMessage != nil },
                set: { if !$0 { importAlertMessage = nil } }
            )) {
                Button("Aceptar", role: .cancel) { importAlertMessage = nil }
            } message: {
                Text(importAlertMessage ?? "")
            }
        }
    }

    private var privacySection: some View {
        Section {
            privacyInfoRow(
                icon: "lock.shield.fill",
                color: .blue,
                text: "Tus restaurantes, notas y fotos se guardan de forma privada en tu dispositivo mediante SwiftData."
            )
            privacyInfoRow(
                icon: "hand.raised.fill",
                color: .green,
                text: "Paladares no recopila analítica, no incluye rastreadores ni comparte datos con terceros."
            )
            privacyInfoRow(
                icon: "location.fill",
                color: .orange,
                text: "La ubicación se usa para mostrar restaurantes cercanos en el mapa y, si lo activas, para avisarte al pasar cerca de un «Por probar». Es opcional y 100% local: nunca sale de tu dispositivo."
            )
            privacyInfoRow(
                icon: "server.rack",
                color: .teal,
                text: "Retención y subprocesadores: Apple iCloud/MapKit/StoreKit, Cloudflare Workers/D1 para ranking anónimo opcional y Google/GitHub solo si inicias sesión. Tus datos se conservan únicamente mientras los mantengas guardados o hasta que los borres."
            )

            Link(destination: privacyPolicyURL) {
                Label("Leer Política de Privacidad completa", systemImage: "doc.text")
            }

            Link(destination: termsOfServiceURL) {
                Label("Leer Términos de Uso", systemImage: "doc.plaintext")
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

            Toggle(isOn: $reminderEnabled) {
                Label("Recordatorio semanal (Por probar)", systemImage: "bell.badge")
            }
            .onChange(of: reminderEnabled) { _, newValue in
                Task {
                    let finalState = await ReminderService.setEnabled(newValue, restaurants: restaurants)
                    if finalState != newValue {
                        reminderEnabled = finalState
                    }
                }
            }

            Toggle(isOn: $proximityEnabled) {
                Label("Avisarme al pasar cerca de un «Por probar»", systemImage: "mappin.and.ellipse")
            }
            .onChange(of: proximityEnabled) { _, newValue in
                Task {
                    if newValue {
                        locationProvider.requestPermissionIfNeeded()
                    }
                    let finalState = await ProximityReminderService.shared.setEnabled(
                        newValue,
                        restaurants: restaurants,
                        around: locationProvider.currentCoordinate
                    )
                    if finalState != newValue {
                        proximityEnabled = finalState
                        if newValue && !finalState {
                            showingProximityPermissionAlert = true
                        }
                    }
                }
            }
            .alert("Permiso denegado", isPresented: $showingProximityPermissionAlert) {
                Button("Abrir Ajustes") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Para avisarte al pasar cerca de un «Por probar» necesitas permitir el acceso a la ubicación y a las notificaciones de Paladares en Ajustes.")
            }
        } header: {
            Text("Privacidad y datos")
        } footer: {
            Text("El aviso al pasar cerca de un «Por probar» es opcional y 100% local: usa geovallas de ~350 m en tu iPhone (máximo 20 restaurantes cercanos) y como mucho un aviso cada 24 h por restaurante. Puedes desactivarlo cuando quieras.")
        }
    }

    private func privacyInfoRow(icon: String, color: Color, text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(color)
        }
    }

    private var backupSection: some View {
        Section {
            if let exportURL, !restaurants.isEmpty {
                ShareLink(item: exportURL) {
                    Label("Exportar restaurantes (JSON)", systemImage: "square.and.arrow.up")
                }
            } else {
                Label("Añade restaurantes para poder exportar", systemImage: "square.and.arrow.up")
                    .foregroundStyle(.secondary)
            }

            Button {
                showingImporter = true
            } label: {
                Label("Importar copia de seguridad (JSON)", systemImage: "square.and.arrow.down")
            }

            Button(role: .destructive) {
                showingDeleteAllDataConfirmation = true
            } label: {
                Label("Borrar todos mis datos locales", systemImage: "trash")
            }
        } header: {
            Text("Copia de seguridad")
        } footer: {
            Text("El borrado elimina de este dispositivo todos tus restaurantes, visitas, copias exportadas e indexación, y desactiva las geovallas locales. No afecta a otros dispositivos sincronizados con iCloud.")
        }
    }

    private var feedbackMailURL: URL? {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "24"
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let subject = "Paladares v\(version) (\(build)) · iOS \(osVersion)"
        let body = "Cuéntanos tu sugerencia o el problema encontrado:\n\n---\nApp: Paladares v\(version) (\(build))\nSistema: \(osVersion)\n"
        var components = URLComponents(string: "mailto:contact@everfolkstudio.es")
        components?.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        return components?.url
    }

    private var legalSection: some View {
        Section("Información legal y soporte") {
            LabeledContent("Aplicación", value: "Paladares")
            LabeledContent("Desarrollador", value: "EverFolk Studio")
            LabeledContent(
                "Versión",
                value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
            )
            if let feedbackMailURL {
                Link(destination: feedbackMailURL) {
                    Label("Enviar sugerencia o reportar error", systemImage: "bubble.left.and.exclamationmark.bubble.right")
                }
            }
            Button {
                UIPasteboard.general.string = "contact@everfolkstudio.es"
                copiedSupportEmail = true
            } label: {
                Label(
                    copiedSupportEmail ? "Correo copiado (contact@everfolkstudio.es)" : "Copiar correo de soporte",
                    systemImage: copiedSupportEmail ? "checkmark.circle.fill" : "doc.on.doc"
                )
            }
            if let contactMailURL = URL(string: "mailto:copyright@everfolkstudio.es") {
                Link(destination: contactMailURL) {
                    Label("Canal DMCA (copyright@everfolkstudio.es)", systemImage: "envelope")
                }
            }
        }
    }

    @ViewBuilder
    private var tipJarSection: some View {
        Section {
            Text("Paladares es gratis y sin anuncios. Si te resulta útil, puedes invitar al estudio a un café o unas tapas.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if tipJar.isLoading && tipJar.products.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Cargando opciones de propina…")
                        .foregroundStyle(.secondary)
                }
            } else if tipJar.products.isEmpty {
                ForEach(TipJarStore.tiers) { tier in
                    HStack(spacing: 12) {
                        Image(systemName: tier.icon)
                            .foregroundStyle(.orange)
                            .frame(width: 24)
                        Text(tier.title)
                        Spacer()
                        Text(tier.fallbackPriceText)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }

                Button {
                    Task { await tipJar.loadProducts() }
                } label: {
                    Label("Reintentar cargar propinas", systemImage: "arrow.clockwise")
                }
                .disabled(tipJar.isLoading)
            } else {
                ForEach(tipJar.products, id: \.id) { product in
                    let tier = TipJarStore.tier(for: product.id)
                    Button {
                        Task { await tipJar.purchase(product) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: tier?.icon ?? "heart.fill")
                                .foregroundStyle(.orange)
                                .frame(width: 24)
                            Text(tier?.title ?? product.displayName)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(product.displayPrice)
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                        }
                    }
                    .disabled(tipJar.isPurchasing)
                }
            }

            if tipJar.isPurchasing {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Procesando propina…")
                        .foregroundStyle(.secondary)
                }
            }

            if let thankYouMessage = tipJar.thankYouMessage {
                Label {
                    Text(thankYouMessage)
                } icon: {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.pink)
                }
                .font(.subheadline)
                .foregroundStyle(.primary)
            }

            if let errorMessage = tipJar.errorMessage {
                Label {
                    Text(errorMessage)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        } header: {
            Text("Apoya a Paladares")
        } footer: {
            Text("Compras consumibles de pago único, sin renovación automática ni costes ocultos. Los reembolsos se gestionan a través de Apple (reportaproblem.apple.com).")
        }
    }

    @MainActor
    private func deleteAllLocalData() {
        do {
            let visits = try modelContext.fetch(FetchDescriptor<VisitLog>())
            for visit in visits {
                modelContext.delete(visit)
            }
            let allRestaurants = try modelContext.fetch(FetchDescriptor<Restaurant>())
            for restaurant in allRestaurants {
                modelContext.delete(restaurant)
            }
            try modelContext.save()
        } catch {
            importAlertMessage = "No se pudieron borrar todos los datos locales. Inténtalo de nuevo."
        }

        RestaurantExporter.cleanupExportedFiles()
        exportURL = nil
        SpotlightIndexer.removeAll()
        RankingService.resetAnonymousVoterToken()
        SharedInboxStore.clearAll()
        RestaurantStore.syncWidgetSnapshot(from: modelContext)

        spotlightEnabled = SpotlightIndexer.isEnabled
        rankingEnabled = false
        reminderEnabled = false
        proximityEnabled = false

        Task { @MainActor in
            _ = await ReminderService.setEnabled(false, restaurants: [])
            _ = await ProximityReminderService.shared.setEnabled(false, restaurants: [])
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            guard let url = urls.first else { return }
            let store = RestaurantStore(modelContext: modelContext)
            do {
                let count = try RestaurantExporter.importJSON(from: url, into: store, existing: restaurants)
                importAlertMessage = count == 0
                    ? "No se encontraron restaurantes nuevos que importar."
                    : "Se han importado \(count) restaurante(s) correctamente."
            } catch {
                importAlertMessage = error.localizedDescription
            }
        case let .failure(error):
            importAlertMessage = error.localizedDescription
        }
    }
}
