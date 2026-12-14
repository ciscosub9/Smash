import SwiftUI
import SwiftData

struct TournamentListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(CalendarClock.self) private var clock
    @Query(sort: \Tournament.startDate, order: .reverse) private var tournaments: [Tournament]
    @Query private var walletEntries: [WalletEntry]

    @State private var showAdd = false
    @State private var editingTournament: Tournament?
    @State private var searchText = ""
    @State private var period: TournamentPeriod = .all
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    @State private var customEnd = Date.now

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var periodInterval: DateInterval? {
        period.interval(now: clock.date, customStart: customStart, customEnd: customEnd)
    }

    private var inPeriod: [Tournament] {
        guard let periodInterval else { return tournaments }
        return tournaments.filter { $0.overlaps(periodInterval) }
    }

    private var filtered: [Tournament] {
        guard !query.isEmpty else { return inPeriod }
        return inPeriod.filter { tournament in
            tournament.name.localizedCaseInsensitiveContains(query)
            || tournament.strategyNotes?.localizedCaseInsensitiveContains(query) == true
            || tournament.type.label.localizedCaseInsensitiveContains(query)
            || tournament.tier.label.localizedCaseInsensitiveContains(query)
            || tournament.placement?.label.localizedCaseInsensitiveContains(query) == true
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    summaryCard
                    if filtered.isEmpty {
                        emptyList
                    } else {
                        ForEach(filtered) { tournament in
                            Button { editingTournament = tournament } label: {
                                TournamentCard(tournament: tournament)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    delete(tournament)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Tournaments")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, type, placement, notes…")
            .overlay(alignment: .bottomTrailing) {
                Button { showAdd = true } label: {
                    AddButtonLabel()
                        .accessibilityLabel("Add tournament")
                }
                .buttonStyle(PressableStyle())
                .padding(.trailing, 20)
                .padding(.bottom, 16)
            }
            .sheet(isPresented: $showAdd) {
                TournamentFormView()
            }
            .sheet(item: $editingTournament) { tournament in
                TournamentFormView(tournament: tournament)
            }
        }
    }

    private func delete(_ tournament: Tournament) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
            context.delete(tournament)
        }
    }

    /// Empty results stay on this screen: the range menu in the summary card
    /// remains reachable instead of the list being replaced by a dead end.
    private var emptyList: some View {
        VStack(spacing: 8) {
            Image(systemName: tournaments.isEmpty ? "medal" : (query.isEmpty ? "calendar.badge.clock" : "magnifyingglass"))
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text(emptyTitle)
                .font(.headline)
            Text(emptyMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if tournaments.isEmpty {
                Button { showAdd = true } label: {
                    Label("Add tournament", systemImage: "plus.circle")
                }
                .buttonStyle(PressableStyle())
            } else if !query.isEmpty {
                Button("Clear search") { searchText = "" }
            } else if period != .all {
                Button("Show all time") { period = .all }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    private var emptyTitle: String {
        if tournaments.isEmpty { return "No tournaments yet" }
        return query.isEmpty ? "No tournaments in this period" : "No matching tournaments"
    }

    private var emptyMessage: String {
        if tournaments.isEmpty {
            return "Track the tournaments you play with your placement and notes."
        }
        return query.isEmpty
            ? "Change the time range in the summary above, or show all time."
            : "Try a different search or clear it to see the whole range."
    }

    // MARK: - Summary

    private var summaryCard: some View {
        let summary = TournamentSummary(tournaments: inPeriod)
        // No events in the range means no tournament costs or prizes to show,
        // even if the Wallet entries themselves were logged recently.
        let money = inPeriod.isEmpty ? (spent: Int64(0), won: Int64(0)) : tournamentMoney(in: periodInterval)
        let net = money.won - money.spent
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tournament records")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    ForEach(TournamentPeriod.allCases) { option in
                        Button {
                            period = option
                        } label: {
                            if period == option {
                                Label(option.label, systemImage: "checkmark")
                            } else {
                                Text(option.label)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(period.label)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2.weight(.semibold))
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Time range, \(period.label)")
            }
            if period == .custom {
                AutoClosingDatePicker("From", selection: $customStart, latest: customEnd)
                AutoClosingDatePicker("To", selection: $customEnd, earliest: customStart)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(summary.played)")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                Text("played")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                summaryTile(title: "Champions", value: "\(summary.championships)")
                summaryTile(title: "Net cashflow", value: WalletEntry.currencyString(net))
                summaryTile(title: "Spent", value: WalletEntry.currencyString(money.spent))
                summaryTile(title: "Prize money", value: WalletEntry.currencyString(money.won))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
        .onChange(of: customStart) { _, new in
            if new > customEnd { customEnd = new }
        }
        .onChange(of: customEnd) { _, new in
            if new < customStart { customStart = new }
        }
    }

    /// Tournament Wallet totals for the selected range. This is local to the
    /// Tournaments screen, independent of the Wallet screen's period setting.
    private func tournamentMoney(in interval: DateInterval?) -> (spent: Int64, won: Int64) {
        var spent: Int64 = 0
        var won: Int64 = 0
        for entry in walletEntries {
            if let interval, !Stats.contains(entry.date, in: interval) { continue }
            switch entry.kind {
            case .expense where entry.category == ExpenseCategory.tournamentFee.rawValue:
                spent += entry.amountMinor
            case .income where entry.category == IncomeCategory.tournamentPrize.rawValue:
                won += entry.amountMinor
            default:
                break
            }
        }
        return (spent, won)
    }

    private func summaryTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: SmashRadius.tile, style: .continuous))
    }
}

// MARK: - Tournament card

private struct TournamentCard: View {
    let tournament: Tournament

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: tournament.type.symbol)
                    .font(.title2)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 2) {
                    Text(tournament.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(tournament.type.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(dateText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if let placement = tournament.placement {
                    Text(placement.label)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(SmashColor.warningText)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .cardStyle()
    }

    private var dateText: String {
        if let end = tournament.endDate {
            "\(AppFormat.date(tournament.startDate)) to \(AppFormat.date(end))"
        } else {
            AppFormat.date(tournament.startDate)
        }
    }
}

#Preview {
    TournamentListView()
        .modelContainer(PreviewContainer.container)
        .environment(CalendarClock())
}
