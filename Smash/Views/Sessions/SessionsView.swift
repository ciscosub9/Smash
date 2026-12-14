import SwiftUI
import SwiftData

/// One saved action, rendered as one card. A scored play session keeps its
/// `PlaySession` and linked `Match` together instead of showing two rows.
enum SessionItem: Identifiable {
    case play(PlaySession, Match?)
    case match(Match)
    case training(TrainingSession)
    case gym(GymSession)

    var id: String {
        switch self {
        case .play(let session, _): "play-\(session.id)"
        case .match(let match): "match-\(match.id)"
        case .training(let session): "training-\(session.id)"
        case .gym(let session): "gym-\(session.id)"
        }
    }

    var date: Date {
        switch self {
        case .play(let session, _): session.date
        case .match(let match): match.date
        case .training(let session): session.date
        case .gym(let session): session.date
        }
    }
}

/// Shared pairing and name logic so the Sessions tab, the score editor and
/// player detail treat the same names and saved actions the same way.
enum SessionGrouping {
    /// "Alice & Bob" and ["Bob", "Alice"] describe the same opponents.
    static func normalizedNames(_ values: [String]) -> Set<String> {
        Set(
            values
                .flatMap { $0.components(separatedBy: " & ") }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
    }

    /// True when `name` appears anywhere in the stored opponent or partner
    /// names, including a doubles string stored as one entry.
    static func references(_ name: String, in values: [String]) -> Bool {
        let needle = normalizedNames([name])
        guard !needle.isEmpty else { return false }
        return !needle.isDisjoint(with: normalizedNames(values))
    }

    private struct MatchLinkKey: Hashable {
        let day: Date
        let names: Set<String>
    }

    private static func linkKey(day: Date, names: [String]) -> MatchLinkKey? {
        let cleaned = normalizedNames(names)
        guard !cleaned.isEmpty else { return nil }
        return MatchLinkKey(
            day: Calendar.current.startOfDay(for: day),
            names: cleaned
        )
    }

    /// The one place that decides which `Match` belongs to a `PlaySession`.
    /// Tournament matches are excluded, an exact timestamp wins, and the
    /// newest match on that day is the fallback.
    static func linkedMatch(for session: PlaySession, in matches: [Match]) -> Match? {
        guard let key = linkKey(day: session.date, names: session.opponents) else { return nil }
        let candidates = matches.filter { match in
            guard match.tournament == nil else { return false }
            return linkKey(day: match.date, names: [match.opponent]) == key
        }
        return candidates.first { $0.date == session.date } ?? candidates.first
    }

    static func items(
        playSessions: [PlaySession],
        matches: [Match],
        trainingSessions: [TrainingSession] = [],
        gymSessions: [GymSession] = []
    ) -> [SessionItem] {
        // Index matches once instead of rescanning the whole history per
        // session. Both queries are newest-first, so candidates stay in order.
        var byKey: [MatchLinkKey: [Match]] = [:]
        for match in matches where match.tournament == nil {
            guard let key = linkKey(day: match.date, names: [match.opponent]) else { continue }
            byKey[key, default: []].append(match)
        }

        var linkedMatchIDs = Set<PersistentIdentifier>()
        let paired = playSessions.map { session -> (PlaySession, Match?) in
            guard let key = linkKey(day: session.date, names: session.opponents),
                  let candidates = byKey[key] else { return (session, nil) }
            let match = candidates.first { $0.date == session.date && !linkedMatchIDs.contains($0.id) }
                ?? candidates.first { !linkedMatchIDs.contains($0.id) }
            if let match { linkedMatchIDs.insert(match.id) }
            return (session, match)
        }

        var result: [SessionItem] = paired.map { SessionItem.play($0.0, $0.1) }
        result += matches.filter { !linkedMatchIDs.contains($0.id) }.map { .match($0) }
        result += trainingSessions.map { .training($0) }
        result += gymSessions.map { .gym($0) }
        return result.sorted { $0.date > $1.date }
    }
}

/// The chevron is part of the card label, so tapping it opens the same editor
/// as tapping the rest of the card.
struct SessionCardLabel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 8) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}

/// One tab for everything you log. The card at the top picks what to add;
/// the list below mixes play sessions, scored matches and training, newest first.
struct SessionsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: \PlaySession.date, order: .reverse) private var playSessions: [PlaySession]
    @Query(sort: \Match.date, order: .reverse) private var matches: [Match]
    @Query(sort: \TrainingSession.date, order: .reverse) private var trainingSessions: [TrainingSession]
    @Query(sort: \GymSession.date, order: .reverse) private var gymSessions: [GymSession]

    @State private var searchText = ""
    @State private var showLog = false
    @State private var editingPlay: PlaySession?
    @State private var editingTraining: TrainingSession?
    @State private var editingGym: GymSession?
    @State private var itemToDelete: SessionItem?

    /// Empty-state glyph follows Dynamic Type instead of staying 32pt.
    @ScaledMetric(relativeTo: .body) private var emptyGlyphSize: CGFloat = 32

    var body: some View {
        let allItems = self.allItems
        let items = self.items(from: allItems)

        NavigationStack {
            Group {
                if allItems.isEmpty {
                    emptyList
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if items.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            ForEach(items) { item in
                                card(for: item)
                            }
                        }
                        .padding()
                    }
                    .background(Color(.systemGroupedBackground))
                }
            }
            .navigationTitle("Sessions")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Opponent, drill, exercise, notes…")
            .overlay(alignment: .bottomTrailing) {
                Button { showLog = true } label: {
                    AddButtonLabel()
                        .accessibilityLabel("Log a session")
                }
                .buttonStyle(PressableStyle())
                .padding(.trailing, 20)
                .padding(.bottom, 16)
            }
            .navigationDestination(for: Match.self) { MatchDetailView(match: $0) }
            .fullScreenCover(isPresented: $showLog) {
                SessionLogView()
            }
            .sheet(item: $editingPlay) { PlayFormView(session: $0) }
            .sheet(item: $editingTraining) { TrainingFormView(session: $0) }
            .sheet(item: $editingGym) { GymFormView(session: $0) }
            .alert(
                deleteTitle,
                isPresented: Binding(
                    get: { itemToDelete != nil },
                    set: { if !$0 { itemToDelete = nil } }
                ),
                presenting: itemToDelete
            ) { item in
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { delete(item) }
            } message: { item in
                Text(deleteMessage(for: item))
            }
        }
    }

    // MARK: - Empty

    private var emptyList: some View {
        VStack(spacing: 8) {
            Image(systemName: "figure.play")
                .font(.system(size: emptyGlyphSize))
                .foregroundStyle(.secondary)
            Text("No sessions yet")
                .font(.headline)
            Text("Tap the plus button to log your first session.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Rows

    @ViewBuilder
    private func cardContent(for item: SessionItem) -> some View {
        switch item {
        case .play(let session, let match):
            Button { editingPlay = session } label: {
                SessionCardLabel { PlaySessionRow(session: session, linkedMatch: match) }
            }
            .buttonStyle(.plain)
        case .match(let match):
            NavigationLink(value: match) {
                SessionCardLabel { MatchRow(match: match) }
            }
            .buttonStyle(.plain)
        case .training(let session):
            Button { editingTraining = session } label: {
                SessionCardLabel { TrainingSessionRow(session: session) }
            }
            .buttonStyle(.plain)
        case .gym(let session):
            Button { editingGym = session } label: {
                SessionCardLabel { GymSessionRow(session: session) }
            }
            .buttonStyle(.plain)
        }
    }

    private func card(for item: SessionItem) -> some View {
        cardContent(for: item)
            .cardStyle()
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { itemToDelete = item } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .contextMenu {
                Button(role: .destructive) { itemToDelete = item } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
    }

    private var deleteTitle: String {
        guard let itemToDelete else { return "Delete this record?" }
        switch itemToDelete {
        case .match:
            return "Delete this match?"
        case .play, .training, .gym:
            return "Delete this session?"
        }
    }

    private func deleteMessage(for item: SessionItem) -> String {
        switch item {
        case .play(_, let match) where match != nil:
            return "This removes the session and its score. It can't be undone."
        case .play:
            return "This removes the session. It can't be undone."
        case .match:
            return "This removes the match. It can't be undone."
        case .training:
            return "This removes the session and its drills. It can't be undone."
        case .gym:
            return "This removes the session and its exercises. It can't be undone."
        }
    }

    private func delete(_ item: SessionItem) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
            switch item {
            case .play(let session, let match):
                if let match { context.delete(match) }
                context.delete(session)
            case .match(let match): context.delete(match)
            case .training(let session): context.delete(session)
            case .gym(let session): context.delete(session)
            }
        }
        WidgetSnapshotRefresher.refresh(context: context)
        itemToDelete = nil
    }

    // MARK: - Data

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var allItems: [SessionItem] {
        SessionGrouping.items(
            playSessions: playSessions,
            matches: matches,
            trainingSessions: trainingSessions,
            gymSessions: gymSessions
        )
    }

    private func items(from allItems: [SessionItem]) -> [SessionItem] {
        guard !query.isEmpty else { return allItems }
        return allItems.filter { item in
            switch item {
            case .play(let session, let match):
                matchesPlay(session) || (match.map { matchesMatch($0) } ?? false)
            case .match(let match): matchesMatch(match)
            case .training(let session): matchesTraining(session)
            case .gym(let session): matchesGym(session)
            }
        }
    }

    private func matchesPlay(_ session: PlaySession) -> Bool {
        guard !query.isEmpty else { return true }
        return session.opponents.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || session.location?.localizedCaseInsensitiveContains(query) == true
            || session.notes?.localizedCaseInsensitiveContains(query) == true
            || session.discipline.label.localizedCaseInsensitiveContains(query)
            || session.intensity?.label.localizedCaseInsensitiveContains(query) == true
    }

    private func matchesMatch(_ match: Match) -> Bool {
        guard !query.isEmpty else { return true }
        return match.opponent.localizedCaseInsensitiveContains(query)
            || match.partner.localizedCaseInsensitiveContains(query)
            || match.notes?.localizedCaseInsensitiveContains(query) == true
            || match.tournament?.name.localizedCaseInsensitiveContains(query) == true
            || match.discipline.label.localizedCaseInsensitiveContains(query)
            || match.intensity?.label.localizedCaseInsensitiveContains(query) == true
            || match.opponentLevel?.label.localizedCaseInsensitiveContains(query) == true
    }

    private func matchesTraining(_ session: TrainingSession) -> Bool {
        guard !query.isEmpty else { return true }
        return session.focusAreas.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || session.drillsDescription.localizedCaseInsensitiveContains(query)
            || session.drillNames.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || session.notes?.localizedCaseInsensitiveContains(query) == true
            || session.intensity?.label.localizedCaseInsensitiveContains(query) == true
    }

    private func matchesGym(_ session: GymSession) -> Bool {
        guard !query.isEmpty else { return true }
        return session.focusAreas.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || session.workoutDescription.localizedCaseInsensitiveContains(query)
            || session.exerciseNames.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || session.notes?.localizedCaseInsensitiveContains(query) == true
    }
}

// MARK: - Play row

struct PlaySessionRow: View {
    let session: PlaySession
    var linkedMatch: Match? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label {
                    Text(AppFormat.duration(minutes: session.durationMinutes))
                } icon: {
                    Image(systemName: session.discipline.symbol)
                        .foregroundStyle(session.discipline.tint)
                }
                .font(.headline)
                Spacer()
                Text(AppFormat.dateTime(session.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Text(session.discipline.label)
                if let intensity = session.intensity {
                    Text(intensity.label)
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(intensityTint.opacity(0.15), in: Capsule())
                        .foregroundStyle(intensityTextTint)
                }
                Spacer()
                // The score summary below already names the opponent, so the
                // name only belongs here when there is no linked match.
                if linkedMatch == nil, !session.opponents.isEmpty {
                    Text(session.opponents.prefix(2).joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if let match = linkedMatch {
                Divider()
                scoreSummary(for: match)
            }
        }
        .padding(.vertical, 2)
    }

    private func scoreSummary(for match: Match) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(match.matchupTitle)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                OutcomeBadge(outcome: MatchLogic.outcome(match))
            }
            if !games(for: match).isEmpty {
                HStack(spacing: 8) {
                    ForEach(games(for: match), id: \.number) { game in
                        HStack(spacing: 4) {
                            Text("\(game.mine)")
                                .foregroundStyle(game.mine > game.theirs ? SmashColor.winText : Color.secondary)
                            Text("–")
                                .foregroundStyle(.secondary)
                            Text("\(game.theirs)")
                                .foregroundStyle(game.theirs > game.mine ? SmashColor.lossText : Color.secondary)
                        }
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.fill.tertiary, in: Capsule())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Game \(game.number): you \(game.mine), opponent \(game.theirs), \(gameResult(game))")
                    }
                }
            }
        }
    }

    private func games(for match: Match) -> [GameScore] {
        MatchLogic.displayGamePairs(
            myGameScores: match.myGameScores,
            opponentGameScores: match.opponentGameScores
        ).enumerated().map { index, pair in
            GameScore(number: index + 1, mine: pair.mine, theirs: pair.theirs)
        }
    }

    private func gameResult(_ game: GameScore) -> String {
        game.mine > game.theirs ? "won" : game.mine < game.theirs ? "lost" : "drew"
    }

    private struct GameScore {
        let number: Int
        let mine: Int
        let theirs: Int
    }

    /// Bright fill for the capsule; keep fills vivid in both modes.
    private var intensityTint: Color {
        switch session.intensity {
        case .easy: .green
        case .moderate: .orange
        case .hard: .red
        case nil: .gray
        }
    }

    /// Contrast-safe foreground for the same capsule in light mode.
    private var intensityTextTint: Color {
        switch session.intensity {
        case .easy: SmashColor.winText
        case .moderate: SmashColor.warningText
        case .hard: SmashColor.lossText
        case nil: Color.secondary
        }
    }
}

// MARK: - Training row

private struct TrainingSessionRow: View {
    let session: TrainingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label {
                    Text(AppFormat.duration(minutes: session.durationMinutes))
                } icon: {
                    Image(systemName: "dumbbell")
                        .foregroundStyle(SmashColor.training)
                }
                .font(.headline)
                Spacer()
                Text(AppFormat.dateTime(session.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !session.focusAreas.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(session.focusAreas, id: \.self) { focus in
                            Text(focus)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.blue.opacity(0.12), in: Capsule())
                                .foregroundStyle(SmashColor.training)
                        }
                    }
                }
            }
            if !session.drillEntries.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(session.drillEntries) { drill in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(drill.name)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                            Spacer(minLength: 6)
                            Text(drill.sets == 1 ? "1 set" : "\(drill.sets) sets")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            if let level = drill.intensity {
                                Text(level.label)
                                    .font(.caption)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(intensityTint(level).opacity(0.15), in: Capsule())
                                    .foregroundStyle(intensityTextTint(level))
                            }
                        }
                    }
                }
            }
            if !session.drillsDescription.isEmpty {
                Text(session.drillsDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }

    /// Bright fill, with a contrast-safe text token for the same chip.
    private func intensityTint(_ level: Intensity) -> Color {
        switch level {
        case .easy: .green
        case .moderate: .orange
        case .hard: .red
        }
    }

    private func intensityTextTint(_ level: Intensity) -> Color {
        switch level {
        case .easy: SmashColor.winText
        case .moderate: SmashColor.warningText
        case .hard: SmashColor.lossText
        }
    }
}

// MARK: - Gym row

private struct GymSessionRow: View {
    let session: GymSession

    var body: some View {
        let entries = session.exerciseEntries

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label {
                    Text(AppFormat.duration(minutes: session.durationMinutes))
                } icon: {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundStyle(SmashColor.gym)
                }
                .font(.headline)
                Spacer()
                Text(AppFormat.dateTime(session.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !session.focusAreas.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(session.focusAreas, id: \.self) { focus in
                            Text(focus)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(SmashColor.gym.opacity(0.12), in: Capsule())
                                .foregroundStyle(SmashColor.gym)
                        }
                    }
                }
            }
            if !entries.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(entries) { exercise in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(exercise.name)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                            Spacer(minLength: 6)
                            Text("\(exercise.sets) × \(exercise.reps)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            if let weight = exercise.weightLabel {
                                Text(weight)
                                    .font(.caption)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(SmashColor.gym.opacity(0.15), in: Capsule())
                                    .foregroundStyle(SmashColor.gym)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            if !session.workoutDescription.isEmpty {
                Text(session.workoutDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    SessionsView()
        .modelContainer(PreviewContainer.container)
}
