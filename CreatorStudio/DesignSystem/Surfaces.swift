import SwiftUI

/// Ambient background of the reference (`.ambient-one/-two/-three` blurred blobs on #edf3f0).
struct BokettaBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                Theme.background
                if colorScheme == .dark {
                    RadialGradient(colors: [Color(hex: 0x223E35, alpha: 0.31), .clear], center: UnitPoint(x: 0.05, y: 0.25),
                                   startRadius: 0, endRadius: max(w, h) * 0.6)
                    RadialGradient(colors: [Color(hex: 0x2B354B, alpha: 0.38), .clear], center: UnitPoint(x: 0.95, y: 0),
                                   startRadius: 0, endRadius: max(w, h) * 0.6)
                }
                Circle().fill(Theme.ambientMint)
                    .frame(width: w * 1.2, height: w * 1.2)
                    .position(x: -w * 0.15, y: h * 0.22)
                Circle().fill(Theme.ambientLavender)
                    .frame(width: w * 1.1, height: w * 1.2)
                    .position(x: w * 1.05, y: h * 0.02)
                Circle().fill(Theme.ambientSand)
                    .frame(width: w * 0.9, height: w * 0.9)
                    .position(x: w * 0.75, y: h * 1.05)
            }
            .compositingGroup()
            .blur(radius: 60)
            .opacity(colorScheme == .dark ? 0.16 : 0.75)
            .background(Theme.background)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Frosted glass card (`.glass` in the reference).
struct GlassModifier: ViewModifier {
    var cornerRadius: CGFloat = Theme.Radius.card
    var padding: CGFloat? = Theme.Spacing.l
    var elevated: Bool = true

    func body(content: Content) -> some View {
        content
            .padding(padding ?? 0)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(Theme.glassGradient)
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [Theme.glassHighlight, Theme.glassBorder], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            }
            .shadow(color: elevated ? Theme.shadow.opacity(0.6) : .clear, radius: 16, x: 0, y: 8)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = Theme.Radius.card, padding: CGFloat? = Theme.Spacing.l, elevated: Bool = true) -> some View {
        modifier(GlassModifier(cornerRadius: cornerRadius, padding: padding, elevated: elevated))
    }

    /// Standard screen container: ambient background, hidden list/scroll backgrounds.
    func bokettaScreen() -> some View {
        self
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .background(BokettaBackground())
    }
}

/// Field container (`input`, `textarea`, `select` in the reference).
struct FieldModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous).strokeBorder(Theme.fieldBorder))
    }
}

extension View {
    func bokettaField() -> some View { modifier(FieldModifier()) }
}
