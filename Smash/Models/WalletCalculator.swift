import Foundation

/// Calculator-style money entry for the expense keypad. The typed expression
/// stays in decimal strings and is converted to minor units only when the form
/// saves, so no digit ever passes through binary floating point.
nonisolated struct WalletCalculator: Equatable {
    enum Operation: String, CaseIterable, Equatable {
        case add = "+"
        case subtract = "−"
        case multiply = "×"
        case divide = "÷"
        case modulo = "%"

        func apply(_ lhs: Decimal, _ rhs: Decimal) -> Decimal? {
            switch self {
            case .add: return lhs + rhs
            case .subtract: return lhs - rhs
            case .multiply: return lhs * rhs
            case .divide: return rhs == 0 ? nil : lhs / rhs
            case .modulo:
                guard rhs != 0 else { return nil }
                // Truncate toward zero, so the remainder keeps the sign of
                // the left-hand value like the standard modulo operation.
                let quotient = lhs / rhs
                var value = quotient
                var rounded = Decimal()
                NSDecimalRound(&rounded, &value, 0, quotient < 0 ? .up : .down)
                return lhs - rounded * rhs
            }
        }
    }

    /// The current number as typed, for example "45.5" or "4550".
    private(set) var entry = "0"
    /// Left-hand side of a pending calculation.
    private(set) var accumulator: Decimal?
    private(set) var pendingOperation: Operation?
    /// Small line of context above the amount, such as "45.5 +".
    private(set) var expression = ""
    private(set) var isError = false

    private var awaitingOperand = false
    private var justEvaluated = false
    /// Editing an existing expense starts from its saved amount. The first
    /// digit or decimal should replace it rather than append to its cents.
    private var startsFreshOnInput = false

    private static let maxIntegerDigits = 9
    private static let maxFractionDigits = 2

    init() {}

    init(minorUnits: Int64) {
        entry = Self.string(
            from: WalletEntry.decimal(fromMinorUnits: minorUnits),
            minimumFractionDigits: 2
        )
        startsFreshOnInput = true
    }

    /// Text for the large amount display.
    var display: String {
        isError ? "Error" : entry
    }

    /// The big line on screen. While a calculation is pending it shows the
    /// expression itself, so the numbers and the calculation live in the same
    /// display instead of a separate tape.
    var screenText: String {
        if isError { return "Error" }
        if pendingOperation != nil, !expression.isEmpty { return expression }
        return entry
    }

    var isZero: Bool {
        !isError && pendingOperation == nil && (entry == "0" || entry == "0.")
    }

    /// Saved value for the current number. Call `evaluate()` first if an
    /// operation is still pending.
    var amountMinor: Int64 {
        guard !isError, let value = Decimal(string: entry), value > 0 else { return 0 }
        return WalletEntry.minorUnits(from: value)
    }

    // MARK: - Entry

    mutating func appendDigit(_ digit: Int) {
        guard (0...9).contains(digit) else { return }
        prepareForInput()

        if entry == "0" {
            guard digit != 0 else { return }
            entry = String(digit)
        } else if entry == "-0" {
            entry = "-\(digit)"
        } else if entry.contains(".") {
            guard fractionDigits < Self.maxFractionDigits else { return }
            entry.append(String(digit))
        } else {
            guard integerDigits < Self.maxIntegerDigits else { return }
            entry.append(String(digit))
        }
        syncExpression()
    }

    mutating func appendDecimal() {
        prepareForInput()
        guard !entry.contains(".") else { return }
        entry.append(".")
        syncExpression()
    }

    mutating func deleteLast() {
        if isError {
            reset()
            return
        }
        startsFreshOnInput = false
        if justEvaluated {
            justEvaluated = false
            expression = ""
        }

        // If the right-hand side is already empty, the next backspace removes
        // the pending operator and brings the left-hand value back. Pressing it
        // again then deletes digits from that value, so backspace always does
        // something until the display reaches zero.
        if let left = accumulator, pendingOperation != nil {
            if awaitingOperand || entry == "0" || entry == "0." {
                entry = Self.string(from: left)
                accumulator = nil
                pendingOperation = nil
                expression = ""
                awaitingOperand = false
                return
            }
        }

        if entry.count > 1 {
            entry.removeLast()
            if entry == "-" || entry.isEmpty { entry = "0" }
        } else {
            entry = "0"
        }
        syncExpression()
    }

    mutating func clear() {
        reset()
    }

    // MARK: - Arithmetic

    mutating func setOperation(_ operation: Operation) {
        guard !isError else { return }
        startsFreshOnInput = false
        let current = decimalEntry

        if let pending = pendingOperation, let left = accumulator {
            if awaitingOperand {
                // Operator tapped twice: replace it rather than repeating the
                // left-hand value as the second operand.
                pendingOperation = operation
                expression = "\(Self.string(from: left)) \(operation.rawValue)"
                return
            }
            guard let result = pending.apply(left, current) else {
                fail()
                return
            }
            accumulator = result
            entry = Self.string(from: result)
        } else {
            accumulator = current
        }

        pendingOperation = operation
        awaitingOperand = true
        justEvaluated = false
        if let accumulator {
            expression = "\(Self.string(from: accumulator)) \(operation.rawValue)"
        }
    }

    /// Resolves the pending operation, if any. Safe to call when the player
    /// taps save without first tapping equals.
    mutating func evaluate() {
        guard !isError else { return }
        startsFreshOnInput = false
        guard let pending = pendingOperation, let left = accumulator else {
            justEvaluated = true
            return
        }

        let right = decimalEntry
        expression = "\(Self.string(from: left)) \(pending.rawValue) \(Self.string(from: right)) ="
        guard let result = pending.apply(left, right) else {
            fail()
            return
        }

        entry = Self.string(from: result)
        accumulator = nil
        pendingOperation = nil
        awaitingOperand = false
        justEvaluated = true
    }

    // MARK: - Private

    private var decimalEntry: Decimal {
        Decimal(string: entry) ?? 0
    }

    private var integerDigits: Int {
        let whole = entry.split(separator: ".", omittingEmptySubsequences: false).first ?? ""
        return whole.filter(\.isNumber).count
    }

    private var fractionDigits: Int {
        guard let dot = entry.firstIndex(of: ".") else { return 0 }
        return entry[entry.index(after: dot)...].filter(\.isNumber).count
    }

    private mutating func prepareForInput() {
        if isError { reset() }
        if justEvaluated { reset() }
        if startsFreshOnInput { reset() }
        if pendingOperation != nil && awaitingOperand {
            entry = "0"
            awaitingOperand = false
        }
    }

    private mutating func syncExpression() {
        guard let left = accumulator,
              let operation = pendingOperation,
              !awaitingOperand else { return }
        expression = "\(Self.string(from: left)) \(operation.rawValue) \(entry)"
    }

    private mutating func fail() {
        reset()
        isError = true
        expression = "Can't divide by zero"
    }

    private mutating func reset() {
        entry = "0"
        accumulator = nil
        pendingOperation = nil
        expression = ""
        isError = false
        awaitingOperand = false
        justEvaluated = false
        startsFreshOnInput = false
    }

    /// Rounds a result to cents and prints it without grouping separators, so
    /// the keypad can keep editing it as a plain string.
    static func string(from value: Decimal, minimumFractionDigits: Int = 0) -> String {
        var scaled = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 2, .plain)

        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = minimumFractionDigits
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSDecimalNumber(decimal: rounded)) ?? "0"
    }
}
