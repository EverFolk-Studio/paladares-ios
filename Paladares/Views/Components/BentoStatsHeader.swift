import SwiftUI

/// Bento grid summary showing total visited restaurants, repeat-worthy favorites, and want-to-try count.
struct BentoStatsHeader: View {
    let totalCount: Int
    let repeatCount: Int
    var wantToTryCount: Int = 0
    let isRepeatFilterActive: Bool
    var isWantToTryFilterActive: Bool = false
    let onTapTotal: () -> Void
    let onTapRepeat: () -> Void
    var onTapWantToTry: (() -> Void)? = nil

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: DesignTokens.Spacing.xs) {
                cardsGrid
            }
        } else {
            cardsGrid
        }
        #else
        cardsGrid
        #endif
    }

    private var cardsGrid: some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            statCard(
                title: "Total en tu diario",
                value: totalCount,
                systemImage: "fork.knife",
                tint: Color(red: 0.898, green: 0.663, blue: 0.235),
                isHighlighted: false,
                action: onTapTotal
            )

            HStack(spacing: DesignTokens.Spacing.xs) {
                statCard(
                    title: "Repetiría",
                    value: repeatCount,
                    systemImage: "heart.fill",
                    tint: Color(red: 0.082, green: 0.502, blue: 0.239),
                    isHighlighted: isRepeatFilterActive,
                    action: onTapRepeat
                )

                statCard(
                    title: "Por probar",
                    value: wantToTryCount,
                    systemImage: "bookmark.fill",
                    tint: Color(red: 0.898, green: 0.663, blue: 0.235),
                    isHighlighted: isWantToTryFilterActive,
                    action: { onTapWantToTry?() }
                )
            }
        }
    }

    private func statCard(
        title: String,
        value: Int,
        systemImage: String,
        tint: Color,
        isHighlighted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: systemImage)
                        .font(PaladaresType.labelMeta.weight(.semibold))
                        .foregroundStyle(tint)
                        .padding(DesignTokens.Spacing.xs)
                        .background(tint.opacity(0.16), in: Circle())

                    Spacer()
                }

                Text("\(value)")
                    .font(PaladaresType.heroMetric)
                    .foregroundStyle(.primary)

                Text(title)
                    .font(PaladaresType.labelMeta)
                    .foregroundStyle(.secondary)
            }
            .padding(DesignTokens.Spacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassControl(cornerRadius: DesignTokens.Radius.sm, tint: tint, isHighlighted: isHighlighted)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }
}
