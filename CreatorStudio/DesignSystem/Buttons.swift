import SwiftUI
import UIKit

enum BokettaButtonKind {
    case primary, secondary, ghost, destructive
}

/// Buttons from the reference: glossy white glass (secondary), green gradient (primary).
struct BokettaButtonStyle: ButtonStyle {
    var kind: BokettaButtonKind = .secondary
    var fullWidth: Bool = false
    var compact: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 8 : 12)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(border, lineWidth: 1))
            .shadow(color: kind == .primary ? Theme.primaryBottom.opacity(0.18) : .clear, radius: 9, y: 6)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }

    private var foreground: Color {
        switch kind {
        case .primary: return Theme.onPrimary
        case .secondary: return Theme.ink
        case .ghost: return Theme.mint
        case .destructive: return Theme.danger
        }
    }

    private var background: AnyShapeStyle {
        switch kind {
        case .primary: return AnyShapeStyle(Theme.primaryGradient)
        case .secondary: return AnyShapeStyle(LinearGradient(colors: [Theme.buttonTop, Theme.buttonBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
        case .ghost: return AnyShapeStyle(Color.clear)
        case .destructive: return AnyShapeStyle(Theme.danger.opacity(0.10))
        }
    }

    private var border: Color {
        switch kind {
        case .primary: return Color(hex: 0x2D826D)
        case .secondary: return Theme.buttonBorder
        case .ghost: return .clear
        case .destructive: return Theme.danger.opacity(0.35)
        }
    }
}

extension ButtonStyle where Self == BokettaButtonStyle {
    static var bokettaPrimary: BokettaButtonStyle { BokettaButtonStyle(kind: .primary) }
    static var bokettaSecondary: BokettaButtonStyle { BokettaButtonStyle(kind: .secondary) }
    static var bokettaGhost: BokettaButtonStyle { BokettaButtonStyle(kind: .ghost) }
    static var bokettaDestructive: BokettaButtonStyle { BokettaButtonStyle(kind: .destructive) }
    static func boketta(_ kind: BokettaButtonKind, fullWidth: Bool = false, compact: Bool = false) -> BokettaButtonStyle {
        BokettaButtonStyle(kind: kind, fullWidth: fullWidth, compact: compact)
    }
}

/// Round icon button of the reference top bar (`.icon-button`).
struct IconCircleButtonStyle: ButtonStyle {
    var size: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [Theme.buttonTop, Theme.buttonBottom], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .overlay(Circle().strokeBorder(Theme.buttonBorder))
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .contentShape(Circle())
    }
}

/// Copies text to the clipboard with haptic + visual confirmation.
struct CopyButton: View {
    var text: String
    var label: String = "Kopieren"
    var compact: Bool = false
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            Haptics.success()
            withAnimation { copied = true }
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                await MainActor.run { withAnimation { copied = false } }
            }
        } label: {
            if compact {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .accessibilityLabel(copied ? "Kopiert" : label)
            } else {
                Label(copied ? "Kopiert" : label, systemImage: copied ? "checkmark" : "doc.on.doc")
            }
        }
        .buttonStyle(.boketta(.secondary, compact: true))
        .disabled(text.isEmpty)
    }
}
