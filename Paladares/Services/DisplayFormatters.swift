import Foundation

/// Formats distances for the UI using Spanish conventions (e.g. `420 m`, `1,8 km`).
enum DistanceFormatter {
    static let defaultLocale = Locale(identifier: "es_ES")

    static func string(meters: Double, locale: Locale = defaultLocale) -> String {
        guard meters.isFinite, meters >= 0 else { return "" }
        if meters < 1000 {
            let rounded = Int(meters.rounded())
            return "\(rounded) m"
        }
        let kilometers = meters / 1000
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        formatter.usesGroupingSeparator = false
        let number = formatter.string(from: NSNumber(value: kilometers)) ?? String(format: "%.1f", kilometers)
        return "\(number) km"
    }
}

/// Formats approximate per-person spending values in euros.
enum CostFormatter {
    static let defaultLocale = Locale(identifier: "es_ES")

    static func perPerson(_ value: Double, locale: Locale = defaultLocale) -> String {
        guard value.isFinite, value >= 0 else { return "" }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = false
        let number = formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        return "\(number) €"
    }
}
