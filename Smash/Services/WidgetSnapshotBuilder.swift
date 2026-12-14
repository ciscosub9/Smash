import Foundation
import SwiftData

/// Builds the small snapshot shown on the Home Screen. Everything is derived
/// from the same stats and rating code the Dashboard uses, so the widget never
/// keeps a second copy of the scoring rules.
@MainActor
enum WidgetSnapshotBuilder {
    static func make(context: ModelContext, now: Date = .now) throws -> WidgetSnapshot {
        let period = DashboardPeriod.current
        let interval = Stats.interval(for: period.goalKind, at: now)
            ?? Stats.weekInterval(at: now)
            ?? DateInterval(start: now, duration: 0)

        let goalKind = PlayerGoal.kind
        let goalInterval = Stats.interval(for: goalKind, at: now) ?? interval

        // Fetch only what the snapshot can use: the current period and the
        // goal window, plus one day so sessions crossing midnight still
        // contribute their minutes. Matches have no lower bound because the
        // rating is career-long; future-dated rows are ignored downstream.
        let calendar = Calendar.current
        let dayEarlier = { (date: Date) in
            calendar.date(byAdding: .day, value: -1, to: date) ?? date
        }
        let sessionCutoff = dayEarlier(min(interval.start, goalInterval.start))

        let play = try context.fetch(
            FetchDescriptor<PlaySession>(
                predicate: #Predicate { $0.date >= sessionCutoff },
                sortBy: [SortDescriptor(\.date)]
            )
        )
        let training = try context.fetch(
            FetchDescriptor<TrainingSession>(
                predicate: #Predicate { $0.date >= sessionCutoff },
                sortBy: [SortDescriptor(\.date)]
            )
        )
        let gym = try context.fetch(
            FetchDescriptor<GymSession>(
                predicate: #Predicate { $0.date >= sessionCutoff },
                sortBy: [SortDescriptor(\.date)]
            )
        )
        let matches = try context.fetch(
            FetchDescriptor<Match>(sortBy: [SortDescriptor(\.date)])
        )

        let periodMatches = Stats.matches(matches, in: interval, now: now)
        let counts = MatchLogic.outcomeCounts(of: periodMatches)
        let rating = CoachInsights.rating(matches: matches, now: now)
        let goalCount = Stats.sessions(
            play: play, training: training, gym: gym, in: goalInterval, now: now
        )
        let goalTarget = goalKind.clampedTarget(PlayerGoal.target)

        let appearanceRaw = UserDefaults.standard.string(forKey: AppearancePreference.storageKey)
            ?? AppearancePreference.dark.rawValue

        return WidgetSnapshot(
            appearance: WidgetAppearance(rawValue: appearanceRaw) ?? .dark,
            periodLabel: period == .weekly ? "This week" : "This month",
            formRating: rating.current,
            formTrend: rating.trend,
            wins: counts.wins,
            losses: counts.losses,
            draws: counts.draws,
            // The widget shows this beside a decided-only loss rate, so draws
            // must stay out of this denominator too.
            winRate: WidgetSnapshot.decidedWinRate(wins: counts.wins, losses: counts.losses),
            matchesPlayed: periodMatches.count,
            courtMinutes: Stats.totalMinutes(
                play: play, training: training, gym: gym, in: interval, now: now
            ),
            ratedMatches: rating.matchesRated,
            goalLabel: goalKind == .none ? "Goal off" : "\(goalKind.label) goal",
            goalCount: goalCount,
            goalTarget: goalTarget,
            updatedAt: now
        )
    }
}
