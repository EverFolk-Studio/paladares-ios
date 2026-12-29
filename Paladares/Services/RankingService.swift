import CoreLocation
import CryptoKit
import Foundation
import Observation
import OSLog
import Security

private let rankingLogger = Logger(subsystem: "es.everfolkstudio.paladares", category: "Ranking")

enum RankingCategory: String, CaseIterable, Identifiable, Sendable {
    case repeatVisit = "repeat"
    case wantToTry = "want_to_try"
    case disliked = "disliked"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .repeatVisit: "Repetiría"
        case .wantToTry: "Por probar"
        case .disliked: "No me gustó"
        }
    }

    var systemImage: String {
        switch self {
        case .repeatVisit: "heart.fill"
        case .wantToTry: "bookmark.fill"
        case .disliked: "hand.thumbsdown.fill"
        }
    }
}

struct RankingEntry: Codable, Identifiable, Sendable, Equatable {
    let id: String
    let name: String
    let neighborhood: String
    let cuisine: String
    let count: Int
    let latitude: Double?
    let longitude: Double?

    init(
        id: String,
        name: String,
        neighborhood: String,
        cuisine: String,
        count: Int,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.neighborhood = neighborhood
        self.cuisine = cuisine
        self.count = count
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Valid map coordinate, when both values exist, are finite and are not the null island (0, 0).
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude,
              latitude.isFinite, longitude.isFinite,
              !(latitude == 0 && longitude == 0) else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct GlobalRankings: Codable, Sendable, Equatable {
    let `repeat`: [RankingEntry]
    let wantToTry: [RankingEntry]
    let disliked: [RankingEntry]
    let updatedAt: String

    static let empty = GlobalRankings(repeat: [], wantToTry: [], disliked: [], updatedAt: "")

    func entries(for category: RankingCategory) -> [RankingEntry] {
        switch category {
        case .repeatVisit: `repeat`
        case .wantToTry: wantToTry
        case .disliked: disliked
        }
    }
}

/// Anonymous, privacy-preserving client for the global Paladares community rankings.
@MainActor
@Observable
final class RankingService {
    static let shared = RankingService()
    static let participationKey = "paladares.rankingParticipationEnabled"

    private(set) var rankings: GlobalRankings = .empty
    private(set) var isLoading = false
    var errorMessage: String?

    private static let keychainService = "es.everfolkstudio.paladares.ranking"
    private static let keychainAccount = "anonymousVoterToken"

    private let baseURL: URL?

    /// Removes the stored anonymous voter token and disables ranking participation.
    static func resetAnonymousVoterToken() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.set(false, forKey: participationKey)
    }

    init(baseURL: URL? = RankingService.bundleBaseURL()) {
        self.baseURL = baseURL
    }

    var isConfigured: Bool {
        baseURL != nil
    }

    static var isParticipationEnabled: Bool {
        if UserDefaults.standard.object(forKey: participationKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: participationKey)
    }

    static func setParticipationEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: participationKey)
    }

    static func bundleBaseURL(_ bundle: Bundle = .main) -> URL? {
        guard let raw = bundle.infoDictionary?["RANKING_API_BASE_URL"] as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$("),
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            return nil
        }
        return url
    }

    /// Deterministic place identifier for verified Apple Maps restaurants (nil if no coordinates).
    static func placeKey(name: String, latitude: Double?, longitude: Double?) -> String? {
        guard let latitude, let longitude else { return nil }
        let normalizedName = name
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedName.isEmpty else { return nil }

        let latRounded = String(format: "%.4f", latitude)
        let lonRounded = String(format: "%.4f", longitude)
        let raw = "\(normalizedName)|\(latRounded)|\(lonRounded)"
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func fetchRankings() async {
        guard let baseURL else {
            rankings = .empty
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let endpoint = baseURL.appendingPathComponent("rankings")
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 15

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                errorMessage = "No se pudo cargar la clasificación global."
                return
            }
            rankings = try JSONDecoder().decode(GlobalRankings.self, from: data)
        } catch is CancellationError {
            return
        } catch {
            rankingLogger.error("Failed to fetch rankings: \(error.localizedDescription, privacy: .public)")
            errorMessage = "No se pudo conectar con la clasificación global."
        }
    }

    func syncVote(
        name: String,
        neighborhood: String,
        cuisine: String,
        latitude: Double?,
        longitude: Double?,
        verdict: Verdict
    ) async {
        guard Self.isParticipationEnabled,
              let baseURL,
              let latitude,
              let longitude,
              let placeKey = Self.placeKey(name: name, latitude: latitude, longitude: longitude) else {
            return
        }

        let payload: [String: Any] = [
            "placeKey": placeKey,
            "name": name,
            "neighborhood": neighborhood,
            "cuisine": cuisine,
            "latitude": latitude,
            "longitude": longitude,
            "verdict": verdictRawForAPI(verdict),
            "voterToken": anonymousVoterToken()
        ]

        await sendVoteRequest(method: "POST", baseURL: baseURL, payload: payload)
    }

    func removeVote(for placeKey: String?) async {
        guard let baseURL, let placeKey else { return }
        let payload: [String: Any] = [
            "placeKey": placeKey,
            "voterToken": anonymousVoterToken()
        ]
        await sendVoteRequest(method: "DELETE", baseURL: baseURL, payload: payload)
    }

    // MARK: - Helpers

    private func verdictRawForAPI(_ verdict: Verdict) -> String {
        switch verdict {
        case .repeatVisit: "repeat"
        case .wantToTry: "want_to_try"
        case .disliked: "disliked"
        case .liked: "liked"
        }
    }

    private func sendVoteRequest(method: String, baseURL: URL, payload: [String: Any]) async {
        let endpoint = baseURL.appendingPathComponent("vote")
        var request = URLRequest(url: endpoint)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        request.timeoutInterval = 15

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                rankingLogger.error("Ranking vote \(method, privacy: .public) returned HTTP \(http.statusCode)")
            }
        } catch {
            rankingLogger.error("Ranking vote \(method, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func anonymousVoterToken() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
           let data = result as? Data,
           let token = String(data: data, encoding: .utf8),
           !token.isEmpty {
            return token
        }

        let newToken = AuthPKCE.randomURLSafeString(byteCount: 32)
        if let data = newToken.data(using: .utf8) {
            let addQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Self.keychainService,
                kSecAttrAccount as String: Self.keychainAccount,
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            ]
            SecItemAdd(addQuery as CFDictionary, nil)
        }
        return newToken
    }
}
