import SwiftUI

/// Gradient Mesh + nocturnal ambient light background for Paladares.
struct LiquidGlassBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if #available(iOS 18.0, *) {
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                        [0.0, 0.5], [0.52, 0.45], [1.0, 0.5],
                        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                    ],
                    colors: meshColors
                )
            } else {
                fallbackGradients
            }

            if colorScheme == .dark {
                // Nocturnal ambient light: dark perimeter vignette + subtle top specular glow
                RadialGradient(
                    colors: [.clear, Color.black.opacity(0.38)],
                    center: .center,
                    startRadius: 120,
                    endRadius: 520
                )

                LinearGradient(
                    colors: [Color.white.opacity(0.05), .clear],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.28)
                )
            }
        }
        .ignoresSafeArea()
    }

    private var meshColors: [Color] {
        if colorScheme == .dark {
            let base = Color(red: 0.047, green: 0.059, blue: 0.078)
            let mid = Color(red: 0.067, green: 0.082, blue: 0.106)
            let warmAmber = Color(red: 0.24, green: 0.14, blue: 0.09)
            let sageNight = Color(red: 0.09, green: 0.20, blue: 0.15)
            return [
                warmAmber, mid, sageNight,
                mid, base, mid,
                base, base, Color(red: 0.039, green: 0.047, blue: 0.063)
            ]
        } else {
            let base = Color(red: 0.949, green: 0.961, blue: 0.965)
            let apricot = Color(red: 0.996, green: 0.929, blue: 0.875)
            let sage = Color(red: 0.878, green: 0.945, blue: 0.902)
            let mist = Color(red: 0.914, green: 0.941, blue: 0.965)
            return [
                apricot, base, sage,
                base, mist, base,
                mist, base, base
            ]
        }
    }

    private var fallbackGradients: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [
                        Color(red: 0.067, green: 0.082, blue: 0.102),
                        Color(red: 0.047, green: 0.059, blue: 0.075)
                    ]
                    : [
                        Color(red: 0.957, green: 0.969, blue: 0.965),
                        Color(red: 0.918, green: 0.941, blue: 0.957)
                    ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [
                    (colorScheme == .dark
                        ? Color(red: 0.42, green: 0.24, blue: 0.14).opacity(0.24)
                        : Color(red: 1.0, green: 0.910, blue: 0.839).opacity(0.88)),
                    .clear
                ],
                center: UnitPoint(x: 0.15, y: 0.12),
                startRadius: 10,
                endRadius: 340
            )

            RadialGradient(
                colors: [
                    (colorScheme == .dark
                        ? Color(red: 0.12, green: 0.30, blue: 0.22).opacity(0.22)
                        : Color(red: 0.863, green: 0.937, blue: 0.886).opacity(0.88)),
                    .clear
                ],
                center: UnitPoint(x: 0.88, y: 0.24),
                startRadius: 10,
                endRadius: 340
            )
        }
    }
}

/// Translucent frosted content card modifier with specular highlight border.
struct LiquidGlassContentCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fillTint = colorScheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.58)
        let borderTint = colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.92)
        let shadowColor = colorScheme == .dark
            ? Color.black.opacity(0.32)
            : Color(red: 0.059, green: 0.090, blue: 0.165).opacity(0.06)

        if reduceTransparency {
            content
                .background(Color(.secondarySystemGroupedBackground), in: shape)
                .overlay(shape.stroke(borderTint, lineWidth: 1))
                .shadow(color: shadowColor, radius: 10, x: 0, y: 4)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .background(fillTint, in: shape)
                .overlay(
                    shape.stroke(borderTint, lineWidth: 1)
                )
                .shadow(color: shadowColor, radius: 14, x: 0, y: 6)
        }
    }
}

/// Interactive Liquid Glass control modifier with iOS 26 `glassEffect` and iOS 17+ fallback.
struct LiquidGlassControlModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var cornerRadius: CGFloat = 18
    var tint: Color?
    var isHighlighted: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency {
            let stroke = (isHighlighted ? (tint ?? .accentColor).opacity(0.65) : Color.primary.opacity(0.14))
            content
                .background(Color(.secondarySystemGroupedBackground), in: shape)
                .overlay(shape.stroke(stroke, lineWidth: isHighlighted ? 1.5 : 1))
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26, *) {
                if let tint, isHighlighted {
                    content
                        .glassEffect(.regular.tint(tint.opacity(0.22)).interactive(), in: shape)
                } else {
                    content
                        .glassEffect(.regular.interactive(), in: shape)
                }
            } else {
                fallbackView(content: content, shape: shape)
            }
            #else
            fallbackView(content: content, shape: shape)
            #endif
        }
    }

    @ViewBuilder
    private func fallbackView(content: Content, shape: RoundedRectangle) -> some View {
        let baseFill = colorScheme == .dark ? Color.white.opacity(0.07) : Color.white.opacity(0.55)
        let baseStroke = colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.9)
        let shadowColor = colorScheme == .dark
            ? Color.black.opacity(0.28)
            : Color(red: 0.059, green: 0.090, blue: 0.165).opacity(0.06)

        content
            .background(.ultraThinMaterial, in: shape)
            .background(
                (isHighlighted && tint != nil ? tint!.opacity(0.16) : baseFill),
                in: shape
            )
            .overlay(
                shape.stroke(
                    isHighlighted && tint != nil ? tint!.opacity(0.65) : baseStroke,
                    lineWidth: isHighlighted ? 1.5 : 1
                )
            )
            .shadow(color: shadowColor, radius: 12, x: 0, y: 5)
    }
}

/// Interactive Liquid Glass capsule chip modifier with iOS 26 `glassEffect` and iOS 17+ fallback.
struct LiquidGlassChipModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var tint: Color
    var isSelected: Bool

    func body(content: Content) -> some View {
        let selectedFill = colorScheme == .dark
            ? Color.accentColor
            : Color(red: 0.067, green: 0.094, blue: 0.153)
        let unselectedBorder = colorScheme == .dark
            ? Color.white.opacity(0.18)
            : Color.white.opacity(0.88)

        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .glassEffect(
                    isSelected
                        ? .regular.tint(selectedFill).interactive()
                        : .regular.interactive(),
                    in: Capsule()
                )
        } else {
            fallbackChip(content: content, selectedFill: selectedFill, unselectedBorder: unselectedBorder)
        }
        #else
        fallbackChip(content: content, selectedFill: selectedFill, unselectedBorder: unselectedBorder)
        #endif
    }

    @ViewBuilder
    private func fallbackChip(content: Content, selectedFill: Color, unselectedBorder: Color) -> some View {
        content
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(
                isSelected
                    ? AnyShapeStyle(selectedFill)
                    : AnyShapeStyle(.ultraThinMaterial),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .stroke(
                        isSelected ? Color.clear : unselectedBorder,
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func liquidGlassContentCard(cornerRadius: CGFloat = 20) -> some View {
        modifier(LiquidGlassContentCardModifier(cornerRadius: cornerRadius))
    }

    func liquidGlassControl(cornerRadius: CGFloat = 18, tint: Color? = nil, isHighlighted: Bool = false) -> some View {
        modifier(LiquidGlassControlModifier(cornerRadius: cornerRadius, tint: tint, isHighlighted: isHighlighted))
    }
}

/// Subtle GPU-accelerated scroll parallax respecting Reduce Motion.
struct PaladaresParallaxModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content
                .scrollTransition(.interactive, axis: .vertical) { view, phase in
                    view
                        .scaleEffect(1.0 - abs(phase.value) * 0.015)
                        .offset(y: phase.value * -6)
                }
        }
    }
}

extension View {
    func paladaresParallax() -> some View {
        modifier(PaladaresParallaxModifier())
    }

    func liquidGlassChip(tint: Color = .accentColor, isSelected: Bool) -> some View {
        modifier(LiquidGlassChipModifier(tint: tint, isSelected: isSelected))
    }

    func persistenceErrorAlert(_ message: Binding<String?>) -> some View {
        alert(
            "Error al guardar",
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } }
            )
        ) {
            Button("Aceptar", role: .cancel) {
                message.wrappedValue = nil
            }
        } message: {
            Text(message.wrappedValue ?? "No se pudieron guardar los cambios.")
        }
    }
}
