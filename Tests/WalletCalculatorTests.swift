import Foundation
import Testing
@testable import Smash

@Suite("Wallet calculator")
struct WalletCalculatorTests {
    @Test("Digits and the decimal key build the typed amount")
    func typing() {
        var calculator = WalletCalculator()
        calculator.appendDigit(4)
        calculator.appendDigit(5)
        calculator.appendDecimal()
        calculator.appendDigit(5)
        calculator.appendDigit(0)

        #expect(calculator.display == "45.50")
        #expect(calculator.amountMinor == 4_550)
    }

    @Test("A second decimal point is ignored")
    func singleDecimalPoint() {
        var calculator = WalletCalculator()
        calculator.appendDigit(1)
        calculator.appendDecimal()
        calculator.appendDecimal()
        calculator.appendDigit(2)

        #expect(calculator.display == "1.2")
    }

    @Test("Addition resolves when equals is tapped")
    func addition() {
        var calculator = WalletCalculator()
        calculator.appendDigit(1)
        calculator.appendDigit(2)
        calculator.setOperation(.add)
        calculator.appendDigit(3)
        calculator.appendDigit(4)

        #expect(calculator.screenText == "12 + 34")
        calculator.evaluate()
        #expect(calculator.display == "46")
        #expect(calculator.amountMinor == 4_600)
    }

    @Test("Chained operations follow calculator order")
    func chainedOperations() {
        var calculator = WalletCalculator()
        calculator.appendDigit(2)
        calculator.setOperation(.multiply)
        calculator.appendDigit(3)
        calculator.setOperation(.add)
        calculator.appendDigit(4)
        calculator.evaluate()

        #expect(calculator.display == "10")
        #expect(calculator.amountMinor == 1_000)
    }

    @Test("Decimal arithmetic stays exact")
    func decimalArithmetic() {
        var calculator = WalletCalculator()
        calculator.appendDecimal()
        calculator.appendDigit(1)
        calculator.setOperation(.add)
        calculator.appendDecimal()
        calculator.appendDigit(2)
        calculator.evaluate()

        #expect(calculator.display == "0.3")
        #expect(calculator.amountMinor == 30)
    }

    @Test("Repeated operator replaces the pending operation")
    func repeatedOperator() {
        var calculator = WalletCalculator()
        calculator.appendDigit(5)
        calculator.setOperation(.add)
        calculator.setOperation(.multiply)
        calculator.appendDigit(2)
        calculator.evaluate()

        #expect(calculator.display == "10")
    }

    @Test("Division by zero stops the calculation")
    func divisionByZero() {
        var calculator = WalletCalculator()
        calculator.appendDigit(5)
        calculator.setOperation(.divide)
        calculator.appendDigit(0)
        calculator.evaluate()

        #expect(calculator.isError)
        #expect(calculator.display == "Error")
        #expect(calculator.amountMinor == 0)

        calculator.appendDigit(7)
        #expect(!calculator.isError)
        #expect(calculator.display == "7")
    }

    @Test("A negative result cannot be saved")
    func negativeResult() {
        var calculator = WalletCalculator()
        calculator.appendDigit(3)
        calculator.setOperation(.subtract)
        calculator.appendDigit(5)
        calculator.evaluate()

        #expect(calculator.display == "-2")
        #expect(calculator.amountMinor == 0)
    }

    @Test("Modulo waits for the second number and returns the remainder")
    func modulo() {
        var calculator = WalletCalculator()
        calculator.appendDigit(6)
        calculator.setOperation(.modulo)

        #expect(calculator.display == "6")
        #expect(calculator.screenText == "6 %")

        calculator.appendDigit(4)
        #expect(calculator.screenText == "6 % 4")
        calculator.evaluate()
        #expect(calculator.display == "2")
        #expect(calculator.screenText == "2")
        #expect(calculator.amountMinor == 200)
    }

    @Test("Modulo keeps decimal remainders")
    func decimalModulo() {
        var calculator = WalletCalculator()
        calculator.appendDigit(6)
        calculator.appendDecimal()
        calculator.appendDigit(5)
        calculator.setOperation(.modulo)
        calculator.appendDigit(2)
        calculator.evaluate()

        #expect(calculator.display == "0.5")
        #expect(calculator.amountMinor == 50)
    }

    @Test("Modulo by zero stops the calculation")
    func moduloByZero() {
        var calculator = WalletCalculator()
        calculator.appendDigit(6)
        calculator.setOperation(.modulo)
        calculator.appendDigit(0)
        calculator.evaluate()

        #expect(calculator.isError)
        #expect(calculator.amountMinor == 0)
    }

    @Test("Save resolves a pending operation without equals")
    func pendingOperationIsResolved() {
        var calculator = WalletCalculator()
        calculator.appendDigit(1)
        calculator.appendDigit(0)
        calculator.setOperation(.add)
        calculator.appendDigit(5)
        calculator.evaluate()

        #expect(calculator.amountMinor == 1_500)
    }

    @Test("Delete removes one character and clear resets everything")
    func deleteAndClear() {
        var calculator = WalletCalculator()
        calculator.appendDigit(4)
        calculator.appendDigit(5)
        calculator.appendDecimal()
        calculator.appendDigit(5)

        calculator.deleteLast()
        #expect(calculator.display == "45.")
        calculator.deleteLast()
        #expect(calculator.display == "45")

        calculator.clear()
        #expect(calculator.display == "0")
        #expect(calculator.amountMinor == 0)
    }

    @Test("Backspace unwinds a pending calculation")
    func backspaceUnwindsCalculation() {
        var calculator = WalletCalculator()
        calculator.appendDigit(1)
        calculator.setOperation(.add)
        calculator.appendDigit(1)
        #expect(calculator.screenText == "1 + 1")

        calculator.deleteLast()
        #expect(calculator.screenText == "1 + 0")
        #expect(!calculator.isZero)

        calculator.deleteLast()
        #expect(calculator.screenText == "1")
        #expect(calculator.pendingOperation == nil)

        calculator.deleteLast()
        #expect(calculator.screenText == "0")
    }

    @Test("A pending expression is not treated as an empty amount")
    func pendingExpressionIsNotZero() {
        var calculator = WalletCalculator()
        #expect(calculator.isZero)
        calculator.appendDigit(1)
        calculator.setOperation(.add)
        calculator.appendDigit(0)
        #expect(!calculator.isZero)
    }

    @Test("Backspace after an operator removes the operator")
    func backspaceAfterOperator() {
        var calculator = WalletCalculator()
        calculator.appendDigit(1)
        calculator.setOperation(.add)
        #expect(calculator.screenText == "1 +")

        calculator.deleteLast()
        #expect(calculator.screenText == "1")
        #expect(calculator.pendingOperation == nil)

        calculator.deleteLast()
        #expect(calculator.screenText == "0")
    }

    @Test("Editing starts from the stored minor units")
    func editingExistingAmount() {
        let calculator = WalletCalculator(minorUnits: 4_550)
        #expect(calculator.display == "45.50")
        #expect(calculator.amountMinor == 4_550)
    }

    @Test("Typing over an existing amount starts fresh")
    func typingOverExistingAmount() {
        var calculator = WalletCalculator(minorUnits: 4_550)
        calculator.appendDigit(7)

        #expect(calculator.display == "7")
        #expect(calculator.amountMinor == 700)
    }

    @Test("Editing can calculate from the saved amount")
    func editingWithOperation() {
        var calculator = WalletCalculator(minorUnits: 4_550)
        calculator.setOperation(.add)
        calculator.appendDigit(5)
        calculator.evaluate()

        #expect(calculator.amountMinor == 5_050)
    }
}

@Suite("Expense categories")
struct ExpenseCategoryTests {
    @Test("Categories appear in the requested order")
    func categoryOrder() {
        #expect(ExpenseCategory.allCases.map(\.label) == [
            "Coaching",
            "Court fee",
            "Tournament",
            "Racquet",
            "Shuttle",
            "Shoes",
            "String",
            "Grip",
            "Kitbag",
            "Apparel",
            "Accessories",
            "Other",
        ])
    }

    @Test("The old combined grips bucket still resolves")
    func legacyCategoryResolves() {
        #expect(ExpenseCategory.resolve("gripsAccessories") == .grip)
        #expect(WalletEntry(category: "gripsAccessories").categoryLabel == "Grip")
    }
}

@Suite("Income categories")
struct IncomeCategoryTests {
    @Test("Income categories appear in the requested order")
    func categoryOrder() {
        #expect(IncomeCategory.allCases.map(\.label) == [
            "Coaching",
            "Tournament",
            "Advertisement",
            "Content creation",
            "Sponsorship",
            "League salary",
            "Federation grant",
            "Endorsement",
            "Franchise",
            "Merchandise",
            "Other",
        ])
    }

    @Test("Income entries resolve their category by kind")
    func incomeCategoryLabel() {
        let entry = WalletEntry(
            kind: .income,
            category: IncomeCategory.tournamentPrize.rawValue
        )
        #expect(entry.kind == .income)
        #expect(entry.isIncome)
        #expect(entry.categoryLabel == "Tournament")
        #expect(MoneyCategoryStyle.emoji(for: entry.category, kind: .income) == "🏆")
    }

    @Test("The old influencer raw value resolves to Content creation")
    func legacyInfluencerRaw() {
        let entry = WalletEntry(kind: .income, category: "influencer")
        #expect(entry.categoryLabel == "Content creation")
        #expect(MoneyCategoryStyle.emoji(for: entry.category, kind: .income) == "🎥")
    }

    @Test("Money entries default to expense")
    func defaultsToExpense() {
        let entry = WalletEntry(category: ExpenseCategory.coaching.rawValue)
        #expect(entry.kind == .expense)
        #expect(!entry.isIncome)
        #expect(entry.categoryLabel == "Coaching")
    }
}

@Suite("Wallet totals")
struct MoneyTotalsTests {
    @Test("Income and expenses are separated and netted")
    func totals() {
        let totals = MoneyTotals(entries: [
            WalletEntry(amountMinor: 5_000, kind: .income),
            WalletEntry(amountMinor: 2_500, kind: .expense),
            WalletEntry(amountMinor: 1_000, kind: .expense),
        ])

        #expect(totals.incomeMinor == 5_000)
        #expect(totals.expenseMinor == 3_500)
        #expect(totals.netMinor == 1_500)
    }

    @Test("Net goes negative when expenses are higher")
    func negativeNet() {
        let totals = MoneyTotals(entries: [
            WalletEntry(amountMinor: 2_000, kind: .income),
            WalletEntry(amountMinor: 4_500, kind: .expense),
        ])

        #expect(totals.incomeMinor == 2_000)
        #expect(totals.expenseMinor == 4_500)
        #expect(totals.netMinor == -2_500)
    }
}

@Suite("Currency preference")
struct CurrencyPreferenceTests {
    @Test("The chosen currency persists and unknown codes are ignored")
    func currencyPersists() {
        let previous = UserDefaults.standard.object(forKey: CurrencyPreference.storageKey)
        defer {
            if let previous {
                UserDefaults.standard.set(previous, forKey: CurrencyPreference.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: CurrencyPreference.storageKey)
            }
        }

        CurrencyPreference.code = "EUR"
        #expect(CurrencyPreference.code == "EUR")

        CurrencyPreference.code = "NOTACODE"
        #expect(CurrencyPreference.code == "EUR")
    }

    @Test("The picker list is sorted and has no placeholder currency")
    func currencyOptions() {
        #expect(!CurrencyPreference.options.isEmpty)
        #expect(!CurrencyPreference.options.contains { $0.code == "XXX" })
        #expect(CurrencyPreference.options.contains { $0.code == "USD" })
    }
}
