import Foundation
import Testing
import SwiftData
@testable import Smash

// MARK: - Deterministic month seed
//
// Every date below is built from an explicit Gregorian UTC calendar. The seed
// covers all of October 2026, the last night of October, and the first three
// days of November 2026. "Now" for the pure-stat tests is 2026-11-01 03:00 UTC,
// i.e. after the month and week rollover.

private struct MonthSeed {
    let cal: Calendar
    let now: Date
    let october: DateInterval
    let november: DateInterval
    let weekAtRollover: DateInterval

    let play: [PlaySession]
    let training: [TrainingSession]
    let matches: [Match]
    let tournaments: [Tournament]
    let players: [Player]

    let lateNightPlay: PlaySession
    let firstOfNovemberPlay: PlaySession
    let futurePlay: PlaySession

    let lateNightMatch: Match
    let firstOfNovemberMatch: Match
    let drawMatch: Match
    let futureMatch: Match

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2 // Monday
        cal = calendar

        now = Self.date(11, 1, 3, 0, calendar: calendar)
        october = calendar.dateInterval(of: .month, for: Self.date(10, 15, calendar: calendar))!
        november = calendar.dateInterval(of: .month, for: now)!
        weekAtRollover = calendar.dateInterval(of: .weekOfYear, for: now)!

        var playSessions: [PlaySession] = [PlaySession(
            date: Self.date(9, 30, 10, 0, calendar: calendar), durationMinutes: 60
        )]
        for day in 1...31 {
            playSessions.append(PlaySession(
                date: Self.date(10, day, 10, 0, calendar: calendar),
                durationMinutes: 30 + day % 7
            ))
        }
        let late = PlaySession(date: Self.date(10, 31, 23, 30, calendar: calendar), durationMinutes: 90)
        let nov1 = PlaySession(date: Self.date(11, 1, 0, 0, calendar: calendar), durationMinutes: 45)
        let nov2 = PlaySession(date: Self.date(11, 2, 11, 0, calendar: calendar), durationMinutes: 60)
        let future = PlaySession(date: Self.date(11, 3, 10, 0, calendar: calendar), durationMinutes: 120)
        playSessions += [late, nov1, nov2, future]
        play = playSessions
        lateNightPlay = late
        firstOfNovemberPlay = nov1
        futurePlay = future

        var trainingSessions: [TrainingSession] = []
        for day in stride(from: 2, through: 30, by: 2) {
            trainingSessions.append(TrainingSession(
                date: Self.date(10, day, 16, 0, calendar: calendar), durationMinutes: 45
            ))
        }
        trainingSessions += [
            TrainingSession(date: Self.date(11, 1, 8, 0, calendar: calendar), durationMinutes: 45),
            TrainingSession(date: Self.date(11, 2, 9, 0, calendar: calendar), durationMinutes: 45),
            TrainingSession(date: Self.date(11, 3, 9, 0, calendar: calendar), durationMinutes: 60),
        ]
        training = trainingSessions

        let levels: [SkillLevel] = [.beginner, .intermediate, .advanced, .professional]
        let opponents = ["Ravi", "Meera", "Anil", "Zoe"]
        var allMatches: [Match] = []
        for index in 0..<40 {
            let day = index / 2 + 1
            let won = index % 3 != 0
            let doubles = index % 4 == 0
            allMatches.append(Self.match(
                date: Self.date(10, day, 12 + index % 2, calendar: calendar),
                opponent: opponents[index % opponents.count],
                won: won,
                level: levels[index % levels.count],
                partner: doubles ? "Sam" : "",
                discipline: doubles ? .doubles : .singles
            ))
        }
        let octoberOpen = Tournament(
            name: "October Open", type: .roundRobin,
            startDate: Self.date(10, 3, calendar: calendar),
            endDate: Self.date(10, 5, calendar: calendar),
            placement: .champion
        )
        let novemberCup = Tournament(
            name: "November Cup", type: .roundRobin,
            startDate: Self.date(11, 1, calendar: calendar),
            endDate: Self.date(11, 2, calendar: calendar)
        )
        let futureCup = Tournament(
            name: "Future Invitational", type: .other,
            startDate: Self.date(11, 3, calendar: calendar)
        )
        for index in 0..<2 { allMatches[index].tournament = octoberOpen }

        let night = Self.match(
            date: Self.date(10, 31, 23, 55, calendar: calendar), opponent: "NightOwl", won: true
        )
        let nov1Match = Self.match(
            date: Self.date(11, 1, 0, 0, calendar: calendar), opponent: "NovOne", won: false
        )
        let draw = Match(
            date: Self.date(11, 2, 12, 0, calendar: calendar), opponent: "NovTwo",
            myGameScores: [0, 0], opponentGameScores: [0, 0]
        )
        let nov3Match = Self.match(
            date: Self.date(11, 3, 10, 0, calendar: calendar), opponent: "Future",
            won: true, level: .beginner
        )
        nov1Match.tournament = novemberCup
        draw.tournament = novemberCup
        nov3Match.tournament = futureCup
        allMatches += [night, nov1Match, draw, nov3Match]
        matches = allMatches
        lateNightMatch = night
        firstOfNovemberMatch = nov1Match
        drawMatch = draw
        futureMatch = nov3Match

        tournaments = [octoberOpen, novemberCup, futureCup]
        players = [
            Player(name: "Ravi", level: .intermediate, addedAt: Self.date(9, 28, calendar: calendar)),
            Player(name: "Meera", level: .advanced, addedAt: Self.date(9, 29, calendar: calendar)),
            Player(name: "Anil", level: .beginner, addedAt: Self.date(10, 1, calendar: calendar)),
            Player(name: "Zoe", level: .professional, addedAt: Self.date(10, 2, calendar: calendar)),
            Player(name: "Sam", level: .intermediate, addedAt: Self.date(10, 3, calendar: calendar)),
        ]
    }

    static func date(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: hour, minute: minute
        ))!
    }

    static func date(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(
            year: 2026, month: month, day: day, hour: hour, minute: minute, second: second
        ))!
    }

    static func match(
        date: Date,
        opponent: String,
        won: Bool,
        level: SkillLevel = .intermediate,
        partner: String = "",
        discipline: Discipline = .singles
    ) -> Match {
        Match(
            date: date,
            opponent: opponent,
            partner: partner,
            discipline: discipline,
            pointSystem: .points21,
            format: .bestOf3,
            myGameScores: won ? [21, 21] : [15, 18],
            opponentGameScores: won ? [15, 18] : [21, 21],
            opponentLevel: level
        )
    }

    // Independently computed totals for the seeded month. The 23:30 session
    // on October 31 contributes 30 minutes to October and 60 to November.
    var octoberPlayMinutes: Int { 31 * 30 + (1...31).reduce(0) { $0 + $1 % 7 } + 30 }
    var octoberTrainingMinutes: Int { 15 * 45 }
    var novemberPlayMinutes: Int { 60 + 45 + 60 + 120 }
    var novemberTrainingMinutes: Int { 45 + 45 + 60 }
    var weekPlayMinutes: Int { (26...31).reduce(0) { $0 + 30 + $1 % 7 } + 90 + 45 }
    var weekTrainingMinutes: Int { 3 * 45 + 45 }
    /// At 03:00 on November 1, later sessions haven't happened yet.
    var weekTrainingMinutesAtRollover: Int { 3 * 45 }
    var novemberPlayMinutesAtRollover: Int { 60 + 45 }
    var monthEnd: Date { Self.date(12, 1, 0, 0, 0, calendar: cal) }
}

// MARK: - Seed and interval boundaries

@Suite("Month audit — seed and calendar intervals", .serialized)
struct MonthAuditSeedTests {
    @Test("Seed covers 30+ days, the last night of October and the first days of November")
    func seedShape() {
        let seed = MonthSeed()
        #expect(seed.play.count == 36)
        #expect(seed.training.count == 18)
        #expect(seed.matches.count == 44)
        #expect(seed.tournaments.count == 3)
        #expect(seed.players.count == 5)

        let octoberDays = Set(seed.play.compactMap { session -> Int? in
            guard seed.cal.component(.month, from: session.date) == 10 else { return nil }
            return seed.cal.component(.day, from: session.date)
        })
        #expect(octoberDays.count == 31)
        #expect(seed.play.contains { $0 === seed.lateNightPlay })
        #expect(seed.play.contains { $0 === seed.firstOfNovemberPlay })
        #expect(seed.play.contains { $0 === seed.futurePlay })
    }

    @Test("Monthly and weekly rollover intervals are half-open at midnight")
    func intervalBoundaries() throws {
        let seed = MonthSeed()
        let lastMomentOfOctober = MonthSeed.date(10, 31, 23, 59, 59, calendar: seed.cal)
        let firstMomentOfNovember = MonthSeed.date(11, 1, 0, 0, 0, calendar: seed.cal)

        let october = try #require(Stats.interval(for: .monthly, at: lastMomentOfOctober, calendar: seed.cal))
        let november = try #require(Stats.interval(for: .monthly, at: firstMomentOfNovember, calendar: seed.cal))
        #expect(october.end == november.start)
        #expect(october.start == MonthSeed.date(10, 1, 0, 0, 0, calendar: seed.cal))
        #expect(november.end == MonthSeed.date(12, 1, 0, 0, 0, calendar: seed.cal))

        let octoberMatches = Stats.matches(seed.matches, in: october)
        let novemberMatches = Stats.matches(seed.matches, in: november)
        #expect(octoberMatches.contains { $0 === seed.lateNightMatch })
        #expect(!octoberMatches.contains { $0 === seed.firstOfNovemberMatch })
        #expect(novemberMatches.contains { $0 === seed.firstOfNovemberMatch })
        #expect(!novemberMatches.contains { $0 === seed.lateNightMatch })
    }

    @Test("A Monday week spans the month boundary and a new week starts on November 2")
    func weeklyRollover() throws {
        let seed = MonthSeed()
        let oct31 = MonthSeed.date(10, 31, 18, 0, calendar: seed.cal)
        let nov1 = MonthSeed.date(11, 1, 18, 0, calendar: seed.cal)
        let nov2 = MonthSeed.date(11, 2, 0, 0, calendar: seed.cal)

        let weekOnOct31 = try #require(Stats.weekInterval(at: oct31, calendar: seed.cal))
        let weekOnNov1 = try #require(Stats.weekInterval(at: nov1, calendar: seed.cal))
        let weekOnNov2 = try #require(Stats.weekInterval(at: nov2, calendar: seed.cal))
        #expect(weekOnOct31 == weekOnNov1)
        #expect(weekOnOct31.start == MonthSeed.date(10, 26, 0, 0, 0, calendar: seed.cal))
        #expect(weekOnOct31.end == MonthSeed.date(11, 2, 0, 0, 0, calendar: seed.cal))
        #expect(weekOnNov2.start == MonthSeed.date(11, 2, 0, 0, 0, calendar: seed.cal))
        #expect(weekOnNov2.end == MonthSeed.date(11, 9, 0, 0, 0, calendar: seed.cal))
    }
}

// MARK: - Stats aggregation

@Suite("Month audit — stats over a full month", .serialized)
struct MonthAuditStatsTests {
    @Test("Monthly chart buckets cover exactly the month and agree with total minutes")
    func monthlyActivity() {
        let seed = MonthSeed()
        let octoberActivity = Stats.dailyActivity(
            play: seed.play, training: seed.training, in: seed.october,
            calendar: seed.cal, now: seed.monthEnd
        )
        let novemberActivity = Stats.dailyActivity(
            play: seed.play, training: seed.training, in: seed.november,
            calendar: seed.cal, now: seed.monthEnd
        )

        #expect(octoberActivity.count == 31)
        #expect(octoberActivity.first?.day == MonthSeed.date(10, 1, 0, 0, 0, calendar: seed.cal))
        #expect(octoberActivity.last?.day == MonthSeed.date(10, 31, 0, 0, 0, calendar: seed.cal))
        #expect(octoberActivity.reduce(0) { $0 + $1.playMinutes } == seed.octoberPlayMinutes)
        #expect(octoberActivity.reduce(0) { $0 + $1.trainingMinutes } == seed.octoberTrainingMinutes)
        #expect(novemberActivity.count == 30)
        #expect(novemberActivity.reduce(0) { $0 + $1.playMinutes } == seed.novemberPlayMinutes)
        #expect(novemberActivity.reduce(0) { $0 + $1.trainingMinutes } == seed.novemberTrainingMinutes)

        let direct = Stats.totalMinutes(
            play: seed.play, training: seed.training, in: seed.october,
            calendar: seed.cal, now: seed.monthEnd
        )
        #expect(direct == octoberActivity.reduce(0) { $0 + $1.totalMinutes })
        #expect(direct == seed.octoberPlayMinutes + seed.octoberTrainingMinutes)
    }

    @Test("Rolling seven-day activity ends on the requested day and excludes the previous month")
    func rollingSevenDays() {
        let seed = MonthSeed()
        let activity = Stats.dailyActivity(
            play: seed.play, training: seed.training,
            endingOn: seed.now, days: 7, calendar: seed.cal
        )
        #expect(activity.count == 7)
        #expect(activity.first?.day == MonthSeed.date(10, 26, 0, 0, 0, calendar: seed.cal))
        #expect(activity.last?.day == MonthSeed.date(11, 1, 0, 0, 0, calendar: seed.cal))
        #expect(activity.reduce(0) { $0 + $1.playMinutes } == seed.weekPlayMinutes)
        #expect(activity.reduce(0) { $0 + $1.trainingMinutes } == seed.weekTrainingMinutesAtRollover)
    }

    @Test("Sessions, minutes and matches use the same half-open interval")
    func sessionsMinutesMatches() {
        let seed = MonthSeed()
        #expect(Stats.sessions(play: seed.play, training: seed.training, in: seed.october, now: seed.now) == 32 + 15)
        #expect(Stats.sessions(play: seed.play, training: seed.training, in: seed.november, now: seed.now) == 1)
        #expect(Stats.sessions(play: seed.play, training: seed.training, in: seed.weekAtRollover, now: seed.now) == 11)
        #expect(Stats.totalMinutes(
            play: seed.play, training: seed.training, in: seed.october,
            calendar: seed.cal, now: seed.now
        ) == seed.octoberPlayMinutes + seed.octoberTrainingMinutes)
        #expect(Stats.totalMinutes(
            play: seed.play, training: seed.training, in: seed.weekAtRollover,
            calendar: seed.cal, now: seed.now
        ) == seed.weekPlayMinutes + seed.weekTrainingMinutesAtRollover)
        #expect(Stats.matches(seed.matches, in: seed.october, now: seed.now).count == 41)
        #expect(Stats.matches(seed.matches, in: seed.november, now: seed.now).count == 1)
        #expect(Stats.matches(seed.matches, in: seed.weekAtRollover, now: seed.now).count == 2)
    }

    @Test("Late-night minutes split at midnight while the session stays on its start day")
    func lateNightSessionMinutesSplitAtMidnight() {
        let seed = MonthSeed()
        let octoberActivity = Stats.dailyActivity(
            play: seed.play, training: seed.training, in: seed.october,
            calendar: seed.cal, now: seed.monthEnd
        )
        let novemberActivity = Stats.dailyActivity(
            play: seed.play, training: seed.training, in: seed.november,
            calendar: seed.cal, now: seed.monthEnd
        )
        // 23:30 on Oct 31 with a 90-minute duration ends at 01:00 on Nov 1.
        // The chart gives each day its own minutes, but counts one session.
        #expect(octoberActivity.last?.playMinutes == 33 + 30)
        #expect(octoberActivity.last?.playCount == 2)
        #expect(novemberActivity.first?.playMinutes == 60 + 45)
        #expect(novemberActivity.first?.playCount == 1)
        #expect(Stats.totalMinutes([seed.lateNightPlay], now: seed.monthEnd) == 90)
        #expect(Stats.totalMinutes(
            play: [seed.lateNightPlay], training: [], in: seed.november,
            calendar: seed.cal, now: seed.monthEnd
        ) == 60)
    }

    @Test("Outcomes, records and streaks stay deterministic across the boundary")
    func outcomesAndRecords() {
        let seed = MonthSeed()
        let octoberMatches = Stats.matches(seed.matches, in: seed.october, now: seed.monthEnd)
        let novemberMatches = Stats.matches(seed.matches, in: seed.november, now: seed.monthEnd)

        #expect(MatchLogic.outcome(seed.lateNightMatch) == .win)
        #expect(MatchLogic.outcome(seed.firstOfNovemberMatch) == .loss)
        #expect(MatchLogic.outcome(seed.drawMatch) == .draw)
        #expect(MatchLogic.outcome(seed.futureMatch) == .win)
        #expect(octoberMatches.filter { MatchLogic.outcome($0) == .win }.count == 27)
        #expect(octoberMatches.filter { MatchLogic.outcome($0) == .loss }.count == 14)
        #expect(MatchLogic.winRate(of: octoberMatches) == 27.0 / 41.0)
        #expect(MatchLogic.winRate(of: novemberMatches) == 1.0 / 3.0)

        let ravi = Stats.recordsByOpponent(octoberMatches).first { $0.label == "Ravi" }
        #expect(ravi != nil)
        #expect(ravi?.total == octoberMatches.filter { $0.opponent == "Ravi" }.count)
        let points21 = Stats.record(for: .points21, in: seed.matches)
        #expect(points21.wins == 28)
        #expect(points21.losses == 15)
        #expect(points21.draws == 1)

        let withoutFuture = seed.matches.filter { $0 !== seed.futureMatch }
        let streak = Stats.currentStreak(withoutFuture)
        #expect(streak == nil) // newest seeded match is a draw

        // A draw between two wins stops the reported win streak at one.
        let acrossDraw = [
            MonthSeed.match(date: MonthSeed.date(10, 30, 12, calendar: seed.cal), opponent: "A", won: true),
            Match(date: MonthSeed.date(10, 31, 12, calendar: seed.cal), opponent: "B",
                  myGameScores: [0, 0], opponentGameScores: [0, 0]),
            MonthSeed.match(date: MonthSeed.date(11, 1, 12, calendar: seed.cal), opponent: "C", won: true),
        ]
        let drawStreak = Stats.currentStreak(acrossDraw)
        #expect(drawStreak?.kind == .win)
        #expect(drawStreak?.count == 1)
        #expect(Stats.activityStreak(play: seed.play, training: seed.training,
                                     calendar: seed.cal, now: seed.now) == 33)
    }

    @Test("Goal streaks carry the met October period across the rollover")
    func goalStreakRollover() {
        let seed = MonthSeed()
        let septemberSessions = (24...30).map {
            PlaySession(date: MonthSeed.date(9, $0, 10, calendar: seed.cal), durationMinutes: 30)
        }
        let play = seed.play + septemberSessions
        // Target 7 leaves November (6 sessions) unfinished; October and
        // September each meet it.
        let monthly = Stats.goalStreak(
            play: play, training: seed.training, kind: .monthly, target: 7,
            calendar: seed.cal, now: seed.now
        )
        #expect(monthly == 2)

        let octoberEnd = MonthSeed.date(10, 31, 23, 59, 59, calendar: seed.cal)
        #expect(Stats.goalStreak(play: play, training: seed.training, kind: .monthly, target: 7,
                                 calendar: seed.cal, now: octoberEnd) == 2)

        let november2 = MonthSeed.date(11, 2, 3, 0, calendar: seed.cal)
        let weeklyAtRollover = Stats.goalStreak(
            play: seed.play, training: seed.training, kind: .weekly, target: 5,
            calendar: seed.cal, now: seed.now
        )
        let weeklyNextDay = Stats.goalStreak(
            play: seed.play, training: seed.training, kind: .weekly, target: 5,
            calendar: seed.cal, now: november2
        )
        #expect(weeklyAtRollover >= 5)
        #expect(weeklyNextDay == weeklyAtRollover)
    }

    @Test("DashboardPeriod weekly/monthly selection changes every derived number")
    func dashboardPeriodMath() throws {
        let seed = MonthSeed()
        for period in DashboardPeriod.Period.allCases {
            let interval = Stats.interval(for: period.goalKind, at: seed.now, calendar: seed.cal)
            #expect(interval != nil)
        }

        let month = try #require(Stats.interval(for: DashboardPeriod.Period.monthly.goalKind,
                                               at: seed.now, calendar: seed.cal))
        let week = try #require(Stats.interval(for: DashboardPeriod.Period.weekly.goalKind,
                                              at: seed.now, calendar: seed.cal))
        #expect(month.duration > week.duration)
        #expect(Stats.matches(seed.matches, in: month, now: seed.now).count == 1)
        #expect(Stats.matches(seed.matches, in: week, now: seed.now).count == 2)
        #expect(Stats.sessions(play: seed.play, training: seed.training, in: month, now: seed.now) == 1)
        #expect(Stats.sessions(play: seed.play, training: seed.training, in: week, now: seed.now) == 11)
        #expect(Stats.dailyActivity(play: seed.play, training: seed.training, in: month, calendar: seed.cal).count == 30)
        #expect(Stats.dailyActivity(play: seed.play, training: seed.training, in: week, calendar: seed.cal).count == 7)
    }

    @Test("Future-dated records are excluded from every stats panel")
    func futureRecordsAreExcludedFromDashboardStats() {
        let seed = MonthSeed()
        #expect(seed.futurePlay.date > seed.now)
        #expect(seed.futureMatch.date > seed.now)

        // Dashboard period, chart, minutes and goal agree with Coach's Corner.
        #expect(Stats.sessions(play: seed.play, training: seed.training, in: seed.november, now: seed.now) == 1)
        #expect(Stats.matches(seed.matches, in: seed.november, now: seed.now).count == 1)
        let novemberActivity = Stats.dailyActivity(
            play: seed.play, training: seed.training, in: seed.november,
            calendar: seed.cal, now: seed.now
        )
        let futureDay = novemberActivity.first { $0.day == MonthSeed.date(11, 3, 0, 0, 0, calendar: seed.cal) }
        #expect(futureDay?.playMinutes == 0)
        #expect(futureDay?.trainingMinutes == 0)
        #expect(Stats.totalMinutes(
            play: seed.play, training: seed.training, in: seed.november,
            calendar: seed.cal, now: seed.now
        ) == seed.novemberPlayMinutesAtRollover)

        let withFuture = CoachInsights.rating(matches: seed.matches, now: seed.now, calendar: seed.cal)
        let withoutFuture = CoachInsights.rating(
            matches: seed.matches.filter { $0 !== seed.futureMatch }, now: seed.now, calendar: seed.cal
        )
        #expect(withFuture == withoutFuture)
        #expect(withFuture.matchesRated == 42)
        let insights = CoachInsights.insights(matches: seed.matches, now: seed.now, calendar: seed.cal)
        #expect(!insights.isEmpty)
        #expect(insights.contains { $0.id == "form" })
        #expect(insights.allSatisfy { !$0.evidence.contains("Future") })
    }

    @Test("The lifetime rating keeps old matches while the trend window shifts at the month boundary")
    func coachRatingAtRollover() {
        let seed = MonthSeed()
        let atRollover = CoachInsights.rating(matches: seed.matches, now: seed.now, calendar: seed.cal)
        let lastMomentOfOctober = MonthSeed.date(10, 31, 23, 59, 59, calendar: seed.cal)
        let beforeRollover = CoachInsights.rating(
            matches: seed.matches, now: lastMomentOfOctober, calendar: seed.cal
        )
        // Every past match stays in the lifetime score, even after 30 days.
        #expect(atRollover.matchesRated == 42)
        #expect(beforeRollover.matchesRated == 41)
        // The trend still only measures the recent window.
        #expect(atRollover.recentMatchesRated == 38)
        #expect(beforeRollover.recentMatchesRated == 39)
        #expect(atRollover.history.map(\.date) == atRollover.history.map(\.date).sorted())
        #expect(atRollover.current == atRollover.history.last?.rating)
        #expect(atRollover.trend == atRollover.current - atRollover.starting)
        #expect(atRollover.peak >= atRollover.current)
        #expect(atRollover.matchesRatedLabel == "42 matches rated")
    }
}

// MARK: - Widget snapshot and preferences (local calendar, deterministic wall-clock dates)

@Suite("Month audit — widget snapshot and dashboard preferences", .serialized)
@MainActor
struct MonthAuditWidgetTests {
    private func makeContainer() -> ModelContainer {
        let schema = Schema([Player.self, PlaySession.self, TrainingSession.self, GymSession.self, Match.self, Tournament.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try! ModelContainer(for: schema, configurations: [config])
    }

    private func localDate(_ calendar: Calendar, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func seedLocalRecords(in context: ModelContext, calendar: Calendar) {
        let play = [
            PlaySession(date: localDate(calendar, 10, 15, 10), durationMinutes: 60),
            PlaySession(date: localDate(calendar, 10, 31, 23, 30), durationMinutes: 90),
            PlaySession(date: localDate(calendar, 11, 1, 0, 0), durationMinutes: 45),
            PlaySession(date: localDate(calendar, 11, 2, 11, 0), durationMinutes: 60),
            PlaySession(date: localDate(calendar, 11, 3, 10, 0), durationMinutes: 120),
        ]
        let training = [
            TrainingSession(date: localDate(calendar, 10, 16, 16), durationMinutes: 45),
            TrainingSession(date: localDate(calendar, 11, 1, 8, 0), durationMinutes: 45),
            TrainingSession(date: localDate(calendar, 11, 2, 9, 0), durationMinutes: 45),
            TrainingSession(date: localDate(calendar, 11, 3, 9, 0), durationMinutes: 60),
        ]
        let matches = [
            MonthSeed.match(date: localDate(calendar, 10, 31, 23, 55), opponent: "NightOwl", won: true),
            MonthSeed.match(date: localDate(calendar, 11, 1, 0, 30), opponent: "NovOne", won: false),
            Match(date: localDate(calendar, 11, 2, 12, 0), opponent: "NovTwo",
                  myGameScores: [0, 0], opponentGameScores: [0, 0]),
            MonthSeed.match(date: localDate(calendar, 11, 3, 10, 0), opponent: "Future", won: true),
        ]
        play.forEach(context.insert)
        training.forEach(context.insert)
        matches.forEach(context.insert)
    }

    @Test("DashboardPeriod persists and maps to Stats goal kinds")
    func periodPreference() {
        let previous = DashboardPeriod.current
        defer { DashboardPeriod.current = previous }
        for period in DashboardPeriod.Period.allCases {
            DashboardPeriod.current = period
            #expect(DashboardPeriod.current == period)
            #expect(period.goalKind == (period == .weekly ? .weekly : .monthly))
            #expect(period.label == (period == .weekly ? "Weekly" : "Monthly"))
        }
    }

    @Test("Snapshot follows monthly dashboard period and monthly goal at the rollover")
    func monthlySnapshotAtRollover() throws {
        let previousPeriod = DashboardPeriod.current
        let previousKind = PlayerGoal.kind
        let previousTarget = PlayerGoal.target
        defer {
            DashboardPeriod.current = previousPeriod
            PlayerGoal.restore(kind: previousKind, target: previousTarget)
        }

        let calendar = Calendar.current
        let now = localDate(calendar, 11, 1, 3, 0)
        let container = makeContainer()
        seedLocalRecords(in: container.mainContext, calendar: calendar)
        let matches = try container.mainContext.fetch(FetchDescriptor<Match>())

        DashboardPeriod.current = .monthly
        PlayerGoal.restore(kind: .monthly, target: 10)

        let snapshot = try WidgetSnapshotBuilder.make(context: container.mainContext, now: now)
        #expect(snapshot.periodLabel == "This month")
        #expect(snapshot.matchesPlayed == 1)
        #expect(snapshot.wins == 0)
        #expect(snapshot.losses == 1)
        #expect(snapshot.draws == 0)
        #expect(snapshot.winRate == 0)
        #expect(snapshot.courtMinutes == 105)
        #expect(snapshot.goalLabel == "Monthly goal")
        #expect(snapshot.goalCount == 1)
        #expect(snapshot.goalTarget == 10)
        #expect(snapshot.goalProgress == 0.1)
        #expect(snapshot.updatedAt == now)
        #expect(snapshot.formRating == CoachInsights.rating(matches: matches, now: now).current)
        #expect(snapshot.ratedMatches == 2)
        #expect(snapshot.hasData)
    }

    @Test("Widget win and loss rates both exclude draws")
    func widgetRatesIgnoreDraws() throws {
        let previousPeriod = DashboardPeriod.current
        defer { DashboardPeriod.current = previousPeriod }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        let now = localDate(calendar, 11, 2, 13, 0)
        let container = makeContainer()
        container.mainContext.insert(
            MonthSeed.match(date: localDate(calendar, 11, 2, 9, 0), opponent: "Win", won: true)
        )
        container.mainContext.insert(
            Match(
                date: localDate(calendar, 11, 2, 10, 0), opponent: "Draw",
                myGameScores: [0, 0], opponentGameScores: [0, 0]
            )
        )

        DashboardPeriod.current = .weekly
        let snapshot = try WidgetSnapshotBuilder.make(context: container.mainContext, now: now)

        #expect(snapshot.wins == 1)
        #expect(snapshot.losses == 0)
        #expect(snapshot.draws == 1)
        #expect(snapshot.winRate == 1)
        #expect(snapshot.lossRate == 0)
    }

    @Test("A monthly dashboard period can be paired with a weekly goal in one snapshot")
    func mixedPeriodAndGoalWindows() throws {
        let previousPeriod = DashboardPeriod.current
        let previousKind = PlayerGoal.kind
        let previousTarget = PlayerGoal.target
        defer {
            DashboardPeriod.current = previousPeriod
            PlayerGoal.restore(kind: previousKind, target: previousTarget)
        }

        let calendar = Calendar.current
        let now = localDate(calendar, 11, 2, 3, 0)
        let container = makeContainer()
        seedLocalRecords(in: container.mainContext, calendar: calendar)

        DashboardPeriod.current = .monthly
        PlayerGoal.restore(kind: .weekly, target: 4)

        let snapshot = try WidgetSnapshotBuilder.make(context: container.mainContext, now: now)
        #expect(snapshot.periodLabel == "This month")
        #expect(snapshot.goalLabel == "Weekly goal")
        #expect(snapshot.matchesPlayed == 1) // only the November 1 loss has happened
        #expect(snapshot.goalCount == 0) // November 2 sessions are still ahead
        #expect(snapshot.courtMinutes == 150) // elapsed November minutes split from October 31
    }

    @Test("Switching to weekly and then moving the clock to November 2 changes the snapshot")
    func weeklySnapshotThenNextDay() throws {
        let previousPeriod = DashboardPeriod.current
        let previousKind = PlayerGoal.kind
        let previousTarget = PlayerGoal.target
        defer {
            DashboardPeriod.current = previousPeriod
            PlayerGoal.restore(kind: previousKind, target: previousTarget)
        }

        let calendar = Calendar.current
        let container = makeContainer()
        seedLocalRecords(in: container.mainContext, calendar: calendar)

        DashboardPeriod.current = .weekly
        PlayerGoal.restore(kind: .weekly, target: 4)

        let rollover = localDate(calendar, 11, 1, 3, 0)
        let weekly = try WidgetSnapshotBuilder.make(context: container.mainContext, now: rollover)
        #expect(weekly.periodLabel == "This week")
        #expect(weekly.matchesPlayed == 2)
        #expect(weekly.courtMinutes == 135)
        #expect(weekly.goalLabel == "Weekly goal")
        #expect(weekly.goalCount == 2)
        #expect(weekly.goalProgress == 0.5)

        let nextDay = localDate(calendar, 11, 2, 3, 0)
        let nextWeekly = try WidgetSnapshotBuilder.make(context: container.mainContext, now: nextDay)
        #expect(nextWeekly.periodLabel == "This week")
        #expect(nextWeekly.matchesPlayed == 0) // Nov 2 draw and Nov 3 win are still ahead
        #expect(nextWeekly.courtMinutes == 0)
        #expect(nextWeekly.goalCount == 0)
        #expect(nextWeekly.goalProgress == 0)

        DashboardPeriod.current = .monthly
        PlayerGoal.restore(kind: .monthly, target: 10)
        let nextMonthly = try WidgetSnapshotBuilder.make(context: container.mainContext, now: nextDay)
        #expect(nextMonthly.matchesPlayed == 1)
        #expect(nextMonthly.courtMinutes == 150)
        #expect(nextMonthly.goalCount == 2)
    }
}

// MARK: - Backup round trip over the month boundary

@Suite("Month audit — backup encode/decode/apply", .serialized)
@MainActor
struct MonthAuditBackupTests {
    private func makeContainer() -> ModelContainer {
        let schema = Schema([Player.self, PlaySession.self, TrainingSession.self, GymSession.self, Match.self, Tournament.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try! ModelContainer(for: schema, configurations: [config])
    }

    @Test("A full month plus the first November days survives export, prepare and apply")
    func roundTripKeepsBoundaryDates() throws {
        let seed = MonthSeed()
        let source = makeContainer()
        for session in seed.play { source.mainContext.insert(session) }
        for session in seed.training { source.mainContext.insert(session) }
        for match in seed.matches { source.mainContext.insert(match) }
        for tournament in seed.tournaments { source.mainContext.insert(tournament) }
        for player in seed.players { source.mainContext.insert(player) }
        try source.mainContext.save()

        let data = try Backup.exportData(context: source.mainContext)
        let validated = try Backup.prepare(data)
        let destination = makeContainer()
        let summary = try Backup.apply(validated, into: destination.mainContext)

        #expect(summary.playSessions == seed.play.count)
        #expect(summary.trainingSessions == seed.training.count)
        #expect(summary.matches == seed.matches.count)
        #expect(summary.tournaments == seed.tournaments.count)
        #expect(summary.players == seed.players.count)

        let importedPlay = try destination.mainContext.fetch(FetchDescriptor<PlaySession>())
        #expect(importedPlay.contains { $0.date == seed.lateNightPlay.date })
        #expect(importedPlay.contains { $0.date == seed.firstOfNovemberPlay.date })
        let importedMatches = try destination.mainContext.fetch(FetchDescriptor<Match>())
        #expect(importedMatches.contains { $0.date == seed.lateNightMatch.date && $0.opponent == "NightOwl" })
        #expect(importedMatches.contains { $0.tournament?.name == "October Open" })
        #expect(importedMatches.contains { $0.tournament?.name == "November Cup" })
    }

    @Test("Prepare bounds dates that are past the supported calendar range")
    func prepareBoundsExtremeDates() throws {
        let beyondRange = PlaySession(
            date: Date(timeIntervalSince1970: 4_200_000_000), durationMinutes: 30
        )
        var bundle = BackupBundle()
        bundle.playSessions = [PlaySessionSnapshot(beyondRange)]
        let data = try Backup.encode(bundle)
        let validated = try Backup.prepare(data)
        #expect(validated.playSessions.count == 1)
        #expect(validated.playSessions[0].date == BackupFormat.maxDate)
    }
}

// MARK: - Audit regressions

@Suite("Audit regressions — streaks, DST and malformed scores", .serialized)
struct AuditRegressionTests {
    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func newYorkCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.firstWeekday = 2
        return calendar
    }

    @Test("A completed period that missed its target breaks the goal streak")
    func completedMissedPeriodBreaksStreak() {
        let calendar = utcCalendar()
        func session(_ year: Int, _ month: Int, _ day: Int) -> PlaySession {
            let date = calendar.date(from: DateComponents(
                year: year, month: month, day: day, hour: 10
            ))!
            return PlaySession(date: date, durationMinutes: 30)
        }

        // December met the target; January ended with only one session.
        let missed = [
            session(2025, 11, 1), session(2025, 11, 2),
            session(2025, 12, 1), session(2025, 12, 2),
            session(2026, 1, 2),
        ]
        let february = calendar.date(from: DateComponents(year: 2026, month: 2, day: 1, hour: 12))!
        #expect(Stats.goalStreak(
            play: missed, training: [], kind: .monthly, target: 2,
            calendar: calendar, now: february
        ) == 0)

        // One more January session keeps the streak alive through the miss.
        let met = missed + [session(2026, 1, 1)]
        #expect(Stats.goalStreak(
            play: met, training: [], kind: .monthly, target: 2,
            calendar: calendar, now: february
        ) == 3)
    }

    @Test("Monthly goal streak crosses December into January")
    func monthlyGoalStreakAcrossYear() {
        let calendar = utcCalendar()
        func session(_ year: Int, _ month: Int, _ day: Int) -> PlaySession {
            let date = calendar.date(from: DateComponents(
                year: year, month: month, day: day, hour: 10
            ))!
            return PlaySession(date: date, durationMinutes: 30)
        }

        let play = [
            session(2025, 10, 1), session(2025, 10, 2),
            session(2025, 11, 1), session(2025, 11, 2),
            session(2025, 12, 1), session(2025, 12, 2),
            session(2026, 1, 2),
        ]
        let january3 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 3, hour: 12))!
        #expect(Stats.goalStreak(
            play: play, training: [], kind: .monthly, target: 2,
            calendar: calendar, now: january3
        ) == 3)

        let january31 = calendar.date(from: DateComponents(year: 2026, month: 1, day: 31, hour: 23))!
        #expect(Stats.goalStreak(
            play: play, training: [], kind: .monthly, target: 2,
            calendar: calendar, now: january31
        ) == 3)
    }

    @Test("Spring-forward minutes land in the right calendar day")
    func dailyActivityAcrossSpringForward() {
        let calendar = newYorkCalendar()
        let start = calendar.date(from: DateComponents(
            year: 2026, month: 3, day: 7, hour: 23, minute: 30
        ))!
        let session = PlaySession(date: start, durationMinutes: 180)
        let now = calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 12))!

        let activity = Stats.dailyActivity(
            play: [session], training: [], endingOn: now, days: 4, calendar: calendar
        )
        #expect(activity.count == 4)
        #expect(Set(activity.map(\.day)).count == 4)
        #expect(activity.first?.playMinutes == 30)
        #expect(activity[1].playMinutes == 150)
        #expect(activity.reduce(0) { $0 + $1.playMinutes } == 180)
    }

    @Test("Fall-back keeps one bucket for the repeated hour")
    func dailyActivityAcrossFallBack() {
        let calendar = newYorkCalendar()
        let start = calendar.date(from: DateComponents(
            year: 2026, month: 11, day: 1, hour: 0, minute: 30
        ))!
        let session = PlaySession(date: start, durationMinutes: 120)
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 12))!

        let activity = Stats.dailyActivity(
            play: [session], training: [], endingOn: now, days: 3, calendar: calendar
        )
        #expect(activity.count == 3)
        #expect(Set(activity.map(\.day)).count == 3)
        #expect(activity[1].playMinutes == 120)
        #expect(activity.reduce(0) { $0 + $1.playMinutes } == 120)
    }

    @Test("Activity streak starts from yesterday when today is still empty")
    func activityStreakFallsBackToYesterday() {
        let calendar = utcCalendar()
        let now = calendar.date(from: DateComponents(year: 2026, month: 5, day: 10, hour: 12))!
        func session(_ day: Int) -> PlaySession {
            let date = calendar.date(byAdding: .day, value: -day, to: now)!
            return PlaySession(date: date, durationMinutes: 30)
        }

        let play = [session(1), session(2), session(3)]
        #expect(Stats.activityStreak(play: play, training: [], calendar: calendar, now: now) == 3)
        #expect(Stats.activityStreak(
            play: play + [session(0)], training: [], calendar: calendar, now: now
        ) == 4)
    }

    @Test("Tied continuous games stay a draw even when total points differ")
    func tiedContinuousGamesStayDraw() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let continuous = Match(
            date: date, opponent: "Ravi", pointSystem: .continuous, format: .singleGame,
            myGameScores: [11, 11], opponentGameScores: [21, 5]
        )
        #expect(MatchLogic.outcome(continuous) == .draw)

        // Best of three breaks a game tie on total points instead.
        let bestOfThree = Match(
            date: date, opponent: "Ravi", pointSystem: .points21, format: .bestOf3,
            myGameScores: [11, 11], opponentGameScores: [21, 5]
        )
        #expect(MatchLogic.outcome(bestOfThree) == .loss)
    }

    @Test("Import trims long continuous matches to twenty games")
    func continuousMatchTrimmedToTwentyGames() throws {
        let mine = Array(repeating: 11, count: 30)
        let theirs = Array(repeating: 5, count: 30)
        let root: [String: Any] = [
            "formatVersion": 1,
            "exportedAt": 0,
            "playSessions": [],
            "trainingSessions": [],
            "tournaments": [],
            "players": [],
            "matches": [[
                "date": 1_700_000_000,
                "opponent": "Ravi",
                "discipline": "singles",
                "pointSystem": "continuous",
                "format": "singleGame",
                "myGameScores": mine,
                "opponentGameScores": theirs,
            ]],
        ]
        let data = try JSONSerialization.data(withJSONObject: root)
        let validated = try Backup.prepare(data)
        #expect(validated.matches.count == 1)
        #expect(validated.matches[0].myGameScores.count == BackupFormat.maxContinuousGames)
        #expect(validated.matches[0].opponentGameScores.count == BackupFormat.maxContinuousGames)
        #expect(MatchLogic.matchOutcome(
            myGameScores: validated.matches[0].myGameScores,
            opponentGameScores: validated.matches[0].opponentGameScores,
            format: .singleGame
        ) == .win)
    }

    @Test("Malformed encrypted input gets a clear backup error")
    func malformedEncryptedInputIsRejected() throws {
        let data = try JSONSerialization.data(withJSONObject: ["notSmash": true])
        do {
            _ = try BackupCrypto.decrypt(data, password: "secret")
            #expect(Bool(false), "Malformed input should not decrypt")
        } catch let failure as Backup.Failure {
            #expect(failure.message == "This isn't a password-protected Smash backup.")
        }
    }
}

@Suite("Storage fallback", .serialized)
@MainActor
struct StorageFallbackTests {
    @Test("Unavailable iCloud keeps local storage active")
    func iCloudFallbackKeepsLocalMode() {
        let previousOverride = SmashStore.iCloudDataStatusOverride
        let previousMode = UserDefaults.standard.string(forKey: SmashStore.syncModeKey)
        let copiedKey = SmashStore.migrationKey(for: .local)
        let previouslyCopied = UserDefaults.standard.bool(forKey: copiedKey)
        defer {
            SmashStore.iCloudDataStatusOverride = previousOverride
            if let previousMode {
                UserDefaults.standard.set(previousMode, forKey: SmashStore.syncModeKey)
            } else {
                UserDefaults.standard.removeObject(forKey: SmashStore.syncModeKey)
            }
            if previouslyCopied {
                UserDefaults.standard.set(true, forKey: copiedKey)
            } else {
                UserDefaults.standard.removeObject(forKey: copiedKey)
            }
        }

        SmashStore.iCloudDataStatusOverride = .unavailable("iCloud isn't available in this test.")
        let store = SmashStore(syncMode: .iCloud)
        #expect(store.syncMode == .local)
        #expect(store.iCloudUnavailable)
    }

    @Test("Only a missing account leaves the iCloud container")
    func fallbackDecision() {
        #expect(SmashStore.shouldFallbackFromCloud(status: .exists, accountAvailable: true) == false)
        #expect(SmashStore.shouldFallbackFromCloud(status: .unavailable("Network error"), accountAvailable: true) == false)
        #expect(SmashStore.shouldFallbackFromCloud(status: .unavailable("No account"), accountAvailable: false) == true)
    }
}
