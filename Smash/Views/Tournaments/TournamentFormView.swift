import SwiftUI
import SwiftData

struct TournamentFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var type: TournamentType = .roundRobin
    @State private var discipline: Discipline = .singles
    @State private var ageGroup: AgeGroup = .open
    @State private var tier: TournamentTier = .club
    @State private var startDate = Date.now
    @State private var hasEndDate = false
    @State private var endDate = Date.now
    @State private var placement: Placement?
    @State private var strategyNotes = ""
    @State private var saved = false
    @State private var isSaving = false
    @State private var didPopulate = false
    @State private var confirmDelete = false

    private let editing: Tournament?

    init(tournament: Tournament? = nil) {
        self.editing = tournament
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. Club Open 2026", text: $name)
                } header: {
                    Text("Name")
                }

                Section {
                    Picker("Game type", selection: $discipline) {
                        ForEach(Discipline.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Age group", selection: $ageGroup) {
                        ForEach(AgeGroup.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Tier", selection: $tier) {
                        ForEach(TournamentTier.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Type", selection: $type) {
                        ForEach(TournamentType.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("Format")
                } footer: {
                    Text(typeSummary)
                }

                Section {
                    AutoClosingDatePicker("Starts", selection: $startDate)
                    Toggle("Multi-day", isOn: $hasEndDate)
                    if hasEndDate {
                        AutoClosingDatePicker("Ends", selection: $endDate, earliest: startDate)
                    }
                } header: {
                    Text("Dates")
                }

                Section {
                    Picker("Placement", selection: $placement) {
                        Text("Not placed yet").tag(Placement?.none)
                        ForEach(Placement.allCases) { Text($0.label).tag(Placement?.some($0)) }
                    }
                } header: {
                    Text("Result")
                }

                Section {
                    NoteField("Game plans, tactics against specific opponents, lessons…", text: $strategyNotes, lines: 3...8)
                } header: {
                    Text("Strategy notes")
                }

                if editing != nil {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Delete tournament", systemImage: "trash")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(editing == nil ? "New tournament" : "Edit tournament")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!isValid || isSaving)
                        .fontWeight(.semibold)
                }
            }
            .alert("Delete this tournament?", isPresented: $confirmDelete) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { deleteTournament() }
            } message: {
                Text("Its matches stay in your match history but no longer belong to a tournament.")
            }
            .sensoryFeedback(.success, trigger: saved)
            .onAppear(perform: populate)
        }
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var typeSummary: String {
        switch type {
        case .roundRobin:
            "Everyone plays everyone. Whoever wins the most matches takes the title."
        case .knockout:
            "Lose once and you're out."
        case .league:
            "Season-long play across multiple meetups."
        case .ladder:
            "Challenge players above you to climb the ranks."
        case .other:
            "Anything with its own format."
        }
    }

    private func populate() {
        guard let editing, !didPopulate else { return }
        didPopulate = true
        name = editing.name
        type = editing.type
        discipline = editing.discipline
        ageGroup = editing.ageGroup
        tier = editing.tier
        // Imported records can hold reversed dates; keep the start and push a
        // bad end forward so both fit the picker's ordering.
        startDate = editing.startDate
        if let end = editing.endDate {
            hasEndDate = true
            endDate = max(end, startDate)
        }
        placement = editing.placement
        strategyNotes = editing.strategyNotes ?? ""
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let start = startDate
        let end = hasEndDate ? max(endDate, start) : nil

        if let editing {
            editing.name = trimmedName
            editing.type = type
            editing.discipline = discipline
            editing.ageGroup = ageGroup
            editing.tier = tier
            editing.startDate = start
            editing.endDate = end
            editing.placement = placement
            editing.strategyNotes = strategyNotes.isEmpty ? nil : strategyNotes
        } else {
            context.insert(Tournament(
                name: trimmedName,
                type: type,
                startDate: start,
                endDate: end,
                placement: placement,
                strategyNotes: strategyNotes.isEmpty ? nil : strategyNotes,
                discipline: discipline,
                ageGroup: ageGroup,
                tier: tier
            ))
        }
        saved = true
        dismiss()
    }

    private func deleteTournament() {
        guard let editing else { return }
        context.delete(editing)
        dismiss()
    }
}
