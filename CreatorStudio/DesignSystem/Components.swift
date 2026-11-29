import SwiftUI
import UIKit

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
}

/// Uppercase, letter-spaced label (`.eyebrow` / `.micro`).
struct Eyebrow: View {
    var text: String
    var color: Color = Theme.eyebrow

    init(_ text: String, color: Color = Theme.eyebrow) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.semibold))
            .tracking(1.8)
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Page heading pattern of the reference: eyebrow, large tight title, subtitle.
struct PageHeader: View {
    var eyebrow: String
    var title: String
    var accent: String? = nil
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(eyebrow)
            (Text(title).foregroundStyle(Theme.headline) + Text(accent.map { " " + $0 } ?? "").foregroundStyle(Theme.mint))
                .font(.system(.largeTitle, design: .default, weight: .heavy))
                .tracking(-1.2)
                .lineLimit(3)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}

/// Glass card with title row.
struct SectionCard<Content: View, Trailing: View>: View {
    var title: String
    var symbol: String? = nil
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    init(_ title: String, symbol: String? = nil, subtitle: String? = nil,
         @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() },
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.symbol = symbol
        self.subtitle = subtitle
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let symbol {
                    Image(systemName: symbol).foregroundStyle(Theme.mint).font(.headline)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Theme.ink)
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(Theme.sub)
                    }
                }
                Spacer(minLength: 8)
                trailing()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

/// Capsule chip (`.pill`), optionally selectable (`.selected`).
struct Chip: View {
    var title: String
    var symbol: String? = nil
    var colorHex: String? = nil
    var isSelected: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            if let colorHex {
                Circle().fill(Color(hexString: colorHex)).frame(width: 9, height: 9)
            }
            if let symbol {
                Image(systemName: symbol).font(.caption.weight(.semibold))
            }
            Text(title).font(.caption.weight(.semibold)).lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .foregroundStyle(isSelected ? Theme.selectedText : Theme.label)
        .background(isSelected ? Theme.mintSoft : Theme.fieldBackground, in: Capsule())
        .overlay(Capsule().strokeBorder(isSelected ? Theme.selectedBorder : Theme.buttonBorder))
        .contentShape(Capsule())
    }
}

/// Small coloured badge (status, platform, source).
struct Badge: View {
    var text: String
    var symbol: String? = nil
    var color: Color = Theme.mint

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(text).lineLimit(1)
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .foregroundStyle(color)
        .background(color.opacity(0.12), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.25)))
        .fixedSize(horizontal: true, vertical: false) // short labels: never truncate
    }
}

/// Coloured symbol tile for formats, categories, statuses, accounts.
struct SymbolTile: View {
    var symbol: String
    var colorHex: String
    var size: CGFloat = 32

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
            .fill(Color(hexString: colorHex).gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .contrastingForeground(for: colorHex)
            )
            .accessibilityHidden(true)
    }
}

/// Metric module (`.glass.metric`).
struct StatTile: View {
    var value: String
    var label: String
    var symbol: String? = nil
    var footnote: String? = nil
    var tint: Color = Theme.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let symbol {
                Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.mint)
            }
            Text(value)
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(Theme.sub).lineLimit(2)
            if let footnote {
                Text(footnote).font(.caption2).foregroundStyle(Theme.micro).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: Theme.Radius.tile, padding: 14, elevated: false)
        .accessibilityElement(children: .combine)
    }
}

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.mint)
                .padding(16)
                .background(Theme.mintSoft, in: Circle())
            Text(title).font(.headline).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
            Text(message).font(.subheadline).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(.bokettaPrimary).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
    }
}

struct LoadingStateView: View {
    var message: String = "Lädt …"

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().tint(Theme.mint)
            Text(message).font(.subheadline).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
}

/// Yellow notice (`.notice`) for hints, limitations and warnings.
struct NoticeBanner: View {
    var text: String
    var symbol: String = "info.circle"

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.footnote)
        .foregroundStyle(Theme.noticeText)
        .padding(14)
        .background(Theme.noticeBackground, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.noticeBorder))
    }
}

struct ErrorBanner: View {
    var title: String = "Fehler"
    var message: String
    var retry: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(message).font(.footnote).foregroundStyle(Theme.sub).fixedSize(horizontal: false, vertical: true)
                if let retry {
                    Button("Erneut versuchen", action: retry).buttonStyle(.boketta(.secondary, compact: true)).padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Theme.danger.opacity(0.25)))
    }
}

struct BokettaProgressBar: View {
    var value: Double
    var tint: Color = Theme.mint

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line)
                Capsule().fill(tint.gradient)
                    .frame(width: max(6, proxy.size.width * min(max(value, 0), 1)))
                    .animation(.easeOut(duration: 0.25), value: value)
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityValue(Text("\(Int(value * 100)) Prozent"))
    }
}

/// Status dot (`.online-dot`).
struct StatusDot: View {
    var color: Color

    var body: some View {
        Circle().fill(color).frame(width: 8, height: 8)
            .overlay(Circle().stroke(color.opacity(0.15), lineWidth: 4))
            .accessibilityHidden(true)
    }
}

/// Text field with label in reference style.
struct LabeledField<Field: View>: View {
    var label: String
    var hint: String? = nil
    @ViewBuilder var field: () -> Field

    init(_ label: String, hint: String? = nil, @ViewBuilder field: @escaping () -> Field) {
        self.label = label
        self.hint = hint
        self.field = field
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.label)
            field()
            if let hint {
                Text(hint).font(.caption2).foregroundStyle(Theme.micro)
            }
        }
    }
}

/// Multi-line editor with field styling, optional copy button.
struct BokettaTextEditor: View {
    var label: String
    @Binding var text: String
    var minHeight: CGFloat = 90
    var showsCopy: Bool = true
    var placeholder: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.label)
                Spacer()
                if showsCopy { CopyButton(text: text, compact: true) }
            }
            ZStack(alignment: .topLeading) {
                if text.isEmpty && !placeholder.isEmpty {
                    Text(placeholder).font(.body).foregroundStyle(Theme.micro).padding(.top, 8).padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(.body)
                    .frame(minHeight: minHeight)
                    .scrollContentBackground(.hidden)
            }
            .bokettaField()
        }
    }
}

extension View {
    /// Horizontal page padding + max readable width for iPad.
    func pageWidth(_ maxWidth: CGFloat = 1100) -> some View {
        frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
            .padding(.horizontal, Theme.Spacing.page)
    }
}
