import SwiftUI
import SwiftData

struct GymFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var day = Date.now
    @State private var startTime = Date.now
    @State private var durationMinutes = 60
    @State private var selectedFocus: Set<String> = []
    @State private var workoutDescription = ""
    @State private var exercises: [GymExerciseEntry] = [GymExerciseEntry(name: "")]
    @State private var notes = ""
    @State private var saved = false
    @State private var confirmDelete = false
    @State private var showValidation = false
    @State private var validationText = ""
    /// Population happens once per editing target so a re-appear can't undo
    /// edits already made in the form.
    @State private var didPopulate = false

    private let editing: GymSession?
    var embedded: Bool
    var onSaved: (() -> Void)?

    init(session: GymSession? = nil, embedded: Bool = false, onSaved: (() -> Void)? = nil) {
        self.editing = session
        self.embedded = embedded
        self.onSaved = onSaved
    }

    var body: some View {
        Group {
            if embedded {
                formContent
            } else {
                NavigationStack { formContent }
            }
        }
    }

    private var formContent: some View {
        Form {
            Section {
                SessionTimingFields(
                    day: $day,
                    startTime: $startTime,
                    durationMinutes: $durationMinutes
                )
            }

            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(GymFocus.allCases) { focus in
                            Button {
                                toggleFocus(focus.label)
                            } label: {
                                Text(focus.label)
                                    .font(.callout)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(
                                        selectedFocus.contains(focus.label)
                                            ? SmashColor.gym.opacity(0.15)
                                            : Color(.tertiarySystemFill),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(selectedFocus.contains(focus.label) ? SmashColor.gym : .primary)
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
            } header: {
                Text("Focus areas")
            } footer: {
                Text("Tap everything you trained today.")
            }

            Section {
                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                    Picker("Exercise \(index + 1)", selection: $exercises[index].name) {
                        Text("Choose an exercise").tag("")
                        ForEach(GymExerciseLibrary.presets, id: \.self) { preset in
                            Text(preset).tag(preset)
                        }
                        Text("Custom…").tag(GymExerciseEntry.customSentinel)
                    }
                    .pickerStyle(.menu)
                    .swipeActions(edge: .trailing) {
                        if exercises.count > 1 {
                            Button(role: .destructive) {
                                exercises.removeAll { $0.id == exercise.id }
                            } label: {
                                Label("Remove exercise \(index + 1)", systemImage: "trash")
                            }
                        }
                    }

                    if exercises[index].name == GymExerciseEntry.customSentinel {
                        TextField("Exercise name", text: $exercises[index].customName)
                            .textInputAutocapitalization(.words)
                    }

                    Picker("Sets", selection: $exercises[index].sets) {
                        ForEach(1...20, id: \.self) { count in
                            Text("\(count)").tag(count)
                        }
                    }
                    .pickerStyle(.menu)

                    Picker("Reps", selection: $exercises[index].reps) {
                        ForEach(1...50, id: \.self) { count in
                            Text("\(count)").tag(count)
                        }
                    }
                    .pickerStyle(.menu)

                    LabeledContent("Weight") {
                        HStack(spacing: 4) {
                            TextField("", text: $exercises[index].weightText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .accessibilityLabel("Weight in kilograms")
                            Text("kg")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Button {
                    exercises.append(GymExerciseEntry(name: ""))
                } label: {
                    Label("Add exercise", systemImage: "plus.circle")
                }
            } header: {
                Text("Exercises")
            } footer: {
                Text("Each exercise keeps its own sets, reps and weight. Weight is optional.")
            }

            Section {
                NoteField("e.g. Bench press 4×8, squats, 20 minutes on the bike…", text: $workoutDescription, lines: 3...8)
            } header: {
                Text("What was done")
            }

            Section {
                NoteField("How did it feel? What to repeat next time?", text: $notes, lines: 2...5)
            } header: {
                Text("Notes")
            }

            if editing != nil {
                Section {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete session", systemImage: "trash")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(editing == nil ? "Log gym" : "Edit session")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .disabled(!isValid)
                    .fontWeight(.semibold)
            }
        }
        .sensoryFeedback(.success, trigger: saved)
        .alert("Delete this session?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { deleteSession() }
        } message: {
            Text("This removes the session and its exercises. It can't be undone.")
        }
        .alert("Check the session", isPresented: $showValidation) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(validationText)
        }
        .onAppear(perform: populate)
    }

    private func deleteSession() {
        if let editing { context.delete(editing) }
        WidgetSnapshotRefresher.refresh(context: context)
        if let onSaved {
            onSaved()
        } else {
            dismiss()
        }
    }

    // MARK: - Logic

    /// The saved timestamp uses the picked day and start time together.
    private var sessionDate: Date {
        var parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
        let timeParts = Calendar.current.dateComponents([.hour, .minute], from: startTime)
        parts.hour = timeParts.hour
        parts.minute = timeParts.minute
        return Calendar.current.date(from: parts) ?? day
    }

    /// Only complete exercises are saved: an empty slot or an untyped custom
    /// name is ignored so the card can stay open for as long as the player needs.
    private var resolvedExercises: [GymExerciseEntry] {
        exercises.compactMap { entry in
            var resolved = entry
            if entry.name == GymExerciseEntry.customSentinel {
                let name = entry.customName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return nil }
                resolved.name = name
            } else if entry.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return nil
            }
            resolved.weight = GymExerciseEntry.weightValue(from: entry.weightText)
            return resolved
        }
    }

    private var isValid: Bool {
        !selectedFocus.isEmpty
            || !workoutDescription.trimmingCharacters(in: .whitespaces).isEmpty
            || !resolvedExercises.isEmpty
    }

    private func toggleFocus(_ label: String) {
        if selectedFocus.contains(label) {
            selectedFocus.remove(label)
        } else {
            selectedFocus.insert(label)
        }
    }

    private func populate() {
        guard !didPopulate, let editing else { return }
        didPopulate = true
        day = editing.date
        startTime = editing.date
        durationMinutes = editing.durationMinutes
        selectedFocus = Set(editing.focusAreas)
        workoutDescription = editing.workoutDescription
        notes = editing.notes ?? ""

        let stored = editing.exerciseEntries.map { entry -> GymExerciseEntry in
            var result = entry
            if !GymExerciseLibrary.presets.contains(entry.name) {
                result.customName = entry.name
                result.name = GymExerciseEntry.customSentinel
            }
            return result
        }
        exercises = stored.isEmpty ? [GymExerciseEntry(name: "")] : stored
    }

    private func save() {
        guard !saved else { return }
        let when = sessionDate
        guard when <= Date.now else {
            validationText = "Time can't be in the future."
            showValidation = true
            return
        }

        let entries = resolvedExercises

        // A typed weight that isn't a number would otherwise save silently as
        // bodyweight. Reject it with a plain-language message instead.
        for entry in entries {
            let cleaned = entry.weightText
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ".")
            guard !cleaned.isEmpty else { continue }
            guard let value = Double(cleaned), value.isFinite else {
                validationText = "Weight must be a number, like 40 or 42.5."
                showValidation = true
                return
            }
            guard value >= 0 else {
                validationText = "Weight can't be negative."
                showValidation = true
                return
            }
            guard value <= 1_000 else {
                validationText = "Weight looks too high. Check the number and try again."
                showValidation = true
                return
            }
        }

        let description = workoutDescription.trimmingCharacters(in: .whitespaces)
        let names = entries.map(\.name)
        let sets = entries.map(\.sets)
        let reps = entries.map(\.reps)
        let weights = entries.map { $0.weight ?? 0 }

        if let editing {
            editing.date = when
            editing.durationMinutes = durationMinutes
            editing.focusAreas = Array(selectedFocus).sorted()
            editing.workoutDescription = description
            editing.exerciseNames = names
            editing.exerciseSets = sets
            editing.exerciseReps = reps
            editing.exerciseWeights = weights
            editing.notes = notes.isEmpty ? nil : notes
        } else {
            context.insert(GymSession(
                date: when,
                durationMinutes: durationMinutes,
                focusAreas: Array(selectedFocus).sorted(),
                workoutDescription: description,
                exerciseNames: names,
                exerciseSets: sets,
                exerciseReps: reps,
                exerciseWeights: weights,
                notes: notes.isEmpty ? nil : notes
            ))
        }
        WidgetSnapshotRefresher.refresh(context: context)
        saved = true
        if let onSaved {
            onSaved()
        } else {
            dismiss()
        }
    }
}
