import SwiftUI
import SwiftData

/// The Court time form. Date, start time and duration have sensible defaults;
/// the opponents and the final score are the parts Smash won't let you skip.
struct PlayFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.name) private var savedPlayers: [Player]
    @Query(sort: \Match.date, order: .reverse) private var matches: [Match]

    @State private var day = Date.now
    @State private var startTime = Date.now
    @State private var durationMinutes = 60
    @State private var discipline: Discipline = .singles
    @State private var intensity: Intensity? = .moderate
    @State private var opponentOne = ""
    @State private var opponentTwo = ""
    @State private var partner = ""
    /// Which picker asked to create a player, so the new name lands in that slot.
    @State private var addingPlayerFor: PlayerSlot?

    private enum PlayerSlot: String, Identifiable {
        case partner, opponentOne, opponentTwo
        var id: String { rawValue }
    }

    /// Picker tag that opens the New player sheet instead of selecting a name.
    private static let addPlayerTag = "\u{0}add-player"
    /// Older records can carry a level even when the opponent isn't in Players.
    /// It is kept only as a fallback; new sessions read the level from Players.
    @State private var storedOpponentLevel: SkillLevel?
    @State private var notes = ""

    @State private var pointSystem: PointSystem = .points21
    @State private var format: MatchFormat = .bestOf3
    @State private var gameCount = 3
    /// Remembered length so switching formats cannot silently drop games.
    @State private var continuousGameCount = 1
    @State private var myScores = [0, 0, 0]
    @State private var opponentScores = [0, 0, 0]
    @State private var showScoreEditor = false
    @State private var showValidation = false
    @State private var confirmDelete = false
    @State private var validationText = ""

    /// The linked Match is resolved once when the form is populated, then reused.
    /// Re-matching after the date or names are edited would lose it and insert a
    /// duplicate. Keeping the exact object also excludes tournament matches.
    @State private var linkedMatchState: Match?
    /// Population happens once per editing target. Re-running it after a sheet
    /// returns would throw away unsaved edits.
    @State private var didPopulate = false
    /// Blocks a second Save tap while the first one is writing to the context.
    @State private var isSaving = false

    private let editing: PlaySession?
    /// Editing a scored match uses this same form, whether or not it has a
    /// PlaySession attached. Add and edit therefore look and behave identically.
    private let editingMatch: Match?
    private let presetDiscipline: Discipline?
    var embedded: Bool
    var onSaved: (() -> Void)?

    init(
        session: PlaySession? = nil,
        match: Match? = nil,
        presetDiscipline: Discipline? = nil,
        embedded: Bool = false,
        onSaved: (() -> Void)? = nil
    ) {
        self.editing = session
        self.editingMatch = match
        self.presetDiscipline = presetDiscipline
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
            Section("Court time") {
                SessionTimingFields(
                    day: $day,
                    startTime: $startTime,
                    durationMinutes: $durationMinutes
                )
            }

            Section("Game Record") {
                if discipline != .singles {
                    Picker("Discipline", selection: $discipline) {
                        ForEach([Discipline.doubles, .mixedDoubles]) { Text($0.label).tag($0) }
                    }
                }
                Picker("Intensity", selection: $intensity) {
                    Text("Not set").tag(Intensity?.none)
                    ForEach(Intensity.allCases) { Text($0.label).tag(Intensity?.some($0)) }
                }
                Picker("Point system", selection: Binding(
                    get: { pointSystem },
                    set: { selectPointSystem($0) }
                )) {
                    // Continuous is a stored, legitimate point system; let it be
                    // selected and edited instead of silently rewriting scores.
                    ForEach(PointSystem.allCases) { Text($0.label).tag($0) }
                }
                if pointSystem.supportsBestOf3 {
                    Picker("Format", selection: Binding(
                        get: { format },
                        set: { newValue in
                            // Only a genuine user choice resets the game count.
                            // Population assigns `format` directly, so it never goes
                            // through this binding and cannot drop games 2–N.
                            guard newValue != format else { return }
                            if newValue == .bestOf3, hasPlayedGameBeyondThird {
                                validationText = "Best of 3 keeps three games. Remove the extra games first."
                                showValidation = true
                                return
                            }
                            // setFormat reads the old format to remember the
                            // open-ended game count before switching to best of 3.
                            setFormat(newValue)
                            format = newValue
                        }
                    )) {
                        ForEach(MatchFormat.allCases) { option in
                            Text(option.label(for: pointSystem)).tag(option)
                        }
                    }
                } else {
                    LabeledContent("Format", value: MatchFormat.singleGame.label(for: pointSystem))
                }
                if discipline.usesPartner {
                    Picker("Partner", selection: playerChoice($partner, slot: .partner)) {
                        Text("Choose a player").tag("")
                        ForEach(savedPlayers) { Text($0.name).tag($0.name) }
                        Text("Add new player…").tag(Self.addPlayerTag)
                    }
                }

                opponentPickers
            }

            Section("Score") {
                scoreRow("You", myScores)
                scoreRow("Opponent", opponentScores)
                Button { showScoreEditor = true } label: {
                    Label("Edit score", systemImage: "square.and.pencil")
                }
            }

            Section("Notes") {
                NoteField("Anything worth remembering?", text: $notes, lines: 3...6)
            }

            if editing != nil || editingMatch != nil {
                Section {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete \(deleteTarget)", systemImage: "trash")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(editing == nil && editingMatch == nil ? "Court time" : "Edit session")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .fontWeight(.semibold)
                    .disabled(isSaving)
            }
        }
        .sheet(isPresented: $showScoreEditor) {
            ScoreEditorView(
                gameCount: $gameCount,
                myScores: $myScores,
                opponentScores: $opponentScores,
                isContinuous: format == .singleGame,
                pointRange: scorePointRange,
                pointSystem: pointSystem,
                format: format
            )
        }
        .sheet(item: $addingPlayerFor) { slot in
            PlayerFormView { player in
                switch slot {
                case .partner: partner = player.name
                case .opponentOne: opponentOne = player.name
                case .opponentTwo: opponentTwo = player.name
                }
            }
        }
        .alert("Missing information", isPresented: $showValidation) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(validationText)
        }
        .alert("Delete this \(deleteTarget)?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { deleteSession() }
        } message: {
            Text(deleteMessage)
        }
        .onAppear(perform: populate)
    }

    private func deleteSession() {
        if let editing { context.delete(editing) }
        if let match = linkedMatchState ?? editingMatch { context.delete(match) }
        WidgetSnapshotRefresher.refresh(context: context)
        if let onSaved {
            onSaved()
        } else {
            dismiss()
        }
    }

    // MARK: - Helpers

    /// A standalone match has no session to delete, so the button names what
    /// the player is actually removing.
    private var deleteTarget: String { editing == nil ? "match" : "session" }

    private var deleteMessage: String {
        editing == nil
            ? "This removes the match. It can't be undone."
            : "This removes the session and its score. It can't be undone."
    }

    /// Singles takes one opponent; doubles takes exactly two.
    private var opponentCount: Int { discipline.usesPartner ? 2 : 1 }

    private var opponentNames: [String] {
        var result = [opponentOne.trimmingCharacters(in: .whitespacesAndNewlines)]
        if discipline.usesPartner {
            result.append(opponentTwo.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result
    }

    /// A partner can't also be on the other side of the net, and the two
    /// opponent slots can't hold the same player.
    private func availableOpponents(excluding other: String = "") -> [Player] {
        let unavailable = [partner, other]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return savedPlayers.filter { player in
            let name = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return !unavailable.contains { name.caseInsensitiveCompare($0) == .orderedSame }
        }
    }

    private var resolvedOpponentLevel: SkillLevel? {
        OpponentLevelResolver.level(
            for: opponentNames,
            in: savedPlayers.map { (name: $0.name, level: $0.level) },
            fallback: storedOpponentLevel
        )
    }

    private var opponentPickers: some View {
        Group {
            Picker(opponentCount == 1 ? "Opponent" : "First opponent", selection: playerChoice($opponentOne, slot: .opponentOne)) {
                Text("Choose a player").tag("")
                ForEach(availableOpponents(excluding: opponentTwo)) {
                    Text($0.name).tag($0.name)
                }
                Text("Add new player…").tag(Self.addPlayerTag)
            }
            if opponentCount == 2 {
                Picker("Second opponent", selection: playerChoice($opponentTwo, slot: .opponentTwo)) {
                    Text("Choose a player").tag("")
                    ForEach(availableOpponents(excluding: opponentOne)) {
                        Text($0.name).tag($0.name)
                    }
                    Text("Add new player…").tag(Self.addPlayerTag)
                }
            }
        }
    }

    /// Routes the picker's "add player" tag into the sheet instead of a selection.
    private func playerChoice(_ selection: Binding<String>, slot: PlayerSlot) -> Binding<String> {
        Binding(
            get: { selection.wrappedValue },
            set: { value in
                if value == Self.addPlayerTag {
                    addingPlayerFor = slot
                } else {
                    selection.wrappedValue = value
                }
            }
        )
    }

    /// One string for the linked Match. Doubles keeps both names.
    private var opponentName: String {
        opponentNames.filter { !$0.isEmpty }.joined(separator: " & ")
    }

    private var sessionDate: Date {
        var parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
        let timeParts = Calendar.current.dateComponents([.hour, .minute], from: startTime)
        parts.hour = timeParts.hour
        parts.minute = timeParts.minute
        return Calendar.current.date(from: parts) ?? day
    }

    /// Continuous play has no cap, so its wheels go up to a generous ceiling.
    private var scorePointRange: ClosedRange<Int> {
        pointSystem == .continuous ? 0...999 : 0...(pointSystem.capPoints ?? 30)
    }

    private var missingInformation: [String] {
        var problems: [String] = []
        let picked = opponentNames.filter { !$0.isEmpty }
        if picked.count < opponentCount {
            problems.append(opponentCount == 1 ? "Pick an opponent." : "Pick two opponents.")
        }
        if opponentCount == 2, picked.count == 2,
           picked[0].caseInsensitiveCompare(picked[1]) == .orderedSame {
            problems.append("Pick two different opponents.")
        }
        if discipline.usesPartner {
            let partnerName = partner.trimmingCharacters(in: .whitespacesAndNewlines)
            if partnerName.isEmpty {
                problems.append("Pick a partner.")
            } else if picked.contains(where: {
                $0.caseInsensitiveCompare(partnerName) == .orderedSame
            }) {
                problems.append("Your partner can't be an opponent.")
            }
        }
        if sessionDate > Date.now {
            problems.append("Date can't be in the future.")
        }
        if let issue = MatchLogic.validationMessage(
            myGameScores: myScores,
            opponentGameScores: opponentScores,
            format: format,
            pointSystem: pointSystem,
            gameCount: gameCount
        ) {
            problems.append(issue)
        }
        return problems
    }

    /// Fixed-width cells keep the You and Opponent rows lined up per game.
    private func scoreRow(_ label: String, _ values: [Int]) -> some View {
        let shown = min(gameCount, 5)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.subheadline)
                .frame(width: 72, alignment: .leading)
            ForEach(0..<shown, id: \.self) { index in
                Text(scoreCell(values, index))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .frame(width: 34, alignment: .center)
            }
            if gameCount > shown {
                Text("+\(gameCount - shown)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private func scoreCell(_ values: [Int], _ index: Int) -> String {
        guard index < values.count, values[index] > 0 else { return "-" }
        return "\(values[index])"
    }

    /// Arrays are written before the row count. A wheel picker can rebuild
    /// between two separate `@State` writes, so `gameCount` must never lead.
    private func applySlots(_ slots: (gameCount: Int, myScores: [Int], opponentScores: [Int])) {
        myScores = slots.myScores
        opponentScores = slots.opponentScores
        gameCount = slots.gameCount
    }

    /// Switching a played match with any number of games down to three would silently
    /// drop scores, so the format picker refuses the change instead.
    private var hasPlayedGameBeyondThird: Bool {
        guard gameCount > 3 else { return false }
        return (2..<gameCount).contains { index in
            (index < myScores.count && myScores[index] > 0)
                || (index < opponentScores.count && opponentScores[index] > 0)
        }
    }

    private func setFormat(_ newValue: MatchFormat) {
        let counts = MatchFormat.gameCounts(
            switchingTo: newValue,
            from: format,
            gameCount: gameCount,
            continuousGameCount: continuousGameCount
        )
        continuousGameCount = counts.continuousGameCount
        applySlots(ScoreSlots.resizing(
            to: counts.gameCount,
            myScores: myScores,
            opponentScores: opponentScores
        ))
    }

    private func selectPointSystem(_ newValue: PointSystem) {
        guard newValue != pointSystem else { return }
        pointSystem = newValue
        guard !newValue.supportsBestOf3, format == .bestOf3 else { return }
        // Keep the current game slots; continuous play just stops calling them
        // a best-of-three.
        continuousGameCount = gameCount
        format = .singleGame
        setFormat(.singleGame)
    }

    private func populate() {
        guard !didPopulate else { return }
        didPopulate = true

        if let editing {
            day = editing.date
            startTime = editing.date
            durationMinutes = max(5, editing.durationMinutes)
            discipline = editing.discipline
            intensity = editing.intensity
            opponentOne = editing.opponents.first ?? ""
            opponentTwo = editing.opponents.count > 1 ? editing.opponents[1] : ""
            notes = editing.notes ?? ""
            linkedMatchState = editingMatch
                ?? SessionGrouping.linkedMatch(for: editing, in: matches)
            if let match = linkedMatchState { applyMatch(match) }
            return
        }

        if let match = editingMatch {
            linkedMatchState = match
            populate(from: match)
            return
        }

        if let presetDiscipline { discipline = presetDiscipline }
    }

    /// Fill the form from a match that was logged without a PlaySession.
    private func populate(from match: Match) {
        day = match.date
        startTime = match.date
        durationMinutes = 60
        discipline = match.discipline
        intensity = match.intensity
        let names = match.opponent
            .components(separatedBy: " & ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        opponentOne = names.first ?? ""
        opponentTwo = names.count > 1 ? names[1] : ""
        notes = match.notes ?? ""
        applyMatch(match)
    }

    private func applyMatch(_ match: Match) {
        // Continuous is a real stored point system with no cap; coercing it to
        // 21-point rules would invalidate scores like 57–41 on save.
        pointSystem = match.pointSystem
        // Keep a stored continuous best-of-three result intact. New continuous
        // records already allow any number of games, so there is no option to hide.
        format = match.format
        continuousGameCount = max(1, match.gameCount)
        applySlots(ScoreSlots.loaded(
            gameCount: match.gameCount,
            myScores: match.myGameScores,
            opponentScores: match.opponentGameScores
        ))
        partner = match.partner
        storedOpponentLevel = match.opponentLevel
    }

    private func makeMatch(when: Date, notes: String?) -> Match {
        Match(
            date: when,
            opponent: opponentName,
            partner: discipline.usesPartner ? partner.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            discipline: discipline,
            pointSystem: pointSystem,
            format: format,
            myGameScores: Array(myScores.prefix(gameCount)),
            opponentGameScores: Array(opponentScores.prefix(gameCount)),
            notes: notes,
            opponentLevel: resolvedOpponentLevel,
            intensity: intensity
        )
    }

    private func applyScores(to match: Match) {
        match.pointSystem = pointSystem
        match.format = format
        match.myGameScores = Array(myScores.prefix(gameCount))
        match.opponentGameScores = Array(opponentScores.prefix(gameCount))
        match.opponentLevel = resolvedOpponentLevel
    }

    private func save() {
        guard !isSaving else { return }
        let problems = missingInformation
        guard problems.isEmpty else {
            validationText = problems.joined(separator: "\n")
            showValidation = true
            return
        }
        isSaving = true

        let when = sessionDate
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNotes = cleanNotes.isEmpty ? nil : cleanNotes
        let people = opponentNames.filter { !$0.isEmpty }

        if let editing {
            editing.date = when
            editing.durationMinutes = durationMinutes
            editing.discipline = discipline
            editing.intensity = intensity
            editing.opponents = people
            editing.notes = finalNotes
        } else if editingMatch == nil {
            context.insert(PlaySession(
                date: when,
                durationMinutes: durationMinutes,
                discipline: discipline,
                intensity: intensity,
                opponents: people,
                notes: finalNotes
            ))
        }

        if let match = linkedMatchState {
            match.date = when
            match.opponent = opponentName
            match.partner = discipline.usesPartner ? partner.trimmingCharacters(in: .whitespacesAndNewlines) : ""
            match.discipline = discipline
            match.notes = finalNotes
            match.intensity = intensity
            applyScores(to: match)
        } else {
            context.insert(makeMatch(when: when, notes: finalNotes))
        }

        WidgetSnapshotRefresher.refresh(context: context)
        if let onSaved {
            onSaved()
        } else {
            dismiss()
        }
    }
}

// MARK: - Score editor

private struct ScoreEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var gameCount: Int
    @Binding var myScores: [Int]
    @Binding var opponentScores: [Int]
    let isContinuous: Bool
    let pointRange: ClosedRange<Int>
    let pointSystem: PointSystem
    let format: MatchFormat

    @State private var showValidation = false
    @State private var validationText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Score") {
                    ForEach(0..<ScoreSlots.safeRowCount(
                        gameCount: gameCount,
                        myScores: myScores,
                        opponentScores: opponentScores
                    ), id: \.self) { index in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Game \(index + 1)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 12) {
                                pointsColumn("You", selection: Binding(
                                    get: { myScores.indices.contains(index) ? myScores[index] : 0 },
                                    set: { if myScores.indices.contains(index) { myScores[index] = $0 } }
                                ))
                                pointsColumn("Opponent", selection: Binding(
                                    get: { opponentScores.indices.contains(index) ? opponentScores[index] : 0 },
                                    set: { if opponentScores.indices.contains(index) { opponentScores[index] = $0 } }
                                ))
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    if isContinuous {
                        HStack {
                            Button { removeGame() } label: {
                                Label("Remove game", systemImage: "minus.circle")
                            }
                            .disabled(gameCount <= 1)
                            .buttonStyle(PressableStyle())
                            Spacer()
                            Button { addGame() } label: {
                                Label("Add game", systemImage: "plus.circle")
                            }
                            .disabled(gameCount >= 20)
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Edit score")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { finish() }
                        .fontWeight(.semibold)
                }
            }
            .alert("Check the score", isPresented: $showValidation) {
                Button("Fix score", role: .cancel) {}
            } message: {
                Text(validationText)
            }
        }
    }

    /// Done is the gate: no impossible score (30–12, 21–12, 25–15…) gets out
    /// of the editor, in either format, and the alert says exactly why.
    private func finish() {
        if let message = MatchLogic.validationMessage(
            myGameScores: Array(myScores.prefix(gameCount)),
            opponentGameScores: Array(opponentScores.prefix(gameCount)),
            format: format,
            pointSystem: pointSystem,
            gameCount: gameCount
        ) {
            validationText = message
            showValidation = true
            return
        }
        dismiss()
    }

    private func pointsColumn(_ label: String, selection: Binding<Int>) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            Picker(label, selection: selection) {
                ForEach(pointRange, id: \.self) { value in
                    Text("\(value)").tag(value)
                }
            }
            .pickerStyle(.wheel)
            .frame(width: 100, height: 100)
            .clipped()
        }
        .frame(maxWidth: .infinity)
    }

    /// Arrays first, row count last: the picker must never lead the slots.
    private func applySlots(_ slots: (gameCount: Int, myScores: [Int], opponentScores: [Int])) {
        myScores = slots.myScores
        opponentScores = slots.opponentScores
        gameCount = slots.gameCount
    }

    private func addGame() {
        applySlots(ScoreSlots.addingGame(
            gameCount: gameCount,
            myScores: myScores,
            opponentScores: opponentScores
        ))
    }

    private func removeGame() {
        applySlots(ScoreSlots.removingGame(
            gameCount: gameCount,
            myScores: myScores,
            opponentScores: opponentScores
        ))
    }
}

/// Pure transitions for the score editor. SwiftUI can rebuild a wheel picker
/// between two separate `@State` writes, so every array is grown before the
/// row count is raised. Keeping this logic here makes the invariant testable.
nonisolated enum ScoreSlots {
    static let maxGames = 20

    /// Rows safe to render. Never more than either array can supply.
    static func safeRowCount(gameCount: Int, myScores: [Int], opponentScores: [Int]) -> Int {
        min(max(0, gameCount), myScores.count, opponentScores.count)
    }

    static func addingGame(
        gameCount: Int, myScores: [Int], opponentScores: [Int]
    ) -> (gameCount: Int, myScores: [Int], opponentScores: [Int]) {
        guard gameCount < maxGames else { return (gameCount, myScores, opponentScores) }
        var mine = myScores
        var theirs = opponentScores
        mine.append(0)
        theirs.append(0)
        return (gameCount: gameCount + 1, myScores: mine, opponentScores: theirs)
    }

    static func removingGame(
        gameCount: Int, myScores: [Int], opponentScores: [Int]
    ) -> (gameCount: Int, myScores: [Int], opponentScores: [Int]) {
        guard gameCount > 1 else { return (gameCount, myScores, opponentScores) }
        let count = gameCount - 1
        var mine = myScores
        var theirs = opponentScores
        if mine.count > count { mine.removeLast() }
        if theirs.count > count { theirs.removeLast() }
        return (gameCount: count, myScores: mine, opponentScores: theirs)
    }

    /// Pads the arrays first, then exposes the new row count.
    static func resizing(
        to newCount: Int, myScores: [Int], opponentScores: [Int]
    ) -> (gameCount: Int, myScores: [Int], opponentScores: [Int]) {
        let count = max(1, newCount)
        return (
            gameCount: count,
            myScores: padded(myScores, to: count),
            opponentScores: padded(opponentScores, to: count)
        )
    }

    /// A stored match keeps its exact games; short arrays reach the editor's
    /// three-slot minimum.
    static func loaded(
        gameCount: Int, myScores: [Int], opponentScores: [Int]
    ) -> (gameCount: Int, myScores: [Int], opponentScores: [Int]) {
        resizing(to: gameCount, myScores: myScores, opponentScores: opponentScores)
    }

    private static func padded(_ values: [Int], to count: Int) -> [Int] {
        let target = max(3, count)
        var result = Array(values.prefix(target))
        while result.count < target { result.append(0) }
        return result
    }
}

#Preview {
    PlayFormView()
        .modelContainer(PreviewContainer.container)
}
