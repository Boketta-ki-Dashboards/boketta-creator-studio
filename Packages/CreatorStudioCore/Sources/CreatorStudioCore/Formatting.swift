import Foundation

public enum CoreFormat {
    /// Decimal units (1 MB = 1,000,000 bytes) with German decimal comma.
    public static func bytes(_ value: Int64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var v = Double(value)
        var unit = 0
        while v >= 1000 && unit < units.count - 1 {
            v /= 1000
            unit += 1
        }
        if unit == 0 { return "\(value) B" }
        return decimal(v, digits: v < 10 ? 2 : 1) + " " + units[unit]
    }

    public static func decimal(_ value: Double, digits: Int = 1) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// "12.345" (German grouping).
    public static func integer(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// Compact: 950, 12,3 Tsd., 1,2 Mio.
    public static func compact(_ value: Double) -> String {
        let absValue = abs(value)
        if absValue >= 1_000_000_000 { return decimal(value / 1_000_000_000, digits: 1) + " Mrd." }
        if absValue >= 1_000_000 { return decimal(value / 1_000_000, digits: 1) + " Mio." }
        if absValue >= 10_000 { return decimal(value / 1_000, digits: 1) + " Tsd." }
        return decimal(value, digits: absValue < 10 && value != value.rounded() ? 1 : 0)
    }

    /// "1:05", "1:02:03".
    public static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "–" }
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    public static func bitrate(_ bitsPerSecond: Int) -> String {
        if bitsPerSecond >= 1_000_000 { return decimal(Double(bitsPerSecond) / 1_000_000, digits: 2) + " Mbit/s" }
        return decimal(Double(bitsPerSecond) / 1_000, digits: 0) + " kbit/s"
    }

    public static func signed(_ value: Double, digits: Int = 0) -> String {
        (value > 0 ? "+" : "") + decimal(value, digits: digits)
    }
}
