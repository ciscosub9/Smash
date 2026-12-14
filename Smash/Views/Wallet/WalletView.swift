import SwiftUI
import SwiftData

/// Badminton wallet. Expenses and income share one list and one set of
/// totals, kept separate from sessions so court time and money never mix.
struct WalletView: View {
    @Environment(\.modelContext) private var context
    @Environment(CalendarClock.self) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var emptyIconSize: CGFloat = 42
    @Query(sort: \WalletEntry.date, order: .reverse) private var walletEntries: [WalletEntry]

    @State private var showAdd = ProcessInfo.processInfo.arguments.contains("-addWalletEntry")
    @State private var editing: WalletEntry?
    @State private var itemToDelete: WalletEntry?
    @State private var period: Period = .month

    enum Period: String, CaseIterable, Identifiable {
        case month = "This month"
        case all = "All time"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            Group {
                if walletEntries.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            summaryCard
                            periodPicker
                            ForEach(groupedEntries, id: \.title) { group in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(group.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    ForEach(group.entries) { entry in
                                        Button { editing = entry } label: {
                                            WalletRow(entry: entry)
                                        }
                                        .buttonStyle(PressableStyle())
                                        .contextMenu {
                                            Button { editing = entry } label: {
                                                Label("Edit", systemImage: "pencil")
                                            }
                                            Button(role: .destructive) { itemToDelete = entry } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding()
                    }
                    .background(Color(.systemGroupedBackground))
                    .safeAreaInset(edge: .bottom) {
                        Color.clear.frame(height: 76)
                    }
                }
            }
            .navigationTitle("Wallet")
            .navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottomTrailing) {
                Button { showAdd = true } label: {
                    AddButtonLabel()
                        .accessibilityLabel("Add entry")
                }
                .buttonStyle(PressableStyle())
                .padding(.trailing, 20)
                .padding(.bottom, 16)
            }
            .sheet(isPresented: $showAdd) {
                WalletFormView(onSaved: handleSaved)
            }
            .sheet(item: $editing) { entry in
                WalletFormView(entry: entry, onSaved: handleSaved)
            }
            .confirmationDialog("Delete this entry?", isPresented: Binding(
                get: { itemToDelete != nil },
                set: { if !$0 { itemToDelete = nil } }
            ), presenting: itemToDelete) { entry in
                Button("Delete entry", role: .destructive) {
                    context.delete(entry)
                    itemToDelete = nil
                }
                Button("Cancel", role: .cancel) { itemToDelete = nil }
            } message: { _ in
                Text("This removes the entry. It can't be undone.")
            }
        }
    }

    private var filteredEntries: [WalletEntry] {
        switch period {
        case .all: return walletEntries
        case .month:
            guard let interval = Calendar.current.dateInterval(of: .month, for: clock.date) else { return walletEntries }
            return walletEntries.filter { interval.contains($0.date) }
        }
    }

    /// A backdated entry can fall outside the current "This month" window.
    /// Switch to All time after saving so the new entry is actually visible.
    private func handleSaved(_ date: Date) {
        guard period == .month,
              let interval = Calendar.current.dateInterval(of: .month, for: clock.date),
              !interval.contains(date) else { return }
        period = .all
    }

    private var summaryCard: some View {
        let totals = MoneyTotals(entries: filteredEntries)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(period == .month ? "Net this month" : "Net all time")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(filteredEntries.count) entr\(filteredEntries.count == 1 ? "y" : "ies")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(WalletEntry.currencyString(totals.netMinor))
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(totals.netMinor > 0 ? SmashColor.winText : totals.netMinor < 0 ? SmashColor.lossText : .primary)
            HStack(spacing: 8) {
                totalChip(title: "Income", minor: totals.incomeMinor, kind: .income)
                totalChip(title: "Expenses", minor: totals.expenseMinor, kind: .expense)
            }
            if !categoryTotals.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categoryTotals) { item in
                            HStack(spacing: 6) {
                                Text(item.emoji)
                                Text(item.name)
                                Text(item.kind.sign + WalletEntry.currencyString(item.amountMinor))
                                    .foregroundStyle(item.kind == .income ? SmashColor.winText : .secondary)
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.fill.tertiary, in: Capsule())
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func totalChip(title: String, minor: Int64, kind: MoneyKind) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            Text(WalletEntry.currencyString(minor))
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .monospacedDigit()
                .foregroundStyle(kind == .income ? SmashColor.winText : .primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: SmashRadius.tile, style: .continuous))
    }

    private var periodPicker: some View {
        HStack(spacing: 4) {
            ForEach(Period.allCases) { option in
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                        period = option
                    }
                } label: {
                    Text(option.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(period == option ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            period == option ? Color.accentColor.opacity(0.18) : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(period == option ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(4)
        .background(Color(.tertiarySystemFill), in: Capsule())
        .sensoryFeedback(.selection, trigger: period)
    }

    private struct WalletGroup { let title: String; let entries: [WalletEntry] }
    private struct CategoryKey: Hashable { let kind: MoneyKind; let raw: String }
    private struct CategoryTotal: Identifiable {
        let kind: MoneyKind
        let name: String
        let emoji: String
        let amountMinor: Int64
        let raw: String

        var id: String { "\(kind.rawValue)-\(raw)" }
    }

    private var groupedEntries: [WalletGroup] {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let grouped = Dictionary(grouping: filteredEntries) { formatter.string(from: $0.date) }
        return grouped.keys.sorted { lhs, rhs in
            let l = grouped[lhs]?.first?.date ?? .distantPast
            let r = grouped[rhs]?.first?.date ?? .distantPast
            return l > r
        }.map { WalletGroup(title: $0, entries: grouped[$0] ?? []) }
    }

    private var categoryTotals: [CategoryTotal] {
        let grouped = Dictionary(grouping: filteredEntries) {
            CategoryKey(kind: $0.kind, raw: $0.category)
        }
        return grouped.compactMap { key, entries in
            guard let first = entries.first else { return nil }
            return CategoryTotal(
                kind: key.kind,
                name: first.categoryLabel,
                emoji: MoneyCategoryStyle.emoji(for: key.raw, kind: key.kind),
                amountMinor: entries.reduce(0) { $0 + $1.amountMinor },
                raw: key.raw
            )
        }
        .sorted { $0.amountMinor > $1.amountMinor }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "dollarsign.circle")
                .font(.system(size: emptyIconSize))
                .foregroundStyle(.secondary)
            Text("No entries yet")
                .font(.headline)
            Text("Track what you earn and spend on badminton.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        .background(Color(.systemGroupedBackground))
    }

}

private struct WalletRow: View {
    let entry: WalletEntry
    @ScaledMetric(relativeTo: .title) private var emojiSize: CGFloat = 20

    var body: some View {
        HStack(spacing: 12) {
            Text(MoneyCategoryStyle.emoji(for: entry.category, kind: entry.kind))
                .font(.system(size: emojiSize))
                .frame(width: 38, height: 38)
                .background(
                    MoneyCategoryStyle.tint(for: entry.category, kind: entry.kind).opacity(0.18),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.categoryLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                if let notes = entry.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(entry.kind.sign + WalletEntry.currencyString(entry.amountMinor))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(entry.kind == .income ? SmashColor.winText : .primary)
                    .monospacedDigit()
                Text(AppFormat.date(entry.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: SmashRadius.card, style: .continuous))
    }
}
