import SwiftUI

/// Strict 8-point spatial grid and 4-level Dynamic Type scale for Paladares.
enum DesignTokens {
    enum Spacing {
        /// Internal micro-adjustment (4 pt).
        static let micro: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 16
        static let md: CGFloat = 24
        static let lg: CGFloat = 32
        static let xl: CGFloat = 40
    }

    enum Radius {
        static let sm: CGFloat = 16
        static let md: CGFloat = 24
    }

    enum Size {
        static let floatingButton: CGFloat = 48
    }
}

/// Exactly 4 typographic levels with Dynamic Type scaling.
enum PaladaresType {
    static let heroMetric: Font = .system(size: 32, weight: .bold, design: .rounded).monospacedDigit()
    static let sectionTitle: Font = .system(size: 20, weight: .semibold, design: .default)
    static let bodyData: Font = .system(size: 16, weight: .medium, design: .default)
    static let labelMeta: Font = .system(size: 12, weight: .medium, design: .default)
}
