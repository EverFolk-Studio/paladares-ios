import Foundation

/// Controls App Store review prompts so users are only asked after real positive milestones.
@MainActor
final class ReviewPromptManager {
    static let shared = ReviewPromptManager()
    static let lastPromptDateKey = "paladares.review.lastPromptDate"
    static let cooldownDays: TimeInterval = 90 * 24 * 60 * 60

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func shouldRequestReview(
        restaurantCount: Int,
        visitCount: Int,
        now: Date = .now
    ) -> Bool {
        let achievedMilestone = restaurantCount >= 3 || visitCount >= 2
        guard achievedMilestone else { return false }

        if let lastPrompt = defaults.object(forKey: Self.lastPromptDateKey) as? Date {
            return now.timeIntervalSince(lastPrompt) >= Self.cooldownDays
        }
        return true
    }

    func markReviewPrompted(at date: Date = .now) {
        defaults.set(date, forKey: Self.lastPromptDateKey)
    }
}
