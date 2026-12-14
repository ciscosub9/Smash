import SwiftUI

// MARK: - Session colours

extension Discipline {
    /// The same colour the session log uses, so saved cards match the picker.
    var tint: Color {
        switch self {
        case .singles: .blue
        case .doubles: .purple
        case .mixedDoubles: .pink
        }
    }
}

// MARK: - Formatting helpers

enum AppFormat {
    /// "1h 30m" style duration label from minutes.
    static func duration(minutes: Int) -> String {
        let duration = Duration.seconds(minutes * 60)
        return duration.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// "Mon 16 Sep" style date label.
    static func date(_ date: Date) -> String {
        formatter.string(from: date)
    }

    /// "Nov 16, 2026, 6:30 PM" — or "18:30" in 24-hour mode.
    static func dateTime(_ date: Date) -> String {
        (dateTimeFormatters[TimePreference.format] ?? Self.defaultDateTimeFormatter).string(from: date)
    }

    /// Time portion only, following the player's clock preference.
    static func time(_ date: Date) -> String {
        (timeFormatters[TimePreference.format] ?? Self.defaultTimeFormatter).string(from: date)
    }

    private static let defaultDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, y, h:mm a"
        return formatter
    }()

    private static let defaultTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    /// One formatter per clock preference — built once, not on every call.
    private static let dateTimeFormatters: [TimePreference.Format: DateFormatter] = {
        var formatters: [TimePreference.Format: DateFormatter] = [:]
        for format in TimePreference.Format.allCases {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format == .twelveHour
                ? "MMM d, y, h:mm a"
                : "MMM d, y, HH:mm"
            formatters[format] = formatter
        }
        return formatters
    }()

    private static let timeFormatters: [TimePreference.Format: DateFormatter] = {
        var formatters: [TimePreference.Format: DateFormatter] = [:]
        for format in TimePreference.Format.allCases {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format == .twelveHour ? "h:mm a" : "HH:mm"
            formatters[format] = formatter
        }
        return formatters
    }()

}

/// Hours + minutes picker used for session and training durations.
struct DurationPicker: View {
    @Binding var totalMinutes: Int
    var hourRange: ClosedRange<Int> = 0...8
    var minuteStep: Int = 5

    private var hours: Int { totalMinutes / 60 }
    private var minutes: Int { totalMinutes % 60 }

    var body: some View {
        HStack(spacing: 0) {
            Picker("Hours", selection: Binding(
                get: { hours },
                set: { totalMinutes = max(minuteStep, $0 * 60 + minutes) }
            )) {
                ForEach(hourRange, id: \.self) { hour in
                    Text("\(hour) h").tag(hour)
                }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .clipped()

            Picker("Minutes", selection: Binding(
                get: { (minutes / minuteStep) * minuteStep },
                set: { totalMinutes = max(minuteStep, hours * 60 + $0) }
            )) {
                ForEach(Array(stride(from: 0, through: 55, by: minuteStep)), id: \.self) { minute in
                    Text("\(minute) m").tag(minute)
                }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .clipped()
        }
        .frame(height: 120)
        .sensoryFeedback(.selection, trigger: totalMinutes)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Date + time entry
//
/// Shared clock math for the date/time and time-only wheels. Keeping it in one
/// value means a fix can't land in one picker and miss the other.
private struct TimeClock {
    let date: Date
    let calendar: Calendar
    let is24Hour: Bool

    var hour: Int { calendar.component(.hour, from: date) }
    var minute: Int { calendar.component(.minute, from: date) }
    var isPM: Bool { hour >= 12 }
    var displayHour: Int {
        guard !is24Hour else { return hour }
        let base = hour % 12
        return base == 0 ? 12 : base
    }
    var hourRange: Range<Int> { is24Hour ? 0..<24 : 1..<13 }

    func replacing(hour shown: Int? = nil, minute: Int? = nil, period: Int? = nil) -> Date {
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        if let shown { parts.hour = is24Hour ? shown : (shown % 12) + (isPM ? 12 : 0) }
        if let minute { parts.minute = minute }
        if let period { parts.hour = (hour % 12) + (period == 1 ? 12 : 0) }
        return calendar.date(from: parts) ?? date
    }
}

private func is24HourFormat(_ raw: String) -> Bool {
    (TimePreference.Format(rawValue: raw) ?? .twelveHour) == .twentyFourHour
}

/// A date field that closes its calendar as soon as a day is picked. The
/// stock compact DatePicker leaves the calendar open until you tap somewhere
/// else, which makes a form feel stuck.
struct AutoClosingDatePicker: View {
    let title: String
    @Binding var date: Date
    var earliest: Date?
    var latest: Date?

    @State private var draft = Date.now
    @State private var showingCalendar = false

    init(
        _ title: String,
        selection: Binding<Date>,
        earliest: Date? = nil,
        latest: Date? = nil
    ) {
        self.title = title
        _date = selection
        self.earliest = earliest
        self.latest = latest
    }

    var body: some View {
        calendar(selection: $date)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay {
                Button {
                    draft = date
                    showingCalendar = true
                } label: {
                    Color.clear
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: showingCalendar)
                .accessibilityLabel(Text("\(title), \(AppFormat.date(date))"))
                .accessibilityHint("Choose a date")
            }
            .sheet(isPresented: $showingCalendar) {
                NavigationStack {
                    ScrollView {
                        calendar(selection: $draft)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                            .padding(20)
                    }
                    .navigationTitle(title)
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

    @ViewBuilder
    private func calendar(selection: Binding<Date>) -> some View {
        if let earliest, let latest {
            DatePicker(
                title,
                selection: selection,
                in: earliest...latest,
                displayedComponents: .date
            )
        } else if let earliest {
            DatePicker(
                title,
                selection: selection,
                in: earliest...,
                displayedComponents: .date
            )
        } else if let latest {
            DatePicker(
                title,
                selection: selection,
                in: ...latest,
                displayedComponents: .date
            )
        } else {
            DatePicker(
                title,
                selection: selection,
                displayedComponents: .date
            )
        }
    }
}

/// One control for "when". The AM/PM wheel exists only in 12-hour mode; in
/// 24-hour mode hours run 0–23 and no AM/PM is shown anywhere.
struct DateTimeEntry: View {
    @Binding var date: Date
    @AppStorage(TimePreference.storageKey) private var timeFormatRaw = TimePreference.Format.twelveHour.rawValue

    private var calendar: Calendar { .current }
    private var clock: TimeClock {
        TimeClock(date: date, calendar: calendar, is24Hour: is24HourFormat(timeFormatRaw))
    }
    private var is24Hour: Bool { clock.is24Hour }
    private var hour: Int { clock.hour }
    private var minute: Int { clock.minute }
    private var isPM: Bool { clock.isPM }
    private var displayHour: Int { clock.displayHour }
    private var hourRange: Range<Int> { clock.hourRange }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AutoClosingDatePicker(
                "Date",
                selection: datePreservingTime,
                latest: Date.now
            )

            HStack(spacing: 0) {
                Picker("Hour", selection: Binding(get: { displayHour }, set: setHour)) {
                    ForEach(hourRange, id: \.self) { value in
                        Text("\(value)").tag(value)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .clipped()

                Text(":")
                    .foregroundStyle(.secondary)

                Picker("Minute", selection: Binding(get: { minute }, set: setMinute)) {
                    ForEach(0..<60, id: \.self) { value in
                        Text(String(format: "%02d", value)).tag(value)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .clipped()

                if !is24Hour {
                    Picker("AM / PM", selection: Binding(get: { isPM ? 1 : 0 }, set: setPeriod)) {
                        Text("AM").tag(0)
                        Text("PM").tag(1)
                    }
                    .pickerStyle(.wheel)
                    .frame(width: 90)
                    .clipped()
                }
            }
            .frame(height: 100)
            .accessibilityElement(children: .contain)
        }
    }

    private var datePreservingTime: Binding<Date> {
        Binding(
            get: { date },
            set: { newDate in
                var parts = calendar.dateComponents([.year, .month, .day], from: newDate)
                parts.hour = hour
                parts.minute = minute
                date = capped(calendar.date(from: parts) ?? newDate)
            }
        )
    }

    private func setHour(_ shown: Int) { date = capped(clock.replacing(hour: shown)) }

    private func setMinute(_ value: Int) { date = capped(clock.replacing(minute: value)) }

    private func setPeriod(_ value: Int) { date = capped(clock.replacing(period: value)) }

    private func capped(_ value: Date) -> Date { min(value, Date.now) }
}

// MARK: - Start time
//
/// Time-only wheels for the Court time card. The AM/PM wheel is present only
/// when the player uses a 12-hour clock.
struct StartTimePicker: View {
    @Binding var time: Date
    @AppStorage(TimePreference.storageKey) private var timeFormatRaw = TimePreference.Format.twelveHour.rawValue

    private var calendar: Calendar { .current }
    private var clock: TimeClock {
        TimeClock(date: time, calendar: calendar, is24Hour: is24HourFormat(timeFormatRaw))
    }
    private var is24Hour: Bool { clock.is24Hour }
    private var hour: Int { clock.hour }
    private var minute: Int { clock.minute }
    private var isPM: Bool { clock.isPM }
    private var displayHour: Int { clock.displayHour }
    private var hourRange: Range<Int> { clock.hourRange }

    var body: some View {
        HStack(spacing: 0) {
            Picker("Hour", selection: Binding(get: { displayHour }, set: setHour)) {
                ForEach(hourRange, id: \.self) { value in
                    Text("\(value)").tag(value)
                }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .clipped()

            Text(":")
                .foregroundStyle(.secondary)

            Picker("Minute", selection: Binding(get: { minute }, set: setMinute)) {
                ForEach(0..<60, id: \.self) { value in
                    Text(String(format: "%02d", value)).tag(value)
                }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .clipped()

            if !is24Hour {
                Picker("AM / PM", selection: Binding(get: { isPM ? 1 : 0 }, set: setPeriod)) {
                    Text("AM").tag(0)
                    Text("PM").tag(1)
                }
                .pickerStyle(.wheel)
                .frame(width: 90)
                .clipped()
            }
        }
        .frame(height: 100)
        .accessibilityElement(children: .contain)
    }

    private func setHour(_ shown: Int) { time = capped(clock.replacing(hour: shown)) }

    private func setMinute(_ value: Int) { time = capped(clock.replacing(minute: value)) }

    private func setPeriod(_ value: Int) { time = capped(clock.replacing(period: value)) }

    /// A time later today can't be saved, so the wheels stop at now instead of
    /// showing a choice Save will refuse.
    private func capped(_ value: Date) -> Date { min(value, Date.now) }
}

/// Date, start time and duration in a single grouped-form row. Keeping them in
/// one view means the form doesn't draw separator lines between the controls.
struct SessionTimingFields: View {
    @Binding var day: Date
    @Binding var startTime: Date
    @Binding var durationMinutes: Int

    /// One body-text line of empty space between Date and Start time.
    @ScaledMetric(relativeTo: .body) private var lineGap: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AutoClosingDatePicker(
                "Date",
                selection: $day,
                latest: Date.now
            )

            Spacer(minLength: 0)
                .frame(height: lineGap)

            HStack {
                Text("Start time")
                Spacer()
                Text(AppFormat.time(startTime))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            StartTimePicker(time: Binding(
                get: { startTime },
                set: { startTime = min($0, Date.now) }
            ))

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Duration")
                    Spacer()
                    Text(AppFormat.duration(minutes: durationMinutes))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                DurationPicker(totalMinutes: $durationMinutes)
            }
        }
    }
}

/// A multiline note field with a visible Done capsule while editing. The
/// button is the same one the expense form uses, so notes across the app can
/// be dismissed without reaching for Return.
struct NoteField: View {
    let placeholder: String
    @Binding var text: String
    var lines: ClosedRange<Int> = 3...6

    @FocusState private var focused: Bool

    init(_ placeholder: String, text: Binding<String>, lines: ClosedRange<Int> = 3...6) {
        self.placeholder = placeholder
        _text = text
        self.lines = lines
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(lines)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { focused = false }

            if focused {
                Button("Done") { focused = false }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(width: 72)
                    .background(Color.accentColor.opacity(0.16), in: Capsule())
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Done editing note")
            }
        }
    }
}

// MARK: - Press feedback
//
// Feedback lands on press-down; the spring is critically damped so a card
// press doesn't bounce.

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 1.0), value: configuration.isPressed)
            .opacity(configuration.isPressed ? 0.9 : 1)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
}

// MARK: - Stat card

struct StatCard: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(value)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .contentTransition(.numericText())
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if let caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            tint.opacity(0.12),
            in: RoundedRectangle(cornerRadius: SmashRadius.tile, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: SmashRadius.tile, style: .continuous)
                .stroke(tint.opacity(0.25), lineWidth: 0.5)
        }
        .foregroundStyle(tint)
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

// MARK: - Outcome badge

struct OutcomeBadge: View {
    let outcome: MatchOutcome

    var body: some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(fill.opacity(0.15), in: Capsule())
            .foregroundStyle(textColor)
    }

    private var label: String {
        switch outcome {
        case .win: "Win"
        case .loss: "Loss"
        case .draw: "Draw"
        }
    }

    /// Bright brand colour for the capsule fill only.
    private var fill: Color {
        switch outcome {
        case .win: .green
        case .loss: .red
        case .draw: .orange
        }
    }

    /// Darkened foreground so small text clears WCAG AA in light mode.
    private var textColor: Color {
        switch outcome {
        case .win: SmashColor.winText
        case .loss: SmashColor.lossText
        case .draw: SmashColor.warningText
        }
    }
}

// MARK: - List row backgrounds

/// A grouped-list card look: rounded fill with a hairline edge so the card
/// still reads as a card in light mode, where the grouped background and the
/// secondary background are close in colour.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(
                .background.secondary,
                in: RoundedRectangle(cornerRadius: SmashRadius.card, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: SmashRadius.card, style: .continuous)
                    .stroke(.separator.opacity(0.35), lineWidth: 0.5)
            }
    }
}

extension View {
    func cardStyle() -> some View {
        modifier(CardBackground())
    }
}

// MARK: - Match row

/// One scored match in a list. Used by Sessions, Tournaments and Dashboard.
struct MatchRow: View {
    let match: Match

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(match.matchupTitle)
                    .font(.headline)
                Spacer(minLength: 8)
                OutcomeBadge(outcome: MatchLogic.outcome(match))
            }

            if !games.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(games, id: \.number) { game in
                            gameCard(game)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Text(match.pointSystem.label)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.fill.tertiary, in: Capsule())
                if match.tournament != nil {
                    Image(systemName: "medal")
                        .font(.caption)
                        .foregroundStyle(SmashColor.warningText)
                }
                Spacer()
                Text(AppFormat.dateTime(match.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func gameCard(_ game: GameScore) -> some View {
        VStack(spacing: 3) {
            Text("Game \(game.number)")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Text("\(game.mine)")
                    .foregroundStyle(game.mine > game.theirs ? SmashColor.winText : .secondary)
                Text("–")
                    .foregroundStyle(.tertiary)
                Text("\(game.theirs)")
                    .foregroundStyle(game.theirs > game.mine ? SmashColor.lossText : .secondary)
            }
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            .fill.tertiary,
            in: RoundedRectangle(cornerRadius: SmashRadius.chip, style: .continuous)
        )
    }

    private var games: [GameScore] {
        MatchLogic.displayGamePairs(
            myGameScores: match.myGameScores,
            opponentGameScores: match.opponentGameScores
        ).enumerated().map { index, pair in
            GameScore(number: index + 1, mine: pair.mine, theirs: pair.theirs)
        }
    }

    private struct GameScore {
        let number: Int
        let mine: Int
        let theirs: Int
    }
}

// MARK: - Floating add button

/// The same round plus button on Sessions, Players and Tournaments.
struct AddButtonLabel: View {
    var body: some View {
        Image(systemName: "plus")
            .font(.title2.weight(.semibold))
            // White on the brand green is only ~2:1 in dark mode; a dark glyph
            // stays legible on both the light and dark accent fills.
            .foregroundStyle(.black.opacity(0.85))
            .frame(width: 54, height: 54)
            .background(Color.accentColor, in: Circle())
            .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
    }
}

// MARK: - Avatar picker

/// The avatar + colour picker shared by onboarding and Profile. `compact`
/// reproduces the slightly tighter metrics used inside the Profile form.
struct AvatarPicker: View {
    @Binding var avatar: String
    @Binding var color: String
    var compact: Bool = false

    private var avatarHeight: CGFloat { compact ? 46 : 50 }
    private var swatchSize: CGFloat { compact ? 28 : 30 }
    private var selectionWidth: CGFloat { compact ? 2 : 2.5 }
    private var labelFont: Font { compact ? .subheadline.weight(.semibold) : .caption.weight(.semibold) }
    private var labelColor: Color { compact ? .primary : .secondary }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Select Avatar")
                    .font(labelFont)
                    .foregroundStyle(labelColor)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                    ForEach(PlayerProfile.avatarChoices, id: \.self) { icon in
                        Button { avatar = icon } label: {
                            AvatarView(name: icon, color: color)
                                .frame(height: avatarHeight)
                                .overlay {
                                    if avatar == icon {
                                        Circle().stroke(Color.accentColor, lineWidth: selectionWidth)
                                    }
                                }
                        }
                        .buttonStyle(PressableStyle())
                        .sensoryFeedback(.selection, trigger: avatar == icon)
                        .accessibilityLabel("Avatar \(icon)")
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Choose Colour")
                    .font(labelFont)
                    .foregroundStyle(labelColor)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(PlayerProfile.avatarColors, id: \.self) { hex in
                            Button { color = hex } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: swatchSize, height: swatchSize)
                                    .overlay {
                                        Circle()
                                            .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
                                        if color == hex {
                                            Circle()
                                                .stroke(Color.primary, lineWidth: selectionWidth)
                                                .padding(2)
                                        }
                                    }
                            }
                            .buttonStyle(PressableStyle())
                            .sensoryFeedback(.selection, trigger: color == hex)
                            .accessibilityLabel("Avatar Colour \(hex)")
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}

// MARK: - Goal controls

/// One goal picker used on the first run and in Profile. The target is chosen
/// from a list, so both screens read and write the same stored values.
struct GoalControls: View {
    @Binding var kindRaw: String
    @Binding var target: Int

    private var kind: GoalKind { GoalKind(rawValue: kindRaw) ?? .weekly }

    var body: some View {
        Group {
            Picker("Goal", selection: $kindRaw) {
                Text("Off").tag(GoalKind.none.rawValue)
                Text("Weekly").tag(GoalKind.weekly.rawValue)
                Text("Monthly").tag(GoalKind.monthly.rawValue)
            }
            .pickerStyle(.segmented)

            if kind != .none {
                Picker("Sessions each \(kind.unit)", selection: $target) {
                    ForEach(kind.targetRange, id: \.self) { count in
                        Text("\(count)").tag(count)
                    }
                }
                .pickerStyle(.menu)
            }
        }
        .onChange(of: kindRaw) { _, newKind in
            guard let cadence = GoalKind(rawValue: newKind), cadence != .none else { return }
            let bounded = cadence.clampedTarget(target)
            if bounded != target { target = bounded }
        }
    }
}
