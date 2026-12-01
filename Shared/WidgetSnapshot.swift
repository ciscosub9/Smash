import Foundation

/// Appearance selected in Smash Settings. The widget follows System when the
/// user picked System, and otherwise uses the explicit Light or Dark choice.
nonisolated enum WidgetAppearance: String, Codable, Sendable {
    case system
    case light
    case dark
}

/// Small, private snapshot written by the app and read by the widgets.
/// It contains no raw session or match records.
nonisolated struct WidgetSnapshot: Codable, Sendable {
    var version = 1
    var appearance: WidgetAppearance = .dark
    var periodLabel = "This week"
    var formRating = 0
    var formTrend = 0
    var wins = 0
    var losses = 0
    var draws = 0
    var winRate = 0.0
    var matchesPlayed = 0
    var courtMinutes = 0
    var ratedMatches = 0
    var goalLabel = "Weekly goal"
    var goalCount = 0
    var goalTarget = 3
    var updatedAt = Date()
    /// Set when the stored numbers belong to an earlier period. The widget
    /// shows a refresh prompt instead of old numbers under a new date.
    var needsRefresh = false

    private enum CodingKeys: String, CodingKey {
        case version, appearance, periodLabel, formRating, formTrend
        case wins, losses, draws, winRate, matchesPlayed, courtMinutes
        case ratedMatches, goalLabel, goalCount, goalTarget, updatedAt, needsRefresh
    }

    var goalProgress: Double {
        guard goalTarget > 0 else { return 0 }
        return min(max(Double(goalCount) / Double(goalTarget), 0), 1)
    }

    /// Draws aren't wins or losses, so they don't belong in either rate.
    var decidedMatches: Int { wins + losses }

    /// Matches the Dashboard's decided-only win rate, so the two surfaces
    /// never disagree for a period that contains draws.
    static func decidedWinRate(wins: Int, losses: Int) -> Double {
        let decided = wins + losses
        guard decided > 0 else { return 0 }
        return Double(wins) / Double(decided)
    }

    var lossRate: Double {
        guard decidedMatches > 0 else { return 0 }
        return Double(losses) / Double(decidedMatches)
    }

    /// The widget only re-reads a snapshot written by the app. When a new week
    /// or month starts, old numbers must not keep the old period's label.
    func isCurrent(at now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard !needsRefresh,
              let period = Self.interval(for: periodLabel, at: now, calendar: calendar),
              Self.contains(now, in: period),
              Self.contains(updatedAt, in: period) else { return false }
        guard goalLabel != "Goal off" else { return true }
        guard let goal = Self.interval(for: goalLabel, at: now, calendar: calendar) else { return false }
        return Self.contains(now, in: goal) && Self.contains(updatedAt, in: goal)
    }

    /// The next time the widget should check for a newer snapshot. Period ends
    /// matter more than the usual 15-minute poll: a week or month change must
    /// stop old numbers from being shown as current.
    func nextRefreshDate(at now: Date = .now, calendar: Calendar = .current) -> Date {
        var next = calendar.date(byAdding: .minute, value: 15, to: now)
            ?? now.addingTimeInterval(15 * 60)
        for label in [periodLabel, goalLabel] {
            guard let interval = Self.interval(for: label, at: now, calendar: calendar),
                  let boundary = calendar.date(byAdding: .second, value: 1, to: interval.end) else { continue }
            if boundary < next { next = boundary }
        }
        return next
    }

    /// Keeps the appearance and goal cadence from the stored snapshot, but
    /// drops every number that belongs to the old period.
    func awaitingRefresh(at now: Date = .now) -> WidgetSnapshot {
        var result = self
        result.wins = 0
        result.losses = 0
        result.draws = 0
        result.winRate = 0
        result.matchesPlayed = 0
        result.courtMinutes = 0
        result.ratedMatches = 0
        result.goalCount = 0
        result.needsRefresh = true
        result.updatedAt = now
        return result
    }

    private static func interval(for label: String, at date: Date, calendar: Calendar) -> DateInterval? {
        switch label {
        case "This week", "Weekly goal":
            var mondayFirst = calendar
            mondayFirst.firstWeekday = 2
            return mondayFirst.dateInterval(of: .weekOfYear, for: date)
        case "This month", "Monthly goal":
            return calendar.dateInterval(of: .month, for: date)
        default:
            return nil
        }
    }

    private static func contains(_ date: Date, in interval: DateInterval) -> Bool {
        date >= interval.start && date < interval.end
    }

    var hasData: Bool {
        matchesPlayed > 0 || courtMinutes > 0 || goalCount > 0
    }

    var hasRatedMatches: Bool { ratedMatches > 0 }

    nonisolated static let placeholder = WidgetSnapshot(
        appearance: .dark,
        periodLabel: "This week",
        formRating: 1428,
        formTrend: 18,
        wins: 4,
        losses: 1,
        draws: 0,
        winRate: 0.8,
        matchesPlayed: 5,
        courtMinutes: 495,
        ratedMatches: 5,
        goalLabel: "Weekly goal",
        goalCount: 2,
        goalTarget: 3
    )
}

extension WidgetSnapshot {
    /// Older builds wrote fewer fields. Missing values get their defaults so
    /// an update never makes the widget throw away an existing snapshot.
    nonisolated init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? 1
        appearance = try values.decodeIfPresent(WidgetAppearance.self, forKey: .appearance) ?? .dark
        periodLabel = try values.decodeIfPresent(String.self, forKey: .periodLabel) ?? "This week"
        formRating = try values.decodeIfPresent(Int.self, forKey: .formRating) ?? 0
        formTrend = try values.decodeIfPresent(Int.self, forKey: .formTrend) ?? 0
        wins = try values.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        losses = try values.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        draws = try values.decodeIfPresent(Int.self, forKey: .draws) ?? 0
        winRate = try values.decodeIfPresent(Double.self, forKey: .winRate) ?? 0
        matchesPlayed = try values.decodeIfPresent(Int.self, forKey: .matchesPlayed) ?? 0
        courtMinutes = try values.decodeIfPresent(Int.self, forKey: .courtMinutes) ?? 0
        ratedMatches = try values.decodeIfPresent(Int.self, forKey: .ratedMatches) ?? 0
        goalLabel = try values.decodeIfPresent(String.self, forKey: .goalLabel) ?? "Weekly goal"
        goalCount = try values.decodeIfPresent(Int.self, forKey: .goalCount) ?? 0
        goalTarget = try values.decodeIfPresent(Int.self, forKey: .goalTarget) ?? 3
        updatedAt = try values.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        needsRefresh = try values.decodeIfPresent(Bool.self, forKey: .needsRefresh) ?? false
    }
}

/// Shared storage between the app and its widgets. The App Group entitlement
/// is what makes this suite visible to both processes.
nonisolated enum WidgetSnapshotService {
    static let groupIdentifier = "group.com.smashapp.smash"
    static let storageKey = "SmashWidgetSnapshot"

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: groupIdentifier)
    }

    static func write(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults?.set(data, forKey: storageKey)
    }

    static func read() -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}

nonisolated enum WidgetFormat {
    /// Matches the app's abbreviated duration style.
    static func duration(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// Shorter form for tight widget columns, such as `1h 30m`.
    static func compactDuration(_ minutes: Int) -> String {
        guard minutes > 0 else { return "0m" }
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours == 0 { return "\(remainder)m" }
        if remainder == 0 { return "\(hours)h" }
        return "\(hours)h \(remainder)m"
    }

    static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }
}
