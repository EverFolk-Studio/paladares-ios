import SwiftUI

/// Compact single-row 3-card Bento summary with subtle tinted depth and watermark symbols.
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
                title: "Total",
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

    private func statCard(
        title: String,
        value: Int,
        systemImage: String,
        tint: Color,
        isHighlighted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)

        return Button(action: action) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: systemImage)
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(tint.opacity(0.14))
                    .offset(x: 6, y: 8)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    HStack(alignment: .center) {
                        Text("\(value)")
                            .font(PaladaresType.sectionTitle.bold().monospacedDigit())
                            .foregroundStyle(.primary)

                        Spacer(minLength: DesignTokens.Spacing.micro)

                        Image(systemName: systemImage)
                            .font(PaladaresType.labelMeta.weight(.semibold))
                            .foregroundStyle(tint)
                            .padding(6)
                            .background(tint.opacity(0.18), in: Circle())
                    }

                    Text(title)
                        .font(PaladaresType.labelMeta)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(DesignTokens.Spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                LinearGradient(
                    colors: [tint.opacity(0.12), tint.opacity(0.03)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: shape
            )
            .clipShape(shape)
            .liquidGlassControl(cornerRadius: DesignTokens.Radius.sm, tint: tint, isHighlighted: isHighlighted)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
    }
}
