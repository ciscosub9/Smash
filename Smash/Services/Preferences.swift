import Foundation

/// Clock format used when *entering* and *displaying* session times.
/// The app defaults to a 12-hour clock with AM/PM; 24-hour hides AM/PM.
nonisolated enum TimePreference {
    static let storageKey = "SmashTimeFormat"

    enum Format: String, CaseIterable, Identifiable {
        case twelveHour
        case twentyFourHour

        var id: String { rawValue }

        var label: String {
            switch self {
            case .twelveHour: "12-hour"
            case .twentyFourHour: "24-hour"
            }
        }
    }

    static var format: Format {
        get {
            UserDefaults.standard.string(forKey: storageKey)
                .flatMap(Format.init(rawValue:)) ?? .twelveHour
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }
}

/// Currency used for expenses, totals and backups. The device currency is the
/// default until the player picks another one in Settings → Personalization.
/// The chosen code follows the profile through iCloud like the other
/// personalization values.
nonisolated enum CurrencyPreference {
    static let storageKey = "SmashCurrency"

    struct Option: Identifiable, Hashable, Sendable {
        let code: String
        let name: String

        var id: String { code }
        var symbol: String { CurrencyPreference.symbol(for: code) }
    }

    static var deviceDefault: String {
        let code = (Locale.current.currency?.identifier ?? "USD").uppercased()
        return isValid(code) ? code : "USD"
    }

    static var code: String {
        get {
            let saved = UserDefaults.standard.string(forKey: storageKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased() ?? ""
            return isValid(saved) ? saved : deviceDefault
        }
        set {
            let normalized = newValue
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            guard isValid(normalized) else { return }
            UserDefaults.standard.set(normalized, forKey: storageKey)
        }
    }

    static func isValid(_ code: String) -> Bool {
        let normalized = code.uppercased()
        guard !normalized.isEmpty, normalized != "XXX" else { return false }
        return Locale.commonISOCurrencyCodes.contains(normalized)
    }

    /// Currency symbol using the player's locale for placement and the chosen
    /// currency for the glyph, so € and $ both look native.
    static func symbol(for code: String = CurrencyPreference.code) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale.current
        formatter.currencyCode = code
        return formatter.currencySymbol ?? code
    }

    /// Currencies offered in Settings, sorted by their localized names.
    static let options: [Option] = {
        Locale.commonISOCurrencyCodes
            .filter { $0 != "XXX" }
            .map { code in
                Option(
                    code: code,
                    name: Locale.current.localizedString(forCurrencyCode: code) ?? code
                )
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }()
}

/// Which calendar window the Dashboard summarises. Weekly is the default;
/// choosing monthly recalculates time, matches, win rate, streaks and the
/// chart over the current calendar month.
nonisolated enum DashboardPeriod {
    static let storageKey = "SmashDashboardPeriod"

    enum Period: String, CaseIterable, Identifiable {
        case weekly
        case monthly

        var id: String { rawValue }

        var label: String {
            switch self {
            case .weekly: "Weekly"
            case .monthly: "Monthly"
            }
        }

        var goalKind: GoalKind {
            switch self {
            case .weekly: .weekly
            case .monthly: .monthly
            }
        }
    }

    static var current: Period {
        get {
            UserDefaults.standard.string(forKey: storageKey)
                .flatMap(Period.init(rawValue:)) ?? .weekly
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }
}
