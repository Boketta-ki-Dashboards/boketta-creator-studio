import SwiftUI
import UIKit
import CreatorStudioCore

/// Profile image or symbol on the account colour.
struct AccountAvatar: View {
    var account: SocialAccount?
    var size: CGFloat = 36

    var body: some View {
        Group {
            if let data = account?.profileImageData, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                let hex = account?.colorHex ?? "#8A9A91"
                ZStack {
                    Rectangle().fill(Color(hexString: hex).gradient)
                    Image(systemName: account?.symbolName ?? "questionmark")
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .contrastingForeground(for: hex)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5))
        .overlay(alignment: .bottomTrailing) {
            if let account, size >= 34 {
                Image(systemName: account.platform.symbolName)
                    .font(.system(size: size * 0.22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size * 0.38, height: size * 0.38)
                    .background(Color(red: 0.09, green: 0.11, blue: 0.10), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 1))
                    .offset(x: 2, y: 2)
            }
        }
        .accessibilityLabel(account.map { "\($0.displayName), \($0.platformName)" } ?? "Kein Account")
    }
}

/// Freshness of a metric value: aktuell / veraltet / manuell / nicht verfügbar.
enum MetricFreshness {
    case live(Date)
    case stale(Date)
    case manual(Date)
    case unavailable

    static func evaluate(_ snapshot: AccountMetricSnapshot?, now: Date = Date()) -> MetricFreshness {
        guard let snapshot else { return .unavailable }
        if snapshot.source.isLive {
            return now.timeIntervalSince(snapshot.recordedAt) < 36 * 3600 ? .live(snapshot.recordedAt) : .stale(snapshot.recordedAt)
        }
        return now.timeIntervalSince(snapshot.capturedAt) < 8 * 86_400 ? .manual(snapshot.capturedAt) : .stale(snapshot.capturedAt)
    }

    var label: String {
        switch self {
        case .live: return "Live"
        case .stale: return "Veraltet"
        case .manual: return "Manuell"
        case .unavailable: return "Keine Werte"
        }
    }

    var color: Color {
        switch self {
        case .live: return Theme.success
        case .stale: return Theme.warning
        case .manual: return Theme.info
        case .unavailable: return Theme.sub
        }
    }

    var symbol: String {
        switch self {
        case .live: return "dot.radiowaves.left.and.right"
        case .stale: return "clock.badge.exclamationmark"
        case .manual: return "hand.raised"
        case .unavailable: return "minus.circle"
        }
    }

    var date: Date? {
        switch self {
        case .live(let d), .stale(let d), .manual(let d): return d
        case .unavailable: return nil
        }
    }
}

struct FreshnessBadge: View {
    var freshness: MetricFreshness
    var showsDate: Bool = true

    var body: some View {
        HStack(spacing: 4) {
            Badge(text: freshness.label, symbol: freshness.symbol, color: freshness.color)
            if showsDate, let date = freshness.date {
                Text(date, format: .relative(presentation: .named))
                    .font(.caption2)
                    .foregroundStyle(Theme.micro)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Status pill for a production status.
struct StatusBadge: View {
    var status: ProductionStatus?

    var body: some View {
        if let status {
            Badge(text: status.name, symbol: status.symbolName, color: Color(hexString: status.colorHex))
        } else {
            Badge(text: "Ohne Status", symbol: "circle.dashed", color: Theme.sub)
        }
    }
}

/// Compact post card used in calendar, Kanban, lists and dashboard.
struct PostCard: View {
    var post: ContentPost
    var showsDate: Bool = true
    var compact: Bool = false

    var body: some View {
        // The account colour bar is drawn as background so it always matches the content height.
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                if let format = post.format {
                    Image(systemName: format.symbolName).foregroundStyle(Color(hexString: format.colorHex))
                        .accessibilityLabel(format.name)
                }
                Text(post.displayTitle).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(compact ? 1 : 2)
                Spacer(minLength: 0)
                if post.priority.rawValue >= Priority.high.rawValue {
                    Image(systemName: post.priority.symbolName).font(.caption.bold()).foregroundStyle(Theme.danger)
                        .accessibilityLabel("Priorität \(post.priority.displayName)")
                }
            }
            HStack(spacing: 6) {
                if let account = post.account {
                    Text(account.displayName).font(.caption).foregroundStyle(Theme.sub).lineLimit(1)
                }
                if showsDate, let date = post.scheduledAt {
                    Text(date.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                        .font(.caption)
                        .foregroundStyle(post.isOverdue() ? Theme.danger : Theme.sub)
                }
            }
            if !compact {
                HStack(spacing: 6) {
                    StatusBadge(status: post.status)
                    if post.isOverdue() { Badge(text: "Überfällig", symbol: "exclamationmark.circle", color: Theme.danger) }
                    if !(post.media ?? []).isEmpty {
                        Badge(text: "\(post.media?.count ?? 0)", symbol: "paperclip", color: Theme.sub)
                    }
                }
            }
        }
        .padding(.leading, 14)
        .background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3).fill(Color(hexString: post.account?.colorHex ?? "#8A9A91")).frame(width: 4)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.fieldBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.glassBorder))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
