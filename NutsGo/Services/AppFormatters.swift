import Foundation

enum AppFormatters {
    private static let integerCurrencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        f.groupingSeparator = ","
        return f
    }()

    private static let decimalCurrencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 1
        f.minimumFractionDigits = 1
        f.groupingSeparator = ","
        return f
    }()

    private static let flexibleCurrencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        f.groupingSeparator = ","
        return f
    }()

    static func signedCurrency(_ value: Double, forceOneDecimal: Bool = false) -> String {
        if abs(value) < 0.0001 {
            return forceOneDecimal ? "0.0" : "0"
        }
        let absVal = abs(value)
        let formatted: String
        if forceOneDecimal {
            formatted = decimalCurrencyFormatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.1f", absVal)
        } else if abs(absVal.rounded() - absVal) < 0.001 {
            formatted = integerCurrencyFormatter.string(from: NSNumber(value: absVal.rounded())) ?? "\(Int(absVal.rounded()))"
        } else {
            formatted = flexibleCurrencyFormatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.1f", absVal)
        }
        return value > 0 ? "+\(formatted)" : "-\(formatted)"
    }

    static func plainCurrency(_ value: Double) -> String {
        let absVal = abs(value)
        let formatted: String
        if abs(absVal.rounded() - absVal) < 0.001 {
            formatted = integerCurrencyFormatter.string(from: NSNumber(value: absVal.rounded())) ?? "\(Int(absVal.rounded()))"
        } else {
            formatted = flexibleCurrencyFormatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.1f", absVal)
        }
        return value < 0 ? "-\(formatted)" : formatted
    }

    static func signedHourly(_ value: Double) -> String {
        "\(signedCurrency(value, forceOneDecimal: true))/h"
    }

    static func winRate(_ ratio: Double) -> String {
        String(format: "%.1f%%", ratio * 100)
    }

    static func hours(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))h"
        }
        return String(format: "%.1fh", value)
    }

    static func ratio(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.2f", value)
    }

    static func shortDate(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.month, .day], from: date)
        return String(format: "%02d/%02d", components.month ?? 1, components.day ?? 1)
    }

    static func fullDate(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d/%02d/%02d", components.year ?? 2026, components.month ?? 1, components.day ?? 1)
    }

    static func fileDateStamp(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 2026, components.month ?? 1, components.day ?? 1)
    }

    static func monthTitle(_ monthKey: String) -> String {
        let parts = monthKey.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else {
            return monthKey
        }
        switch L10n.activeLanguage.resolvedLanguage {
        case .zhHans, .zhHant, .ja:
            return "\(year)年\(month)月"
        case .ko:
            return "\(year)년 \(month)월"
        default:
            return "\(localizedShortMonth(month)) \(year)"
        }
    }

    static func shortMonthLabel(_ monthKey: String) -> String {
        let parts = monthKey.split(separator: "-")
        guard parts.count == 2, let month = Int(parts[1]) else {
            return monthKey
        }
        switch L10n.activeLanguage.resolvedLanguage {
        case .zhHans, .zhHant, .ja:
            return "\(month)月"
        case .ko:
            return "\(month)월"
        default:
            return localizedShortMonth(month)
        }
    }

    private static func localizedShortMonth(_ month: Int) -> String {
        guard month >= 1 && month <= 12 else { return "\(month)" }
        let names: [String]
        switch L10n.activeLanguage.resolvedLanguage {
        case .es:
            names = ["Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"]
        case .ptBR:
            names = ["Jan", "Fev", "Mar", "Abr", "Mai", "Jun", "Jul", "Ago", "Set", "Out", "Nov", "Dez"]
        case .de:
            names = ["Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"]
        case .fr:
            names = ["Jan", "Fév", "Mar", "Avr", "Mai", "Juin", "Juil", "Aoû", "Sep", "Oct", "Nov", "Déc"]
        case .th:
            names = ["ม.ค.", "ก.พ.", "มี.ค.", "เม.ย.", "พ.ค.", "มิ.ย.", "ก.ค.", "ส.ค.", "ก.ย.", "ต.ค.", "พ.ย.", "ธ.ค."]
        case .vi:
            names = ["Th1", "Th2", "Th3", "Th4", "Th5", "Th6", "Th7", "Th8", "Th9", "Th10", "Th11", "Th12"]
        default:
            names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        }
        return names[month - 1]
    }
}
