import StoreKit
import SwiftUI

/// Dedicated sheet for voluntary Tip Jar contributions using StoreKit 2.
struct TipJarSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var tipJar = TipJarStore.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Paladares es gratis y sin anuncios", systemImage: "cup.and.saucer.fill")
                            .font(.headline)
                            .foregroundStyle(.orange)

                        Text("Si te resulta útil para recordar tus restaurantes favoritos, puedes apoyar el desarrollo continuo con una propina voluntaria.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section {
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
                    Text("Elige un detalle")
                } footer: {
                    Text("Compras consumibles de pago único, sin renovación automática ni costes ocultos. Los reembolsos se gestionan a través de Apple (reportaproblem.apple.com).")
                }
            }
            .navigationTitle("Apoya a Paladares")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .task {
                if tipJar.products.isEmpty && !tipJar.isLoading {
                    await tipJar.loadProducts()
                }
            }
        }
    }
}
