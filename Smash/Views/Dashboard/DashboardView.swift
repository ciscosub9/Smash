import SwiftUI
import SwiftData
import Charts

struct DashboardView: View {
    @Environment(SmashStore.self) private var store
    @Environment(CalendarClock.self) private var clock
    @Query(sort: \PlaySession.date, order: .reverse) private var playSessions: [PlaySession]
    @Query(sort: \TrainingSession.date, order: .reverse) private var trainingSessions: [TrainingSession]
    @Query(sort: \GymSession.date, order: .reverse) private var gymSessions: [GymSession]
    @Query(sort: \Match.date, order: .reverse) private var matches: [Match]

    /// Screenshots and UI tests can open the player card directly:
    /// `simctl launch com.smashapp.smash -settings`
    @State private var showProfile = CommandLine.arguments.contains("-settings")
    @State private var showSearch = false
    /// Screenshots can open the tip jar directly: `simctl launch … -tips`.
    @State private var showTipJar = CommandLine.arguments.contains("-tips")
    @AppStorage(PlayerProfile.avatarKey) private var playerAvatar = PlayerProfile.defaultAvatar
    @AppStorage(PlayerProfile.avatarColorKey) private var playerAvatarColor = PlayerProfile.defaultAvatarColor
    @AppStorage(AppearancePreference.storageKey) private var appearanceRaw = AppearancePreference.dark.rawValue
    @AppStorage(PlayerGoal.kindKey) private var goalKindRaw = GoalKind.weekly.rawValue
    @AppStorage(PlayerGoal.targetKey) private var goalTarget = 3
    @AppStorage(DashboardPeriod.storageKey) private var dashboardPeriodRaw = DashboardPeriod.Period.weekly.rawValue
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Rating and Coach's Corner replay every match, so build them only when
    /// the data or the day changes, not on every body pass.
    @State private var coachDeck: CoachDeck?

    private struct CoachDeck {
        let rating: FormRating
        let insights: [CoachInsight]
    }

    /// The scheme actually in effect — an explicit preference, or the system's.
    private var isDark: Bool {
        (AppearancePreference(rawValue: appearanceRaw)?.colorScheme ?? systemColorScheme) == .dark
    }

    /// Greeting block at the top of the Dashboard. The avatar, hello and the
    /// three top actions share one row so nothing sits on a separate bar. The
    /// name is whatever the player added to their profile, and "Shuttler"
    /// stands in until they do, so the tab always opens as a hello.
    private var greetingHeader: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Button {
                    showProfile = true
                } label: {
                    ToolbarAvatarView(name: playerAvatar, color: playerAvatarColor)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(PressableStyle())
                .sensoryFeedback(.selection, trigger: showProfile)
                .accessibilityLabel("Profile")

                Text("Hey \(greetingName)")
                    .font(.title.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .truncationMode(.tail)
                    .accessibilityElement(children: .combine)

                Spacer(minLength: 4)

                headerButton("magnifyingglass", label: "Search everything") {
                    showSearch = true
                }

                headerButton(
                    "cup.and.heat.waves.fill",
                    label: "Buy the developer a coffee",
                    tint: TipStyle.coffee(isDark: isDark)
                ) {
                    showTipJar = true
                }

                headerButton(
                    isDark ? "sun.max.fill" : "moon.fill",
                    label: isDark ? "Switch to light mode" : "Switch to dark mode"
                ) {
                    appearanceRaw = (isDark ? AppearancePreference.light : .dark).rawValue
                }
                .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: isDark)
                .sensoryFeedback(.selection, trigger: appearanceRaw)
            }
            // The avatar's circle paints a couple of points inside its frame,
            // so nudge the row back to sit optically level with the title's
            // first glyph below it.
            .offset(x: -2)

            Text("Dashboard")
                .font(.title2.bold())
        }
    }

    private func headerButton(
        _ symbol: String,
        label: String,
        tint: Color = .primary,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(.body, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .contentTransition(.symbolEffect(.replace))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    /// The player's profile name, trimmed; "Shuttler" when it's empty.
    private var greetingName: String {
        let name = PlayerProfile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Shuttler" : name
    }

    var body: some View {
        // Cheap values only. Each card computes its own numbers when it
        // appears, so a sheet or an off-screen card doesn't force a full scan.
        let period = self.period
        let interval = self.periodInterval
        let periodWord = self.periodWord

        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    self.greetingHeader
                    Deferred {
                        self.statGrid(
                            periodWord: periodWord,
                            matches: self.periodMatches(in: interval),
                            sessions: self.periodSessions(in: interval)
                        )
                    }
                    Deferred {
                        if let deck = coachDeck { coachDeckView(deck) }
                    }
                    Deferred {
                        if let goal = self.goalProgress { self.goalCard(progress: goal) }
                    }
                    Deferred { self.activityChart(activity: self.activity(in: interval), period: period) }
                    Deferred { self.recentMatches(matches: Array(self.matches.prefix(3))) }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationDestination(for: Match.self) { match in
                MatchDetailView(match: match)
            }
            .onChange(of: deckKey, initial: true) { _, _ in coachDeck = makeCoachDeck() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showProfile) {
                ProfileView()
            }
            .sheet(isPresented: $showSearch) {
                GlobalSearchView()
            }
            .sheet(isPresented: $showTipJar) {
                TipJarView()
            }
        }
    }

    // MARK: - Stats

    /// One setting switches the four stat cards and the chart between the
    /// current calendar week and the current calendar month.
    private var period: DashboardPeriod.Period {
        DashboardPeriod.Period(rawValue: dashboardPeriodRaw) ?? .weekly
    }

    /// Read from the shared clock so this view recomputes at midnight, not
    /// only when a match or setting changes.
    private var now: Date { clock.date }

    private var periodInterval: DateInterval? {
        Stats.interval(for: period.goalKind, at: now)
    }

    private func activity(in interval: DateInterval?) -> [DayActivity] {
        if let interval {
            return Stats.dailyActivity(
                play: playSessions, training: trainingSessions, gym: gymSessions,
                in: interval, now: now
            )
        }
        return Stats.dailyActivity(
            play: playSessions, training: trainingSessions, gym: gymSessions,
            endingOn: now, days: 7
        )
    }

    private func periodSessions(in interval: DateInterval?) -> Int {
        guard let interval else { return 0 }
        return Stats.sessions(
            play: playSessions, training: trainingSessions, gym: gymSessions,
            in: interval, now: now
        )
    }

    private func periodMatches(in interval: DateInterval?) -> [Match] {
        guard let interval else { return matches }
        return Stats.matches(matches, in: interval, now: now)
    }

    private var periodWord: String { period == .weekly ? "week" : "month" }

    private func statGrid(periodWord: String, matches: [Match], sessions: Int) -> some View {
        let decidedMatches = matches.filter { MatchLogic.outcome($0) != .draw }

        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            StatCard(
                title: "Sessions this \(periodWord)",
                value: "\(sessions)",
                symbol: "figure.play",
                tint: SmashColor.winText,
                caption: "play + training + gym sessions"
            )
            StatCard(
                title: "Matches",
                value: "\(matches.count)",
                symbol: "trophy",
                tint: SmashColor.partnerText,
                caption: "played this \(periodWord)"
            )
            StatCard(
                title: "Win rate",
                value: winRateLabel(for: decidedMatches),
                symbol: "chart.line.uptrend.xyaxis",
                tint: SmashColor.infoText,
                caption: "of decided matches this \(periodWord)"
            )
            StatCard(
                title: "Loss rate",
                value: lossRateLabel(for: decidedMatches),
                symbol: "chart.line.downtrend.xyaxis",
                tint: SmashColor.lossText,
                caption: "of decided matches this \(periodWord)"
            )
        }
    }

    private var goalKind: GoalKind { GoalKind(rawValue: goalKindRaw) ?? .none }

    private func winRateLabel(for decidedMatches: [Match]) -> String {
        let rate = MatchLogic.winRate(of: decidedMatches)
        return decidedMatches.isEmpty
            ? "–"
            : rate.formatted(.percent.precision(.fractionLength(0)))
    }

    private func lossRateLabel(for decidedMatches: [Match]) -> String {
        guard !decidedMatches.isEmpty else { return "–" }
        let losses = decidedMatches.filter { MatchLogic.outcome($0) == .loss }.count
        return (Double(losses) / Double(decidedMatches.count))
            .formatted(.percent.precision(.fractionLength(0)))
    }

    // MARK: - Goal
    //
    // v1 placement: a live progress card. The end-of-week recap / celebration
    // screen is intentionally left for a later design pass.

    private var goalProgress: (count: Int, target: Int, kind: GoalKind)? {
        guard goalKind != .none, let interval = Stats.interval(for: goalKind, at: now) else { return nil }
        let count = Stats.sessions(
            play: playSessions, training: trainingSessions, gym: gymSessions,
            in: interval, now: now
        )
        return (count, max(1, goalTarget), goalKind)
    }

    private func goalCard(progress: (count: Int, target: Int, kind: GoalKind)) -> some View {
        let isMet = progress.count >= progress.target
        let fraction = min(Double(progress.count) / Double(progress.target), 1)
        let remaining = max(progress.target - progress.count, 0)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(progress.kind == .weekly ? "Weekly goal" : "Monthly goal", systemImage: "target")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if isMet {
                    Label("Smashed!", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SmashColor.winText)
                        .contentTransition(.symbolEffect(.replace))
                } else {
                    Text("\(progress.count) of \(progress.target)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
            }

            ProgressView(value: fraction)
                .progressViewStyle(.linear)
                .tint(isMet ? .green : .accentColor)

            Text(isMet
                 ? "Goal met — \(progress.count) sessions this \(progress.kind.unit). See you on court."
                 : "\(remaining) session\(remaining == 1 ? "" : "s") to go this \(progress.kind.unit).")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .cardStyle()
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: isMet)
        .sensoryFeedback(.success, trigger: isMet)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            isMet
            ? "Goal smashed: \(progress.count) of \(progress.target) sessions this \(progress.kind.unit)"
            : "\(progress.count) of \(progress.target) sessions this \(progress.kind.unit), \(remaining) to go"
        )
    }

    // MARK: - Coach

    /// Career-long score, with a 30-day trend beside it. Keeping the score
    /// across gaps lets a player show it off; the recent trend still says
    /// whether their form is moving right now.
    private var formRating: FormRating {
        CoachInsights.rating(matches: matches, now: now)
    }

    private var deckKey: String {
        let day = Calendar.current.startOfDay(for: now).timeIntervalSince1970
        let fingerprint = matches.reduce(0) {
            $0 &+ $1.id.hashValue &+ $1.myGameScores.hashValue &+ $1.opponentGameScores.hashValue
        }
        return "\(matches.count)-\(Int(day))-\(fingerprint)"
    }

    private func makeCoachDeck() -> CoachDeck {
        let rating = formRating
        return CoachDeck(
            rating: rating,
            insights: CoachInsights.insights(matches: matches, now: now, rating: rating)
        )
    }

    private func coachDeckView(_ deck: CoachDeck) -> some View {
        VStack(spacing: 16) {
            CoachCornerView(insights: deck.insights)
            formRatingCard(rating: deck.rating)
        }
    }

    private func formRatingCard(rating: FormRating) -> some View {
        let hasRating = rating.matchesRated > 0
        let hasRecent = rating.recentMatchesRated > 0
        let rising = rating.trend >= 0

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Form rating", systemImage: "chart.line.uptrend.xyaxis")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                // A flat window is neither a positive nor a negative trend.
                Text(hasRecent
                     ? "\(rating.trendLabel) · 30 days"
                     : (hasRating ? "No recent matches" : "No matches yet"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        hasRecent
                            ? (rising ? SmashColor.winText : SmashColor.lossText)
                            : Color.secondary
                    )
                    .monospacedDigit()
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(rating.current)")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .contentTransition(.numericText())
                Text(hasRating ? rating.matchesRatedLabel : "log matches to get a rating")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("Wins lift it, losses drop it. Draws sit in the middle.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            hasRating
                ? "Form rating \(rating.current), \(hasRecent ? "\(rating.trendLabel) over 30 days" : "no recent matches")"
                : "Form rating \(rating.current), not rated yet"
        )
    }

    // MARK: - Chart

    private func activityChart(activity: [DayActivity], period: DashboardPeriod.Period) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(period == .weekly ? "This week" : "This month")
                    .font(.headline)
                Text("sessions by day")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Chart(Array(activity.enumerated()), id: \.element.id) { index, day in
                BarMark(
                    x: .value("Day", "\(index)"),
                    y: .value("Sessions", day.playCount)
                )
                .foregroundStyle(by: .value("Type", "Play"))
                .accessibilityLabel(Text(day.day, format: .dateTime.weekday(.wide).day().month()))
                .accessibilityValue("\(day.playCount) play session\(day.playCount == 1 ? "" : "s")")
                .accessibilityHidden(day.playCount == 0)

                BarMark(
                    x: .value("Day", "\(index)"),
                    y: .value("Sessions", day.trainingCount)
                )
                .foregroundStyle(by: .value("Type", "Training"))
                .accessibilityLabel(Text(day.day, format: .dateTime.weekday(.wide).day().month()))
                .accessibilityValue("\(day.trainingCount) training session\(day.trainingCount == 1 ? "" : "s")")
                .accessibilityHidden(day.trainingCount == 0)

                BarMark(
                    x: .value("Day", "\(index)"),
                    y: .value("Sessions", day.gymCount)
                )
                .foregroundStyle(by: .value("Type", "Gym"))
                .accessibilityLabel(Text(day.day, format: .dateTime.weekday(.wide).day().month()))
                .accessibilityValue("\(day.gymCount) gym session\(day.gymCount == 1 ? "" : "s")")
                .accessibilityHidden(day.gymCount == 0)
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let index = value.as(String.self).flatMap(Int.init),
                           activity.indices.contains(index) {
                            if activity.count > 10 {
                                Text(activity[index].day, format: .dateTime.day())
                            } else {
                                Text(activity[index].day, format: .dateTime.weekday(.narrow))
                            }
                        }
                    }
                }
            }
            .chartForegroundStyleScale([
                "Play": Color.green,
                "Training": Color.blue,
                "Gym": SmashColor.gym,
            ])
            .chartLegend(position: .bottom)
            .frame(height: 180)
        }
        .cardStyle()
    }

    // MARK: - Recent matches

    private func recentMatches(matches: [Match]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recent matches")
                .font(.headline)

            if matches.isEmpty {
                Text("No matches yet. Log one from the Sessions tab.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { index, match in
                        NavigationLink(value: match) {
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(match.matchupTitle)
                                        .font(.subheadline.weight(.semibold))
                                    Text(AppFormat.dateTime(match.date))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                OutcomeBadge(outcome: MatchLogic.outcome(match))
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < matches.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }
}

// MARK: - Global search

struct GlobalSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PlaySession.date, order: .reverse) private var playSessions: [PlaySession]
    @Query(sort: \TrainingSession.date, order: .reverse) private var trainingSessions: [TrainingSession]
    @Query(sort: \GymSession.date, order: .reverse) private var gymSessions: [GymSession]
    @Query(sort: \Match.date, order: .reverse) private var matches: [Match]
    @Query(sort: \Tournament.startDate, order: .reverse) private var tournaments: [Tournament]
    @Query(sort: \Player.name) private var players: [Player]

    @State private var searchText = ""
    @State private var editingTournament: Tournament?
    @State private var editingPlayer: Player?
    @State private var editingPlay: PlaySession?
    @State private var editingTraining: TrainingSession?
    @State private var editingGym: GymSession?

    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        // Each filter scans a full store; run it once per body pass.
        let filteredPlayers = self.filteredPlayers
        let filteredMatches = self.filteredMatches
        let filteredPlay = self.filteredPlay
        let filteredTraining = self.filteredTraining
        let filteredGym = self.filteredGym
        let filteredTournaments = self.filteredTournaments

        NavigationStack {
            List {
                if query.isEmpty {
                    EmptyStateView(
                        symbol: "magnifyingglass",
                        title: "Search everything",
                        message: "Find players, matches, drills, exercises, tournaments, and notes."
                    )
                } else if filteredPlayers.isEmpty && filteredMatches.isEmpty && filteredPlay.isEmpty && filteredTraining.isEmpty && filteredGym.isEmpty && filteredTournaments.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    if !filteredPlayers.isEmpty {
                        Section("Players") {
                            ForEach(filteredPlayers) { player in
                                Button { editingPlayer = player } label: {
                                    PlayerSearchRow(player: player)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if !filteredMatches.isEmpty {
                        Section("Matches") {
                            ForEach(filteredMatches) { match in
                                NavigationLink(value: match) {
                                    MatchRow(match: match)
                                }
                            }
                        }
                    }
                    if !filteredPlay.isEmpty {
                        Section("Play") {
                            ForEach(filteredPlay) { session in
                                Button { editingPlay = session } label: {
                                    PlaySearchRow(session: session)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if !filteredTraining.isEmpty {
                        Section("Training") {
                            ForEach(filteredTraining) { session in
                                Button { editingTraining = session } label: {
                                    TrainingSearchRow(session: session)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if !filteredGym.isEmpty {
                        Section("Gym") {
                            ForEach(filteredGym) { session in
                                Button { editingGym = session } label: {
                                    GymSearchRow(session: session)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if !filteredTournaments.isEmpty {
                        Section("Tournaments") {
                            ForEach(filteredTournaments) { tournament in
                                Button { editingTournament = tournament } label: {
                                    TournamentSearchRow(tournament: tournament)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Opponents, places, drills, exercises, notes…")
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Match.self) { match in
                MatchDetailView(match: match)
            }
            .sheet(item: $editingTournament) { tournament in
                TournamentFormView(tournament: tournament)
            }
            .sheet(item: $editingPlayer) { player in
                PlayerFormView(player: player)
            }
            .sheet(item: $editingPlay) { session in
                PlayFormView(session: session)
            }
            .sheet(item: $editingTraining) { session in
                TrainingFormView(session: session)
            }
            .sheet(item: $editingGym) { session in
                GymFormView(session: session)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func contains(_ text: String?) -> Bool {
        guard let text, !text.isEmpty else { return false }
        return text.localizedCaseInsensitiveContains(query)
    }

    private var filteredPlayers: [Player] {
        guard !query.isEmpty else { return [] }
        return players.filter { player in
            contains(player.name)
            || contains(player.notes)
            || contains(player.level?.label)
        }
    }

    private var filteredMatches: [Match] {
        guard !query.isEmpty else { return [] }
        return matches.filter { match in
            contains(match.opponent)
            || contains(match.partner)
            || match.myGameScores.contains(where: { "\($0)".contains(query) })
            || match.opponentGameScores.contains(where: { "\($0)".contains(query) })
            || contains(match.notes)
            || contains(match.discipline.label)
            || contains(match.pointSystem.label)
            || contains(match.intensity?.label)
            || contains(match.opponentLevel?.label)
            || contains(match.tournament?.name)
        }
    }

    private var filteredPlay: [PlaySession] {
        guard !query.isEmpty else { return [] }
        return playSessions.filter { session in
            session.opponents.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || contains(session.location)
            || contains(session.notes)
            || contains(session.discipline.label)
            || contains(session.intensity?.label)
        }
    }

    private var filteredTraining: [TrainingSession] {
        guard !query.isEmpty else { return [] }
        return trainingSessions.filter { session in
            session.focusAreas.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || contains(session.drillsDescription)
            || session.drillNames.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || contains(session.notes)
            || contains(session.intensity?.label)
        }
    }

    private var filteredGym: [GymSession] {
        guard !query.isEmpty else { return [] }
        return gymSessions.filter { session in
            session.focusAreas.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || contains(session.workoutDescription)
            || session.exerciseNames.contains(where: { $0.localizedCaseInsensitiveContains(query) })
            || contains(session.notes)
        }
    }

    private var filteredTournaments: [Tournament] {
        guard !query.isEmpty else { return [] }
        return tournaments.filter { tournament in
            contains(tournament.name)
            || contains(tournament.strategyNotes)
            || contains(tournament.type.label)
            || contains(tournament.placement?.label)
        }
    }
}

private struct PlayerSearchRow: View {
    let player: Player

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(player.name, systemImage: "person.crop.circle.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let level = player.level {
                    Text(level.label)
                        .font(.caption)
                        .foregroundStyle(SmashColor.warningText)
                }
            }
            if let notes = player.notes, !notes.isEmpty {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}

private struct PlaySearchRow: View {
    let session: PlaySession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(AppFormat.duration(minutes: session.durationMinutes), systemImage: "figure.play")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(AppFormat.dateTime(session.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text([session.discipline.label, session.location, session.opponents.joined(separator: ", ")]
                .compactMap { $0?.isEmpty == false ? $0 : nil }
                .joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }
}

private struct TrainingSearchRow: View {
    let session: TrainingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(AppFormat.duration(minutes: session.durationMinutes), systemImage: "dumbbell")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(AppFormat.dateTime(session.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            let detail = (session.drillNames + session.focusAreas)
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !detail.isEmpty {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}

private struct GymSearchRow: View {
    let session: GymSession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(AppFormat.duration(minutes: session.durationMinutes), systemImage: "figure.strengthtraining.traditional")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(AppFormat.dateTime(session.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            let detail = (session.exerciseNames + session.focusAreas)
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !detail.isEmpty {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }
}

private struct TournamentSearchRow: View {
    let tournament: Tournament

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(tournament.name, systemImage: tournament.type.symbol)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let placement = tournament.placement {
                    Text(placement.label)
                        .font(.caption)
                        .foregroundStyle(SmashColor.warningText)
                }
            }
            Text("\(tournament.type.label) · \(dateText)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var dateText: String {
        if let end = tournament.endDate {
            "\(AppFormat.date(tournament.startDate)) to \(AppFormat.date(end))"
        } else {
            AppFormat.date(tournament.startDate)
        }
    }
}

/// Builds its content only once the card is on screen. The dashboard's
/// derived values are expensive on large histories and sheets should not
/// force a full recomputation.
private struct Deferred<Content: View>: View {
    private let make: () -> Content
    @State private var appeared = false

    init(@ViewBuilder make: @escaping () -> Content) { self.make = make }

    var body: some View {
        Group {
            if appeared {
                make()
            } else {
                // A zero-sized placeholder never calls onAppear inside a
                // LazyVStack, which left every Dashboard card hidden.
                Color.clear.frame(height: 1)
            }
        }
        .onAppear { appeared = true }
    }
}

#Preview {
    DashboardView()
        .modelContainer(PreviewContainer.container)
        .environment(SmashStore(syncMode: .local))
        .environment(CalendarClock())
}
