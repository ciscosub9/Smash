import Foundation
import SwiftData

/// Whether a money entry is money going out or coming in.
nonisolated enum MoneyKind: String, CaseIterable, Identifiable {
    case expense
    case income

    var id: String { rawValue }

    var label: String {
        switch self {
        case .expense: "Expense"
        case .income: "Income"
        }
    }

    /// Prefix used when the amount is shown in a list or summary.
    var sign: String {
        switch self {
        case .expense: "−"
        case .income: "+"
        }
    }
}

/// A badminton money entry, either an expense like coaching or shuttles, or
/// income like a tournament prize or a coaching fee.
@Model
final class WalletEntry {
    var date: Date = Date()
    /// Money is stored as integer minor units (cents) so totals and backups
    /// never pick up binary floating-point error.
    var amountMinor: Int64 = 0
    /// `expense` or `income`. Stored as a string so older records and backups
    /// default cleanly to an expense.
    var kindRaw: String = MoneyKind.expense.rawValue
    /// Display category chosen by the user, including custom categories.
    var category: String = ExpenseCategory.other.rawValue
    var notes: String?

    init(
        date: Date = Date(),
        amountMinor: Int64 = 0,
        kind: MoneyKind = .expense,
        category: String = ExpenseCategory.other.rawValue,
        notes: String? = nil
    ) {
        self.date = date
        self.amountMinor = amountMinor
        self.kindRaw = kind.rawValue
        self.category = category
        self.notes = notes
    }

    @Transient var kind: MoneyKind {
        get { MoneyKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    @Transient var isIncome: Bool { kind == .income }

    /// Decimal view of `amountMinor` for formatting, forms and calculations.
    @Transient var amount: Decimal {
        get { Self.decimal(fromMinorUnits: amountMinor) }
        set { amountMinor = Self.minorUnits(from: newValue) }
    }

    /// One billion currency units. Keeps malformed backups from creating
    /// totals that overflow when summed.
    static let maxAmountMinor: Int64 = 100_000_000_000

    static func decimal(fromMinorUnits minor: Int64) -> Decimal {
        Decimal(minor) / 100
    }

    static func minorUnits(from decimal: Decimal) -> Int64 {
        var scaled = decimal * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        let value = NSDecimalNumber(decimal: rounded).int64Value
        return min(max(value, 0), maxAmountMinor)
    }

    /// Currency symbol for the amount display, using the currency chosen in
    /// Settings and falling back to the code when no symbol is available.
    static var currencySymbol: String {
        CurrencyPreference.symbol()
    }

    static func currencyString(_ minor: Int64) -> String {
        decimal(fromMinorUnits: minor)
            .formatted(.currency(code: CurrencyPreference.code))
    }

    @Transient var categoryLabel: String {
        let trimmed = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let presetLabel: String?
        switch kind {
        case .expense:
            presetLabel = ExpenseCategory.resolve(trimmed)?.label
        case .income:
            presetLabel = IncomeCategory(rawValue: trimmed)?.label
        }
        if let presetLabel { return presetLabel }
        return trimmed.isEmpty ? Self.otherLabel(for: kind) : trimmed
    }

    static func otherLabel(for kind: MoneyKind) -> String {
        switch kind {
        case .expense: ExpenseCategory.other.label
        case .income: IncomeCategory.other.label
        }
    }
}

/// Income and expense totals for a set of wallet entries.
nonisolated struct MoneyTotals: Equatable {
    var incomeMinor: Int64 = 0
    var expenseMinor: Int64 = 0

    var netMinor: Int64 { incomeMinor - expenseMinor }

    init(entries: [WalletEntry]) {
        for entry in entries {
            switch entry.kind {
            case .income: incomeMinor += entry.amountMinor
            case .expense: expenseMinor += entry.amountMinor
            }
        }
    }
}

nonisolated enum ExpenseCategory: String, CaseIterable, Identifiable {
    // Raw values are kept from the first Expense build so any records already
    // logged keep resolving after the labels changed.
    case coaching
    case courtFee = "courtFees"
    case tournamentFee = "tournamentFees"
    case racquet
    case shuttle = "shuttles"
    case shoes
    case string = "strings"
    case grip
    case kitbag
    case apparel
    case accessories
    case other

    var id: String { rawValue }

    /// Display order in the category grid and the suggested list.
    var label: String {
        switch self {
        case .coaching: "Coaching"
        case .courtFee: "Court fee"
        case .tournamentFee: "Tournament"
        case .racquet: "Racquet"
        case .shuttle: "Shuttle"
        case .shoes: "Shoes"
        case .string: "String"
        case .grip: "Grip"
        case .kitbag: "Kitbag"
        case .apparel: "Apparel"
        case .accessories: "Accessories"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .coaching: "person.fill.checkmark"
        case .courtFee: "building.2.fill"
        case .tournamentFee: "trophy.fill"
        case .racquet: "figure.badminton"
        case .shuttle: "bird.fill"
        case .shoes: "shoeprints.fill"
        case .string: "line.3.horizontal"
        case .grip: "hand.raised.fill"
        case .kitbag: "bag.fill"
        case .apparel: "tshirt.fill"
        case .accessories: "sparkles"
        case .other: "tag.fill"
        }
    }

    /// Emoji shown on the category tiles and expense rows.
    var emoji: String {
        switch self {
        case .coaching: "🧑‍🏫"
        case .courtFee: "🏟️"
        case .tournamentFee: "🏆"
        case .racquet: "🏸"
        case .shuttle: "🪶"
        case .shoes: "👟"
        case .string: "🧵"
        case .grip: "🧤"
        case .kitbag: "🎒"
        case .apparel: "👕"
        case .accessories: "🧦"
        case .other: "🏷️"
        }
    }

    /// Matches current raw values and the combined "Grips & accessories"
    /// bucket used before Grip and Accessories were split.
    static func resolve(_ raw: String) -> ExpenseCategory? {
        if let preset = ExpenseCategory(rawValue: raw) { return preset }
        if raw == "gripsAccessories" { return .grip }
        return nil
    }

    /// Suggested categories shown when logging an expense.
    static var suggestions: [ExpenseCategory] {
        allCases.filter { $0 != .other }
    }
}

/// Money coming in, from coaching fees and tournaments to sponsorship,
/// endorsements and federation grants.
nonisolated enum IncomeCategory: String, CaseIterable, Identifiable {
    case coaching
    case tournamentPrize
    case advertisement
    /// Keeps the old `influencer` raw value so entries logged before the
    /// rename still resolve to the new label.
    case contentCreation = "influencer"
    case sponsorship
    case leagueSalary
    case federationGrant
    case endorsement
    case franchise
    case merchandise
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .coaching: "Coaching"
        case .tournamentPrize: "Tournament"
        case .advertisement: "Advertisement"
        case .contentCreation: "Content creation"
        case .sponsorship: "Sponsorship"
        case .leagueSalary: "League salary"
        case .federationGrant: "Federation grant"
        case .endorsement: "Endorsement"
        case .franchise: "Franchise"
        case .merchandise: "Merchandise"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .coaching: "person.fill.checkmark"
        case .tournamentPrize: "trophy.fill"
        case .advertisement: "megaphone.fill"
        case .contentCreation: "video.fill"
        case .sponsorship: "person.2.fill"
        case .leagueSalary: "briefcase.fill"
        case .federationGrant: "building.columns.fill"
        case .endorsement: "star.fill"
        case .franchise: "building.2.fill"
        case .merchandise: "bag.fill"
        case .other: "tag.fill"
        }
    }

    var emoji: String {
        switch self {
        case .coaching: "🧑‍🏫"
        case .tournamentPrize: "🏆"
        case .advertisement: "📣"
        case .contentCreation: "🎥"
        case .sponsorship: "🤝"
        case .leagueSalary: "💼"
        case .federationGrant: "🏛️"
        case .endorsement: "⭐️"
        case .franchise: "🏢"
        case .merchandise: "🛍️"
        case .other: "🏷️"
        }
    }

    /// Suggested categories shown when logging income.
    static var suggestions: [IncomeCategory] {
        allCases.filter { $0 != .other }
    }
}
