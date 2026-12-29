import AuthenticationServices
import SwiftUI

/// Optional account sign-in sheet featuring official Apple, Google, and GitHub buttons.
struct AccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AuthSessionStore.self) private var authStore

    @State private var showingDeleteConfirmation = false
    @State private var acceptedTerms = false

    private let termsOfServiceURL = URL(string: "https://github.com/EverFolk-Studio/paladares-ios/blob/main/TermsOfService.md")!
    private let privacyPolicyURL = URL(string: "https://github.com/EverFolk-Studio/paladares-ios/blob/main/PrivacyPolicy.md")!

    var body: some View {
        NavigationStack {
            List {
                if let session = authStore.session {
                    signedInSection(session)
                    accountActionsSection
                } else {
                    introSection
                    consentSection
                    providersSection
                }

                if let errorMessage = authStore.errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Cuenta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .confirmationDialog(
                "¿Eliminar tu cuenta local?",
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Eliminar cuenta", role: .destructive) {
                    authStore.deleteAccount()
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se cerrará tu sesión y se eliminarán tus credenciales de inicio de sesión. Tus restaurantes guardados en el dispositivo e iCloud no se borrarán.")
            }
        }
    }

    private var introSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("Inicio de sesión opcional")
                    .font(.headline)
                Text("Puedes usar Paladares sin crear cuenta. Tus restaurantes y visitas se guardan igualmente en tu dispositivo e iCloud.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private var consentSection: some View {
        Section {
            Toggle(isOn: $acceptedTerms) {
                Text("He leído y acepto los Términos de Uso y la Política de Privacidad (uso para mayores de 13 años o con consentimiento parental).")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityLabel("Acepto los Términos de Uso y la Política de Privacidad. Uso para mayores de 13 años o con consentimiento parental.")

            VStack(alignment: .leading, spacing: 8) {
                Link(destination: termsOfServiceURL) {
                    Label("Leer Términos de Uso", systemImage: "doc.text")
                }
                Link(destination: privacyPolicyURL) {
                    Label("Leer Política de Privacidad", systemImage: "hand.raised")
                }
            }
            .font(.footnote)

            if !acceptedTerms {
                Label(
                    "Debes aceptar los Términos de Uso y la Política de Privacidad para iniciar sesión.",
                    systemImage: "info.circle"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Términos y privacidad")
        }
    }

    private var providersSection: some View {
        Section {
            VStack(spacing: 12) {
                SignInWithAppleButton(.continue) { request in
                    request.requestedScopes = [.fullName, .email]
                } onCompletion: { result in
                    guard acceptedTerms else { return }
                    authStore.recordConsent()
                    authStore.handleAppleSignIn(result)
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .disabled(!acceptedTerms || authStore.isAuthenticating)
                .opacity(!acceptedTerms || authStore.isAuthenticating ? 0.55 : 1)
                .accessibilityHint(
                    acceptedTerms
                        ? "Inicia sesión con tu cuenta de Apple."
                        : "Acepta primero los Términos de Uso y la Política de Privacidad."
                )

                Button {
                    guard acceptedTerms else { return }
                    authStore.recordConsent()
                    Task { await authStore.signInWithGoogle() }
                } label: {
                    HStack(spacing: 10) {
                        GoogleGMark()
                            .frame(width: 20, height: 20)
                            .accessibilityHidden(true)
                        Text("Continuar con Google")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.12))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color(white: 0.82), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(!acceptedTerms || authStore.isAuthenticating)
                .opacity(!acceptedTerms || authStore.isAuthenticating ? 0.55 : 1)
                .accessibilityHint(
                    acceptedTerms
                        ? "Inicia sesión con tu cuenta de Google."
                        : "Acepta primero los Términos de Uso y la Política de Privacidad."
                )

                Button {
                    guard acceptedTerms else { return }
                    authStore.recordConsent()
                    Task { await authStore.signInWithGitHub() }
                } label: {
                    HStack(spacing: 10) {
                        GitHubOctocatMark()
                            .frame(width: 20, height: 20)
                            .accessibilityHidden(true)
                        Text("Continuar con GitHub")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Color(red: 0.14, green: 0.16, blue: 0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!acceptedTerms || authStore.isAuthenticating)
                .opacity(!acceptedTerms || authStore.isAuthenticating ? 0.55 : 1)
                .accessibilityHint(
                    acceptedTerms
                        ? "Inicia sesión con tu cuenta de GitHub."
                        : "Acepta primero los Términos de Uso y la Política de Privacidad."
                )
            }
            .padding(.vertical, 6)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        } header: {
            Text("Continuar con")
        }
    }

    private func signedInSection(_ session: AuthUserSession) -> some View {
        Section("Sesión activa") {
            LabeledContent("Proveedor", value: session.provider.displayName)
            LabeledContent("Nombre", value: session.displayName)
            if let email = session.email, !email.isEmpty {
                LabeledContent("Correo", value: email)
            }
            if let consentDate = authStore.consentAcceptedAt {
                LabeledContent(
                    "Términos aceptados",
                    value: consentDate.formatted(date: .abbreviated, time: .shortened)
                )
            }
        }
    }

    private var accountActionsSection: some View {
        Section {
            Button("Cerrar sesión") {
                authStore.signOut()
            }

            Button("Eliminar cuenta", role: .destructive) {
                showingDeleteConfirmation = true
            }
        }
    }
}

/// Official 4-color Google "G" mark rendered with crisp vector geometry.
private struct GoogleGMark: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let center = CGPoint(x: w / 2, y: h / 2)
            let radius = min(w, h) * 0.42
            let strokeWidth = min(w, h) * 0.18

            let arcs: [(Angle, Angle, Color)] = [
                (.degrees(-45), .degrees(45), Color(red: 0.26, green: 0.52, blue: 0.96)),   // Blue
                (.degrees(45), .degrees(145), Color(red: 0.20, green: 0.66, blue: 0.33)),   // Green
                (.degrees(145), .degrees(215), Color(red: 0.98, green: 0.74, blue: 0.02)),  // Yellow
                (.degrees(215), .degrees(315), Color(red: 0.92, green: 0.26, blue: 0.21))   // Red
            ]

            for (start, end, color) in arcs {
                var path = Path()
                path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .butt))
            }

            var bar = Path()
            bar.move(to: CGPoint(x: center.x, y: center.y))
            bar.addLine(to: CGPoint(x: center.x + radius + strokeWidth * 0.35, y: center.y))
            context.stroke(bar, with: .color(Color(red: 0.26, green: 0.52, blue: 0.96)), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .butt))
        }
    }
}

/// Official GitHub Octocat mark rendered in crisp vector geometry.
private struct GitHubOctocatMark: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height) / 24.0
            var path = Path()
            // Scaled 24x24 GitHub Octocat silhouette
            path.move(to: CGPoint(x: 12 * s, y: 1.5 * s))
            path.addCurve(
                to: CGPoint(x: 1.5 * s, y: 12 * s),
                control1: CGPoint(x: 6.2 * s, y: 1.5 * s),
                control2: CGPoint(x: 1.5 * s, y: 6.2 * s)
            )
            path.addCurve(
                to: CGPoint(x: 8.7 * s, y: 21.9 * s),
                control1: CGPoint(x: 1.5 * s, y: 16.6 * s),
                control2: CGPoint(x: 4.5 * s, y: 20.5 * s)
            )
            path.addCurve(
                to: CGPoint(x: 9.4 * s, y: 21.3 * s),
                control1: CGPoint(x: 9.2 * s, y: 22.0 * s),
                control2: CGPoint(x: 9.4 * s, y: 21.7 * s)
            )
            path.addLine(to: CGPoint(x: 9.4 * s, y: 19.3 * s))
            path.addCurve(
                to: CGPoint(x: 6.0 * s, y: 17.8 * s),
                control1: CGPoint(x: 6.5 * s, y: 19.9 * s),
                control2: CGPoint(x: 6.0 * s, y: 17.8 * s)
            )
            path.addCurve(
                to: CGPoint(x: 4.9 * s, y: 16.3 * s),
                control1: CGPoint(x: 5.6 * s, y: 16.8 * s),
                control2: CGPoint(x: 4.9 * s, y: 16.5 * s)
            )
            path.addCurve(
                to: CGPoint(x: 5.0 * s, y: 16.0 * s),
                control1: CGPoint(x: 4.1 * s, y: 15.8 * s),
                control2: CGPoint(x: 5.0 * s, y: 16.0 * s)
            )
            path.addCurve(
                to: CGPoint(x: 6.6 * s, y: 17.1 * s),
                control1: CGPoint(x: 6.0 * s, y: 16.1 * s),
                control2: CGPoint(x: 6.6 * s, y: 17.1 * s)
            )
            path.addCurve(
                to: CGPoint(x: 9.4 * s, y: 17.5 * s),
                control1: CGPoint(x: 7.5 * s, y: 18.7 * s),
                control2: CGPoint(x: 9.0 * s, y: 18.2 * s)
            )
            path.addCurve(
                to: CGPoint(x: 10.1 * s, y: 16.1 * s),
                control1: CGPoint(x: 9.5 * s, y: 16.8 * s),
                control2: CGPoint(x: 9.8 * s, y: 16.4 * s)
            )
            path.addCurve(
                to: CGPoint(x: 5.5 * s, y: 11.1 * s),
                control1: CGPoint(x: 7.8 * s, y: 15.8 * s),
                control2: CGPoint(x: 5.5 * s, y: 14.9 * s)
            )
            path.addCurve(
                to: CGPoint(x: 6.6 * s, y: 8.1 * s),
                control1: CGPoint(x: 5.5 * s, y: 10.0 * s),
                control2: CGPoint(x: 5.9 * s, y: 9.0 * s)
            )
            path.addCurve(
                to: CGPoint(x: 6.7 * s, y: 5.1 * s),
                control1: CGPoint(x: 6.5 * s, y: 7.8 * s),
                control2: CGPoint(x: 6.1 * s, y: 6.7 * s)
            )
            path.addCurve(
                to: CGPoint(x: 9.6 * s, y: 6.2 * s),
                control1: CGPoint(x: 6.7 * s, y: 5.1 * s),
                control2: CGPoint(x: 7.6 * s, y: 4.8 * s)
            )
            path.addCurve(
                to: CGPoint(x: 14.4 * s, y: 6.2 * s),
                control1: CGPoint(x: 11.1 * s, y: 5.8 * s),
                control2: CGPoint(x: 12.9 * s, y: 5.8 * s)
            )
            path.addCurve(
                to: CGPoint(x: 17.3 * s, y: 5.1 * s),
                control1: CGPoint(x: 16.4 * s, y: 4.8 * s),
                control2: CGPoint(x: 17.3 * s, y: 5.1 * s)
            )
            path.addCurve(
                to: CGPoint(x: 17.4 * s, y: 8.1 * s),
                control1: CGPoint(x: 17.9 * s, y: 6.7 * s),
                control2: CGPoint(x: 17.5 * s, y: 7.8 * s)
            )
            path.addCurve(
                to: CGPoint(x: 18.5 * s, y: 11.1 * s),
                control1: CGPoint(x: 18.1 * s, y: 9.0 * s),
                control2: CGPoint(x: 18.5 * s, y: 10.0 * s)
            )
            path.addCurve(
                to: CGPoint(x: 13.9 * s, y: 16.1 * s),
                control1: CGPoint(x: 18.5 * s, y: 14.9 * s),
                control2: CGPoint(x: 16.2 * s, y: 15.8 * s)
            )
            path.addCurve(
                to: CGPoint(x: 14.6 * s, y: 18.0 * s),
                control1: CGPoint(x: 14.3 * s, y: 16.5 * s),
                control2: CGPoint(x: 14.6 * s, y: 17.2 * s)
            )
            path.addLine(to: CGPoint(x: 14.6 * s, y: 21.3 * s))
            path.addCurve(
                to: CGPoint(x: 15.3 * s, y: 21.9 * s),
                control1: CGPoint(x: 14.6 * s, y: 21.7 * s),
                control2: CGPoint(x: 14.8 * s, y: 22.0 * s)
            )
            path.addCurve(
                to: CGPoint(x: 22.5 * s, y: 12 * s),
                control1: CGPoint(x: 19.5 * s, y: 20.5 * s),
                control2: CGPoint(x: 22.5 * s, y: 16.6 * s)
            )
            path.addCurve(
                to: CGPoint(x: 12 * s, y: 1.5 * s),
                control1: CGPoint(x: 22.5 * s, y: 6.2 * s),
                control2: CGPoint(x: 17.8 * s, y: 1.5 * s)
            )
            path.closeSubpath()
            context.fill(path, with: .color(.white))
        }
    }
}
