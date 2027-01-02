import SwiftUI

/// Two-column bento summary showing total visited restaurants and repeat-worthy favorites.
struct BentoStatsHeader: View {
    let totalCount: Int
    let repeatCount: Int
    let isRepeatFilterActive: Bool
    let onTapTotal: () -> Void
    let onTapRepeat: () -> Void

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: DesignTokens.Spacing.xs) {
                cardsRow
            }
        } else {
            cardsRow
        }
        #else
        cardsRow
        #endif
    }

    private var cardsRow: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            statCard(
                title: "Visitados",
                value: totalCount,
                systemImage: "fork.knife",
                tint: Color(red: 0.898, green: 0.663, blue: 0.235),
                isHighlighted: false,
                action: onTapTotal
            )

            statCard(
                title: "Repetiría",
                value: repeatCount,
                systemImage: "heart.fill",
                tint: Color(red: 0.082, green: 0.502, blue: 0.239),
                isHighlighted: isRepeatFilterActive,
                action: onTapRepeat
            )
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
