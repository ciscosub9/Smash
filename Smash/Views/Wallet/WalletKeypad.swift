import SwiftUI

/// The expense keypad. Digits, a decimal point, modulo and the four
/// calculator operations feed an `WalletCalculator`, so a total like
/// 45.50 + 12 can be worked out before it is saved. The checkmark saves the
/// evaluated amount.
struct WalletKeypad: View {
    @Binding var calculator: WalletCalculator
    let onSave: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var operationSize: CGFloat = 27
    @ScaledMetric(relativeTo: .title) private var clearSize: CGFloat = 22
    @ScaledMetric(relativeTo: .title) private var keySize: CGFloat = 26

    private enum Key: Identifiable {
        case digit(Int)
        case decimal
        case operation(WalletCalculator.Operation)
        case delete
        case clear
        case modulo
        case equals
        case save

        var id: String {
            switch self {
            case .digit(let value): "digit-\(value)"
            case .decimal: "decimal"
            case .operation(let operation): "operation-\(operation.rawValue)"
            case .delete: "delete"
            case .clear: "clear"
            case .modulo: "modulo"
            case .equals: "equals"
            case .save: "save"
            }
        }
    }

    private let rows: [[Key]] = [
        [.delete, .clear, .modulo, .operation(.divide)],
        [.digit(1), .digit(2), .digit(3), .operation(.multiply)],
        [.digit(4), .digit(5), .digit(6), .operation(.subtract)],
        [.digit(7), .digit(8), .digit(9), .operation(.add)],
        [.digit(0), .decimal, .equals, .save],
    ]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(spacing: 8) {
                    ForEach(rows[index]) { key in
                        button(for: key)
                    }
                }
            }
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(.bar, ignoresSafeAreaEdges: .bottom)
        .sensoryFeedback(.selection, trigger: calculator)
    }

    @ViewBuilder
    private func button(for key: Key) -> some View {
        switch key {
        case .digit(let value):
            Button {
                calculator.appendDigit(value)
            } label: {
                keyLabel(Text("\(value)"))
            }
            .buttonStyle(KeyButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(Text("\(value)"))

        case .decimal:
            Button {
                calculator.appendDecimal()
            } label: {
                keyLabel(Text("."))
            }
            .buttonStyle(KeyButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("Decimal point")

        case .operation(let operation):
            let isActive = calculator.pendingOperation == operation
            Button {
                calculator.setOperation(operation)
            } label: {
                keyLabel(
                    Text(operation.rawValue)
                        .font(.system(size: operationSize, weight: .semibold, design: .rounded)),
                    look: .operation(isActive)
                )
            }
            .buttonStyle(KeyButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(Text(accessibilityName(for: operation)))
            .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)

        case .delete:
            Button {
                calculator.deleteLast()
            } label: {
                keyLabel(
                    Image(systemName: "delete.left")
                        .font(.title2.weight(.medium))
                )
            }
            .buttonStyle(KeyButtonStyle(reduceMotion: reduceMotion))
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                    calculator.clear()
                }
            )
            .accessibilityLabel("Delete last digit")
            .accessibilityHint("Touch and hold to clear the amount")

        case .clear:
            Button {
                calculator.clear()
            } label: {
                keyLabel(
                    Text("AC")
                        .font(.system(size: clearSize, weight: .semibold, design: .rounded))
                )
            }
            .buttonStyle(KeyButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("Clear amount")

        case .modulo:
            Button {
                calculator.setOperation(.modulo)
            } label: {
                keyLabel(Text("%"))
            }
            .buttonStyle(KeyButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("Modulo")

        case .equals:
            Button {
                calculator.evaluate()
            } label: {
                keyLabel(Text("="), look: .equals)
            }
            .buttonStyle(KeyButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("Equals")

        case .save:
            Button(action: onSave) {
                Image(systemName: "checkmark")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.black.opacity(0.85))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(
                        Color.accentColor,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(KeyButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel("Save entry")
        }
    }

    private func accessibilityName(for operation: WalletCalculator.Operation) -> String {
        switch operation {
        case .add: "Plus"
        case .subtract: "Minus"
        case .multiply: "Multiply"
        case .divide: "Divide"
        case .modulo: "Modulo"
        }
    }

    private enum KeyLook {
        case neutral
        case operation(Bool)
        case equals

        var background: AnyShapeStyle {
            switch self {
            case .neutral:
                AnyShapeStyle(Color(.tertiarySystemFill))
            case .operation(let active):
                active
                    ? AnyShapeStyle(Color.accentColor)
                    : AnyShapeStyle(Color.accentColor.opacity(0.18))
            case .equals:
                AnyShapeStyle(Color(.secondarySystemFill))
            }
        }

        var foreground: Color {
            switch self {
            case .neutral, .equals: .primary
            case .operation(let active): active ? .white : .accentColor
            }
        }
    }

    private func keyLabel(_ content: some View, look: KeyLook = .neutral) -> some View {
        content
            .font(.system(size: keySize, weight: .medium, design: .rounded))
            .foregroundStyle(look.foreground)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                look.background,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// Press feedback without the full card scale, so a fast keypad run doesn't
    /// look like the whole key grid is bouncing.
    private struct KeyButtonStyle: ButtonStyle {
        let reduceMotion: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .opacity(configuration.isPressed ? 0.65 : 1)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.12),
                    value: configuration.isPressed
                )
        }
    }
}
