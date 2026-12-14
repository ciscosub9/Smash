import SwiftUI

/// Colour and emoji for a money category. Preset categories have a fixed
/// hue; custom names get a stable hue from their letters so the same category
/// looks the same every time it appears.
enum MoneyCategoryStyle {
    private static let customTints: [Color] = [
        .blue, .teal, .indigo, .purple, .pink, .orange, .green, .cyan, .mint
    ]

    static func label(for category: String, kind: MoneyKind) -> String? {
        switch kind {
        case .expense: ExpenseCategory.resolve(category)?.label
        case .income: IncomeCategory(rawValue: category)?.label
        }
    }

    static func emoji(for category: String, kind: MoneyKind) -> String {
        switch kind {
        case .expense: ExpenseCategory.resolve(category)?.emoji ?? "🏷️"
        case .income: IncomeCategory(rawValue: category)?.emoji ?? "🏷️"
        }
    }

    static func tint(for category: String, kind: MoneyKind) -> Color {
        switch kind {
        case .expense:
            if let preset = ExpenseCategory.resolve(category) { return preset.tint }
        case .income:
            if let preset = IncomeCategory(rawValue: category) { return preset.tint }
        }
        let scalarTotal = category.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return customTints[scalarTotal % customTints.count]
    }
}

extension ExpenseCategory {
    var tint: Color {
        switch self {
        case .coaching: .blue
        case .courtFee: .purple
        case .tournamentFee: .yellow
        case .racquet: .green
        case .shuttle: .teal
        case .shoes: .orange
        case .string: .indigo
        case .grip: .pink
        case .kitbag: .brown
        case .apparel: .mint
        case .accessories: .cyan
        case .other: .gray
        }
    }
}

extension IncomeCategory {
    var tint: Color {
        switch self {
        case .coaching: .blue
        case .tournamentPrize: .yellow
        case .advertisement: .orange
        case .contentCreation: .purple
        case .sponsorship: .green
        case .leagueSalary: .teal
        case .federationGrant: .brown
        case .endorsement: .indigo
        case .franchise: .cyan
        case .merchandise: .red
        case .other: .gray
        }
    }
}

/// A grid of emoji category tiles, plus any custom categories already used in
/// the log and a tile that adds a new one.
struct WalletCategoryPicker: View {
    let kind: MoneyKind
    @Binding var category: String
    let customNames: [String]

    @Environment(\.dismiss) private var dismiss
    @State private var showNewCategory = false
    @State private var newCategoryName = ""
    @ScaledMetric(relativeTo: .title) private var emojiSize: CGFloat = 30

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 12),
        count: 3
    )

    private struct Preset: Identifiable {
        let raw: String
        let label: String
        let emoji: String
        let tint: Color

        var id: String { raw }
    }

    private var presets: [Preset] {
        switch kind {
        case .expense:
            ExpenseCategory.allCases.map {
                Preset(raw: $0.rawValue, label: $0.label, emoji: $0.emoji, tint: $0.tint)
            }
        case .income:
            IncomeCategory.allCases.map {
                Preset(raw: $0.rawValue, label: $0.label, emoji: $0.emoji, tint: $0.tint)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(presets) { preset in
                        tile(
                            emoji: preset.emoji,
                            name: preset.label,
                            tint: preset.tint,
                            isSelected: category == preset.raw
                        ) {
                            category = preset.raw
                            dismiss()
                        }
                    }

                    ForEach(customNames, id: \.self) { name in
                        tile(
                            emoji: MoneyCategoryStyle.emoji(for: name, kind: kind),
                            name: name,
                            tint: MoneyCategoryStyle.tint(for: name, kind: kind),
                            isSelected: category == name
                        ) {
                            category = name
                            dismiss()
                        }
                    }

                    newCategoryTile
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .alert("New category", isPresented: $showNewCategory) {
                TextField("Category name", text: $newCategoryName)
                    .textInputAutocapitalization(.words)
                Button("Cancel", role: .cancel) {}
                Button("Add") { addCategory() }
            } message: {
                Text("Use a short name, like Grip tape or Club fee.")
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var newCategoryTile: some View {
        Button {
            newCategoryName = ""
            showNewCategory = true
        } label: {
            VStack(spacing: 7) {
                Image(systemName: "plus")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(.secondary)
                Text("New")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 88)
            .padding(.horizontal, 8)
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        .secondary.opacity(0.4),
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("New category")
    }

    private func tile(
        emoji: String,
        name: String,
        tint: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Text(emoji)
                    .font(.system(size: emojiSize))
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 88)
            .padding(.horizontal, 8)
            .background(
                tint.opacity(isSelected ? 0.30 : 0.15),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(tint.opacity(isSelected ? 0.9 : 0), lineWidth: 2)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(isSelected ? "\(name), selected" : name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func addCategory() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        category = trimmed
        dismiss()
    }
}
