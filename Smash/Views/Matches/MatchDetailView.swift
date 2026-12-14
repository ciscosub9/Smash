import SwiftUI
import SwiftData

struct MatchDetailView: View {
    @Bindable var match: Match
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false
    @State private var editingTournament: Tournament?
    @State private var confirmDelete = false

    /// Aligned pairs with unplayed trailing slots removed. Unequal arrays are
    /// padded, and a straight-games best-of-three still stores a third slot.
    private var displayPairs: [(mine: Int, theirs: Int)] {
        MatchLogic.displayGamePairs(
            myGameScores: match.myGameScores,
            opponentGameScores: match.opponentGameScores
        )
    }

    var body: some View {
        List {
            Section {
                HStack {
                    OutcomeBadge(outcome: MatchLogic.outcome(match))
                    Spacer()
                    Text(AppFormat.dateTime(match.date))
                        .foregroundStyle(.secondary)
                }
            }

            Section("Score") {
                ForEach(Array(displayPairs.enumerated()), id: \.offset) { index, pair in
                    HStack {
                        Text("Game \(index + 1)")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(pair.mine) – \(pair.theirs)")
                            .font(.system(.body, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                    }
                }
                Text(match.pointSystem.label)
                    .foregroundStyle(.secondary)
            }

            Section("Details") {
                LabeledContent("Opponent", value: match.opponent)
                if match.usesPartner {
                    LabeledContent("Partner", value: match.partner.isEmpty ? "Not set" : match.partner)
                }
                if let level = match.opponentLevel {
                    LabeledContent("Opponent level", value: level.label)
                }
                LabeledContent("Discipline", value: match.discipline.label)
                LabeledContent("Format", value: match.format.label(for: match.pointSystem))
                if let intensity = match.intensity {
                    LabeledContent("Intensity", value: intensity.label)
                }
                if let tournament = match.tournament {
                    Button { editingTournament = tournament } label: {
                        LabeledContent("Tournament", value: tournament.name)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let notes = match.notes, !notes.isEmpty {
                Section("Notes") {
                    Text(notes)
                }
            }
        }
        .navigationTitle(match.matchupTitle)
        .navigationBarTitleDisplayMode(.inline)
        // The Dashboard hides its own bar for the custom header; a pushed
        // match still needs its title, back button and menu.
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Edit") { showEdit = true }
                    Button("Delete", role: .destructive) { confirmDelete = true }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            PlayFormView(match: match) {
                showEdit = false
                dismiss()
            }
        }
        .sheet(item: $editingTournament) { tournament in
            TournamentFormView(tournament: tournament)
        }
        .confirmationDialog(
            "Delete this match?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete match", role: .destructive) {
                context.delete(match)
                WidgetSnapshotRefresher.refresh(context: context)
                dismiss()
            }
        } message: {
            Text("This can't be undone.")
        }
    }
}
