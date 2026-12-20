import SwiftUI
import UIKit

// MARK: - Ambient Theme & Surfaces

struct AppAmbientBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                baseColor
                if colorScheme == .dark {
                    glow(
                        color: Color(red: 0.62, green: 0.10, blue: 0.18),
                        opacity: 0.44,
                        center: CGPoint(x: w * 0.16, y: h * 0.10),
                        radius: w * 0.95
                    )
                    glow(
                        color: Color(red: 0.50, green: 0.08, blue: 0.24),
                        opacity: 0.40,
                        center: CGPoint(x: w * 0.88, y: h * 0.16),
                        radius: w * 0.92
                    )
                    glow(
                        color: Color(red: 0.44, green: 0.09, blue: 0.16),
                        opacity: 0.28,
                        center: CGPoint(x: w * 0.48, y: h * 0.45),
                        radius: w * 0.88
                    )
                    glow(
                        color: Color(red: 0.36, green: 0.07, blue: 0.18),
                        opacity: 0.26,
                        center: CGPoint(x: w * 0.18, y: h * 0.84),
                        radius: w * 0.85
                    )
                } else {
                    glow(
                        color: Color(red: 0.95, green: 0.28, blue: 0.36),
                        opacity: 0.16,
                        center: CGPoint(x: w * 0.16, y: h * 0.10),
                        radius: w * 0.95
                    )
                    glow(
                        color: Color(red: 0.92, green: 0.24, blue: 0.42),
                        opacity: 0.14,
                        center: CGPoint(x: w * 0.88, y: h * 0.16),
                        radius: w * 0.92
                    )
                    glow(
                        color: Color(red: 0.96, green: 0.36, blue: 0.40),
                        opacity: 0.10,
                        center: CGPoint(x: w * 0.48, y: h * 0.45),
                        radius: w * 0.88
                    )
                    glow(
                        color: Color(red: 0.90, green: 0.28, blue: 0.38),
                        opacity: 0.10,
                        center: CGPoint(x: w * 0.18, y: h * 0.84),
                        radius: w * 0.85
                    )
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var baseColor: Color {
        colorScheme == .dark
            ? Color(red: 0.055, green: 0.032, blue: 0.038)
            : Color(red: 0.976, green: 0.961, blue: 0.963)
    }

    private func glow(color: Color, opacity: Double, center: CGPoint, radius: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: color.opacity(opacity), location: 0.0),
                        .init(color: color.opacity(opacity * 0.68), location: 0.32),
                        .init(color: color.opacity(opacity * 0.30), location: 0.65),
                        .init(color: color.opacity(opacity * 0.08), location: 0.85),
                        .init(color: color.opacity(0), location: 1.0)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: radius
                )
            )
            .frame(width: radius * 2, height: radius * 2)
            .position(center)
    }
}

enum AppPalette {
    static let accentRed = Color(red: 0.92, green: 0.22, blue: 0.28)
    static let accentRose = Color(red: 0.98, green: 0.34, blue: 0.40)

    static func cardSurface(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.18, green: 0.10, blue: 0.12).opacity(0.48)
            : Color.white.opacity(0.72)
    }

    static func cardBorder(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 1.0, green: 0.55, blue: 0.58).opacity(0.10)
            : Color(red: 0.85, green: 0.20, blue: 0.26).opacity(0.09)
    }

    static func listRowSurface(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.18, green: 0.10, blue: 0.12).opacity(0.52)
            : Color.white.opacity(0.74)
    }

    static func subtleFill(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.10, green: 0.05, blue: 0.065).opacity(0.45)
            : Color(red: 0.95, green: 0.91, blue: 0.92).opacity(0.65)
    }
}

private struct GlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                .ultraThinMaterial.opacity(colorScheme == .dark ? 0.18 : 0.55),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .background(
                AppPalette.cardSurface(for: colorScheme),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(AppPalette.cardBorder(for: colorScheme), lineWidth: 0.75)
            )
    }
}

// MARK: - Red-Accented Pill Switch

struct AccentPillPicker<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let isSelected = selection == option
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(.subheadline.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.78))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [AppPalette.accentRose, AppPalette.accentRed],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .shadow(color: AppPalette.accentRed.opacity(colorScheme == .dark ? 0.35 : 0.22), radius: 6, y: 2)
                                    .matchedGeometryEffect(id: "selectedPill", in: pillNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
        )
        .overlay(
            Capsule()
                .strokeBorder(AppPalette.cardBorder(for: colorScheme), lineWidth: 0.75)
        )
    }
}

// MARK: - Liquid Glass Stop Button

struct LiquidGlassStopButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Stop")
                .font(.headline.weight(.semibold))
                .foregroundStyle(.red)
                .padding(.horizontal, 24)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glass)
    }
}

// MARK: - View Helpers

extension View {
    // Conditionally applies a transform to a view.
    @ViewBuilder
    func `if`<Content: View>(_ condition: Bool, @ViewBuilder then transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }

    func glassCard(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius))
    }
}
