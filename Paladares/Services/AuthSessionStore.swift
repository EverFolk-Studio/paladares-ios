import AuthenticationServices
import CryptoKit
import Foundation
import Observation
import OSLog
import Security

private let authLogger = Logger(subsystem: "es.everfolkstudio.paladares", category: "Auth")

enum AuthProvider: String, Codable, Sendable {
    case apple
    case google
    case github

    var displayName: String {
        switch self {
        case .apple: "Apple"
        case .google: "Google"
        case .github: "GitHub"
        }
    }
}

struct AuthUserSession: Codable, Sendable, Equatable {
    static let defaultTTL: TimeInterval = 30 * 24 * 60 * 60

    let provider: AuthProvider
    let userID: String
    let displayName: String
    let email: String?
    let expiresAt: Date

    enum CodingKeys: String, CodingKey {
        case provider
        case userID
        case displayName
        case email
        case expiresAt
    }

    init(
        provider: AuthProvider,
        userID: String,
        displayName: String,
        email: String?,
        expiresAt: Date = Date.now.addingTimeInterval(Self.defaultTTL)
    ) {
        self.provider = provider
        self.userID = userID
        self.displayName = displayName
        self.email = email
        self.expiresAt = expiresAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.provider = try container.decode(AuthProvider.self, forKey: .provider)
        self.userID = try container.decode(String.self, forKey: .userID)
        self.displayName = try container.decode(String.self, forKey: .displayName)
        self.email = try container.decodeIfPresent(String.self, forKey: .email)
        self.expiresAt = try container.decodeIfPresent(Date.self, forKey: .expiresAt)
            ?? Date.now.addingTimeInterval(Self.defaultTTL)
    }

    var isExpired: Bool {
        Date.now >= expiresAt
    }
}

struct OAuthConfiguration: Sendable {
    let googleClientID: String?
    let googleReversedClientID: String?
    let githubClientID: String?
    let githubTokenExchangeURL: URL?

    static func fromBundle(_ bundle: Bundle = .main) -> OAuthConfiguration {
        let info = bundle.infoDictionary ?? [:]
        let clean: (String) -> String? = { key in
            guard let raw = info[key] as? String else { return nil }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("$(") else { return nil }
            return trimmed
        }

        let exchangeURL: URL? = clean("GITHUB_TOKEN_EXCHANGE_URL").flatMap { raw in
            guard let url = URL(string: raw), url.scheme?.lowercased() == "https", url.host != nil else {
                return nil
            }
            return url
        }

        return OAuthConfiguration(
            googleClientID: clean("GOOGLE_IOS_CLIENT_ID"),
            googleReversedClientID: clean("GOOGLE_REVERSED_CLIENT_ID"),
            githubClientID: clean("GITHUB_CLIENT_ID"),
            githubTokenExchangeURL: exchangeURL
        )
    }

    var isGoogleConfigured: Bool {
        googleClientID != nil && googleReversedClientID != nil
    }

    var isGitHubConfigured: Bool {
        githubClientID != nil && githubTokenExchangeURL != nil
    }
}

enum AuthPKCE {
    static func randomURLSafeString(byteCount: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URLEncoded(Data(bytes))
    }

    static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URLEncoded(Data(digest))
    }

    private static func base64URLEncoded(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Adapter seam for PKCE-based OAuth providers (Google, GitHub, or test mocks).
protocol OAuthProviderAdapter: Sendable {
    var provider: AuthProvider { get }
    var callbackScheme: String { get }
    var redirectURI: String { get }
    var failureMessage: String { get }
    func authorizationURL(challenge: String, state: String) -> URL?
    func exchangeCode(_ code: String, verifier: String) async throws -> AuthUserSession
}

struct GoogleOAuthAdapter: OAuthProviderAdapter {
    let clientID: String
    let callbackScheme: String
    var provider: AuthProvider { .google }
    var redirectURI: String { "\(callbackScheme):/oauthredirect" }
    var failureMessage: String { "No se pudo iniciar sesión con Google." }

    func authorizationURL(challenge: String, state: String) -> URL? {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid profile email"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state)
        ]
        return components.url
    }

    func exchangeCode(_ code: String, verifier: String) async throws -> AuthUserSession {
        try await AuthSessionStore.exchangeGoogleCode(
            code,
            verifier: verifier,
            clientID: clientID,
            redirectURI: redirectURI
        )
    }
}

struct GitHubOAuthAdapter: OAuthProviderAdapter {
    let clientID: String
    let exchangeURL: URL
    var provider: AuthProvider { .github }
    var callbackScheme: String { "paladares" }
    var redirectURI: String { "\(callbackScheme)://oauth/github" }
    var failureMessage: String { "No se pudo iniciar sesión con GitHub." }

    func authorizationURL(challenge: String, state: String) -> URL? {
        var components = URLComponents(string: "https://github.com/login/oauth/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: "read:user user:email"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        return components.url
    }

    func exchangeCode(_ code: String, verifier: String) async throws -> AuthUserSession {
        try await AuthSessionStore.exchangeGitHubCode(
            code,
            verifier: verifier,
            redirectURI: redirectURI,
            exchangeURL: exchangeURL
        )
    }
}

/// Optional OAuth session manager (Apple, Google, GitHub) backed by Keychain.
@MainActor
@Observable
final class AuthSessionStore: NSObject, ASWebAuthenticationPresentationContextProviding {
    private(set) var session: AuthUserSession?
    private(set) var isAuthenticating = false
    var errorMessage: String?

    /// Timestamp of the user's explicit acceptance of the Terms of Service and Privacy Policy.
    private(set) var consentAcceptedAt: Date?
    var hasAcceptedConsent: Bool { consentAcceptedAt != nil }

    static let consentAcceptedAtKey = "paladares.auth.consentAcceptedAt"

    let configuration: OAuthConfiguration
    private let defaults: UserDefaults
    private let keychainService = "es.everfolkstudio.paladares.auth"
    private let keychainAccount = "currentSession"
    private var activeWebSession: ASWebAuthenticationSession?

    init(configuration: OAuthConfiguration = .fromBundle(), defaults: UserDefaults = .standard) {
        self.configuration = configuration
        self.defaults = defaults
        self.consentAcceptedAt = defaults.object(forKey: Self.consentAcceptedAtKey) as? Date
        super.init()
        self.session = loadSessionFromKeychain()
    }

    /// Records explicit consent to the Terms of Service and Privacy Policy with a timestamp.
    func recordConsent(acceptedAt: Date = .now) {
        consentAcceptedAt = acceptedAt
        defaults.set(acceptedAt, forKey: Self.consentAcceptedAtKey)
    }

    func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        errorMessage = nil
        switch result {
        case let .success(authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                errorMessage = "No se pudieron leer las credenciales de Apple."
                return
            }
            let fullName = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let resolvedName = fullName.isEmpty ? (session?.displayName ?? "Usuario de Apple") : fullName
            let resolvedEmail = credential.email ?? session?.email
            let newSession = AuthUserSession(
                provider: .apple,
                userID: credential.user,
                displayName: resolvedName,
                email: resolvedEmail
            )
            persistSession(newSession)

        case let .failure(error):
            if (error as? ASAuthorizationError)?.code == .canceled {
                return
            }
            authLogger.error("Apple Sign-In failed: \(error.localizedDescription, privacy: .public)")
            errorMessage = "No se pudo completar el inicio de sesión con Apple."
        }
    }

    func signInWithGoogle() async {
        guard let clientID = configuration.googleClientID,
              let reversedScheme = configuration.googleReversedClientID else {
            errorMessage = "Falta configurar GOOGLE_IOS_CLIENT_ID y GOOGLE_REVERSED_CLIENT_ID en Local.xcconfig."
            return
        }
        await signIn(using: GoogleOAuthAdapter(clientID: clientID, callbackScheme: reversedScheme))
    }

    func signInWithGitHub() async {
        guard let clientID = configuration.githubClientID,
              let exchangeURL = configuration.githubTokenExchangeURL else {
            errorMessage = "Falta configurar GITHUB_CLIENT_ID y GITHUB_TOKEN_EXCHANGE_URL en Local.xcconfig."
            return
        }
        await signIn(using: GitHubOAuthAdapter(clientID: clientID, exchangeURL: exchangeURL))
    }

    /// Runs the shared PKCE OAuth flow through any `OAuthProviderAdapter` (including mock adapters in tests).
    func signIn(
        using adapter: any OAuthProviderAdapter,
        webAuthRunner: ((URL, String) async throws -> URL)? = nil
    ) async {
        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        let verifier = AuthPKCE.randomURLSafeString()
        let challenge = AuthPKCE.codeChallenge(for: verifier)
        let state = AuthPKCE.randomURLSafeString(byteCount: 16)

        guard let authURL = adapter.authorizationURL(challenge: challenge, state: state) else { return }

        do {
            let callbackURL: URL
            if let webAuthRunner {
                callbackURL = try await webAuthRunner(authURL, adapter.callbackScheme)
            } else {
                callbackURL = try await startWebAuthSession(url: authURL, callbackScheme: adapter.callbackScheme)
            }
            let code = try extractVerifiedCode(from: callbackURL, expectedState: state)
            let userSession = try await adapter.exchangeCode(code, verifier: verifier)
            persistSession(userSession)
        } catch is CancellationError {
            return
        } catch {
            if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                return
            }
            authLogger.error("\(adapter.provider.displayName, privacy: .public) OAuth failed: \(error.localizedDescription, privacy: .public)")
            errorMessage = adapter.failureMessage
        }
    }

    func signOut() {
        deleteSessionFromKeychain()
        session = nil
        errorMessage = nil
    }

    func deleteAccount() {
        deleteSessionFromKeychain()
        session = nil
        consentAcceptedAt = nil
        defaults.removeObject(forKey: Self.consentAcceptedAtKey)
        errorMessage = nil
    }

    // MARK: - ASWebAuthenticationPresentationContextProviding

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        ASPresentationAnchor()
    }

    // MARK: - OAuth Helpers

    private func startWebAuthSession(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let webSession = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { callbackURL, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else {
                    continuation.resume(throwing: URLError(.badServerResponse))
                }
            }
            webSession.presentationContextProvider = self
            webSession.prefersEphemeralWebBrowserSession = false
            self.activeWebSession = webSession
            if !webSession.start() {
                continuation.resume(throwing: URLError(.cannotOpenFile))
            }
        }
    }

    private func extractVerifiedCode(from callbackURL: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let returnedState = items.first(where: { $0.name == "state" })?.value
        guard returnedState == expectedState,
              let code = items.first(where: { $0.name == "code" })?.value,
              !code.isEmpty else {
            throw URLError(.userAuthenticationRequired)
        }
        return code
    }

    static func exchangeGoogleCode(
        _ code: String,
        verifier: String,
        clientID: String,
        redirectURI: String
    ) async throws -> AuthUserSession {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "code_verifier", value: verifier),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "grant_type", value: "authorization_code")
        ]
        request.httpBody = form.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        struct TokenResponse: Decodable {
            let access_token: String
        }
        let token = try JSONDecoder().decode(TokenResponse.self, from: data)

        var profileReq = URLRequest(url: URL(string: "https://openidconnect.googleapis.com/v1/userinfo")!)
        profileReq.setValue("Bearer \(token.access_token)", forHTTPHeaderField: "Authorization")
        let (profileData, profileResp) = try await URLSession.shared.data(for: profileReq)
        guard let profileHTTP = profileResp as? HTTPURLResponse, (200...299).contains(profileHTTP.statusCode) else {
            throw URLError(.badServerResponse)
        }

        struct GoogleProfile: Decodable {
            let sub: String
            let name: String?
            let email: String?
        }
        let profile = try JSONDecoder().decode(GoogleProfile.self, from: profileData)
        return AuthUserSession(
            provider: .google,
            userID: profile.sub,
            displayName: profile.name ?? "Usuario de Google",
            email: profile.email
        )
    }

    static func exchangeGitHubCode(
        _ code: String,
        verifier: String,
        redirectURI: String,
        exchangeURL: URL
    ) async throws -> AuthUserSession {
        var request = URLRequest(url: exchangeURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let payload = [
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": redirectURI
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        struct ExchangeResponse: Decodable {
            let access_token: String
        }
        let token = try JSONDecoder().decode(ExchangeResponse.self, from: data)

        var profileReq = URLRequest(url: URL(string: "https://api.github.com/user")!)
        profileReq.setValue("Bearer \(token.access_token)", forHTTPHeaderField: "Authorization")
        profileReq.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (profileData, profileResp) = try await URLSession.shared.data(for: profileReq)
        guard let profileHTTP = profileResp as? HTTPURLResponse, (200...299).contains(profileHTTP.statusCode) else {
            throw URLError(.badServerResponse)
        }

        struct GitHubProfile: Decodable {
            let id: Int
            let login: String
            let name: String?
            let email: String?
        }
        let profile = try JSONDecoder().decode(GitHubProfile.self, from: profileData)
        return AuthUserSession(
            provider: .github,
            userID: String(profile.id),
            displayName: profile.name ?? profile.login,
            email: profile.email
        )
    }

    // MARK: - Keychain

    private func persistSession(_ newSession: AuthUserSession) {
        session = newSession
        guard let data = try? JSONEncoder().encode(newSession) else { return }
        deleteSessionFromKeychain()

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private func loadSessionFromKeychain() -> AuthUserSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let decoded = try? JSONDecoder().decode(AuthUserSession.self, from: data) else {
            return nil
        }
        if decoded.isExpired {
            deleteSessionFromKeychain()
            return nil
        }
        return decoded
    }

    private func deleteSessionFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}
