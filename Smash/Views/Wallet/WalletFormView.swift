import SwiftData
import SwiftUI

/// Log or edit a badminton money entry. The amount is typed on a dedicated
/// keypad, and category, date and note sit right above it so the whole entry
/// stays in reach of one hand. The Expense / Income switch picks which set of
/// categories the entry uses.
struct WalletFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WalletEntry.date, order: .reverse) private var existingEntries: [WalletEntry]

    @State private var day = Date.now
    @State private var calculator = WalletCalculator()
    @State private var kind = MoneyKind.expense
    @State private var category = ""
    @State private var notes = ""
    @State private var showCategoryPicker = false
    @State private var showValidation = false
    @State private var validationText = ""
    @State private var confirmDelete = false
    @State private var didPopulate = false
    @FocusState private var noteFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 54

    private let editing: WalletEntry?
    private let onSaved: ((Date) -> Void)?

    init(entry: WalletEntry? = nil, onSaved: ((Date) -> Void)? = nil) {
        self.editing = entry
        self.onSaved = onSaved
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            kindPicker

            ScrollView {
                VStack(spacing: 18) {
                    amountDisplay
                    noteField
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !noteFocused {
                VStack(spacing: 0) {
                    details
                        .frame(maxWidth: 420)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 8)
                        .background(.bar)

                    WalletKeypad(calculator: $calculator, onSave: save)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: noteFocused)
        .sheet(isPresented: $showCategoryPicker) {
            WalletCategoryPicker(
                kind: kind,
                category: $category,
                customNames: customCategories
            )
        }
        .alert("Missing information", isPresented: $showValidation) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(validationText)
        }
        .confirmationDialog("Delete this entry?", isPresented: $confirmDelete) {
            Button("Delete entry", role: .destructive) { deleteEntry() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the entry. It can't be undone.")
        }
        .onAppear {
            populate()
            noteFocused = false
        }
        .onDisappear { noteFocused = false }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
                    .background(.fill.tertiary, in: Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Cancel")

            Spacer()

            Text(editing == nil ? "New \(kind.label)" : "Edit \(kind.label)")
                .font(.headline)

            Spacer()

            if editing != nil {
                Button {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.red)
                        .frame(width: 38, height: 38)
                        .background(Color.red.opacity(0.14), in: Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Delete entry")
            } else {
                Color.clear
                    .frame(width: 38, height: 38)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 4)
    }

    // MARK: - Kind

    private var kindPicker: some View {
        HStack(spacing: 4) {
            ForEach(MoneyKind.allCases) { option in
                Button {
                    guard kind != option else { return }
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                        kind = option
                        category = ""
                    }
                } label: {
                    Text(option.label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(kind == option ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            kind == option ? Color.accentColor.opacity(0.18) : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(kind == option ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(4)
        .background(Color(.tertiarySystemFill), in: Capsule())
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - Amount

    private var amountDisplay: some View {
        VStack(spacing: 4) {
            Text("Amount")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if !calculator.isError {
                    Text(WalletEntry.currencySymbol)
                        .font(.system(size: amountSize, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Text(calculator.screenText)
                    .font(.system(size: amountSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(calculator.isZero ? .secondary : .primary)
                    .contentTransition(.numericText())
            }
            .minimumScaleFactor(0.35)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: calculator)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(amountAccessibilityLabel))
    }

    private var amountAccessibilityLabel: String {
        if calculator.isError { return "Amount, error" }
        if calculator.pendingOperation != nil {
            return "Amount, \(calculator.screenText)"
        }
        return "Amount, \(WalletEntry.currencyString(calculator.amountMinor))"
    }

    // MARK: - Category and date

    private var details: some View {
        HStack(spacing: 10) {
            WalletDateChip(date: $day)

            Spacer(minLength: 4)

            Button {
                showCategoryPicker = true
            } label: {
                HStack(spacing: 7) {
                    if category.isEmpty {
                        Image(systemName: "tag")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(MoneyCategoryStyle.emoji(for: category, kind: kind))
                    }

                    Text(categoryLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(category.isEmpty ? Color.secondary : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(categoryTint, in: Capsule())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(category.isEmpty ? "Category, none selected" : "Category, \(categoryLabel)")
            .accessibilityHint("Choose a category")
        }
        .frame(height: 44)
    }

    private var categoryTint: Color {
        category.isEmpty
            ? Color(.tertiarySystemFill)
            : MoneyCategoryStyle.tint(for: category, kind: kind).opacity(0.18)
    }

    // MARK: - Note

    private var noteField: some View {
        HStack(alignment: .top, spacing: 10) {
            if !notes.isEmpty || noteFocused {
                Image(systemName: "text.alignleft")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 1)
            }

            ZStack(alignment: .leading) {
                if notes.isEmpty && !noteFocused {
                    Text("Note (optional)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .allowsHitTesting(false)
                }

                TextField("", text: $notes, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(1...4)
                    .focused($noteFocused)
                    .submitLabel(.done)
                    .onSubmit { noteFocused = false }
            }

            if noteFocused {
                Button("Done") { noteFocused = false }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(width: 72)
                    .background(Color.accentColor.opacity(0.16), in: Capsule())
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Done editing note")
            } else if !notes.isEmpty {
                Button {
                    notes = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear note")
            }
        }
        .padding(14)
        .background(
            .background.secondary,
            in: RoundedRectangle(cornerRadius: SmashRadius.tile, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: SmashRadius.tile, style: .continuous)
                .stroke(.separator.opacity(0.35), lineWidth: 0.5)
        }
        .frame(maxWidth: 300)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Data

    private var categoryLabel: String {
        if let preset = MoneyCategoryStyle.label(for: category, kind: kind) {
            return preset
        }
        let trimmed = category.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Category" : trimmed
    }

    private var customCategories: [String] {
        let builtInLabels: Set<String>
        switch kind {
        case .expense:
            builtInLabels = Set(ExpenseCategory.allCases.map(\.label))
        case .income:
            builtInLabels = Set(IncomeCategory.allCases.map(\.label))
        }

        let names = existingEntries
            .filter { $0.kind == kind }
            .map(\.categoryLabel)
            .filter {
                !builtInLabels.contains($0)
                    && MoneyCategoryStyle.label(for: $0, kind: kind) == nil
            }
        var seen = Set<String>()
        var result = names
            .filter { seen.insert($0.lowercased()).inserted }
            .sorted()

        // Keep the currently selected custom category in the grid even before
        // the entry has been saved.
        if !category.isEmpty,
           !builtInLabels.contains(category),
           MoneyCategoryStyle.label(for: category, kind: kind) == nil,
           seen.insert(category.lowercased()).inserted {
            result.append(category)
            result.sort()
        }
        return result
    }

    private func populate() {
        guard !didPopulate, let editing else { return }
        didPopulate = true
        kind = editing.kind
        day = editing.date
        calculator = WalletCalculator(minorUnits: editing.amountMinor)
        let existing = editing.category.trimmingCharacters(in: .whitespacesAndNewlines)
        category = existing
        notes = editing.notes ?? ""
    }

    private func save() {
        calculator.evaluate()
        let amountMinor = calculator.amountMinor
        guard amountMinor > 0 else {
            validationText = calculator.isError
                ? "That calculation can't be saved. Clear it and try again."
                : "The amount needs to be more than zero."
            showValidation = true
            return
        }

        let resolved = category.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolved.isEmpty else {
            validationText = "Choose or enter a category."
            showValidation = true
            return
        }

        let entry = editing ?? WalletEntry()
        entry.date = day
        entry.amountMinor = amountMinor
        entry.kind = kind
        entry.category = resolved
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.notes = trimmedNotes.isEmpty ? nil : trimmedNotes
        if editing == nil { context.insert(entry) }
        onSaved?(day)
        dismiss()
    }

    private func deleteEntry() {
        guard let editing else { return }
        context.delete(editing)
        dismiss()
    }
}

/// A 44-point date chip that matches the category chip. Tapping it opens a
/// calendar sheet that closes as soon as a day is picked.
private struct WalletDateChip: View {
    @Binding var date: Date

    @State private var draft = Date.now
    @State private var showingCalendar = false

    var body: some View {
        Button {
            draft = date
            showingCalendar = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(AppFormat.date(date))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Date, \(AppFormat.date(date))")
        .accessibilityHint("Choose a date")
        .sheet(isPresented: $showingCalendar) {
            NavigationStack {
                ScrollView {
                    DatePicker(
                        "Date",
                        selection: $draft,
                        in: ...Date.now,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(20)
                }
                .navigationTitle("Date")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingCalendar = false }
                    }
                }
                .onChange(of: draft) { _, newValue in
                    date = newValue
                    showingCalendar = false
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}
