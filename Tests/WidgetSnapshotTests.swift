import Foundation
import Testing
@testable import Smash

@Suite("Widget snapshot")
struct WidgetSnapshotTests {
    @Test("Snapshot survives the JSON round trip used by the App Group")
    func jsonRoundTrip() throws {
        let snapshot = WidgetSnapshot(
            appearance: .light,
            periodLabel: "This month",
            formRating: 1450,
            formTrend: -12,
            wins: 3,
            losses: 2,
            draws: 1,
            winRate: 0.5,
            matchesPlayed: 6,
            courtMinutes: 480,
            goalLabel: "Monthly goal",
            goalCount: 7,
            goalTarget: 10
        )

        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: data)

        #expect(decoded.appearance == .light)
        #expect(decoded.formRating == 1450)
        #expect(decoded.wins == 3)
        #expect(decoded.courtMinutes == 480)
        #expect(decoded.goalProgress == 0.7)
    }

    @Test("Snapshots from the first release still decode")
    func legacySnapshotDecode() throws {
        let data = try JSONEncoder().encode(WidgetSnapshot(formRating: 1428, matchesPlayed: 5))
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object.removeValue(forKey: "ratedMatches")
        object.removeValue(forKey: "needsRefresh")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: legacyData)
        #expect(decoded.formRating == 1428)
        #expect(decoded.ratedMatches == 0)
        #expect(!decoded.needsRefresh)
    }

    @Test("Goal progress stays between zero and one")
    func goalProgressIsClamped() {
        var snapshot = WidgetSnapshot(goalCount: 9, goalTarget: 3)
        #expect(snapshot.goalProgress == 1)

        snapshot.goalTarget = 0
        #expect(snapshot.goalProgress == 0)
    }

    @Test("Duration label follows the app's abbreviated style")
    func durationLabel() {
        #expect(WidgetFormat.duration(90) == "1 hr, 30 min")
        #expect(WidgetFormat.duration(60) == "1 hr")
    }

    @Test("Compact duration fits narrow widget columns")
    func compactDurationLabel() {
        #expect(WidgetFormat.compactDuration(0) == "0m")
        #expect(WidgetFormat.compactDuration(45) == "45m")
        #expect(WidgetFormat.compactDuration(60) == "1h")
        #expect(WidgetFormat.compactDuration(90) == "1h 30m")
    }

    @Test("Loss rate counts losses against decided matches only")
    func lossRate() {
        let snapshot = WidgetSnapshot(wins: 3, losses: 1, draws: 1, matchesPlayed: 5)
        #expect(snapshot.lossRate == 0.25)
        #expect(WidgetSnapshot().lossRate == 0)
    }

    @Test("Win rate uses the same decided-only denominator as loss rate")
    func decidedWinRate() {
        #expect(WidgetSnapshot.decidedWinRate(wins: 1, losses: 0) == 1)
        #expect(WidgetSnapshot.decidedWinRate(wins: 1, losses: 1) == 0.5)
        #expect(WidgetSnapshot.decidedWinRate(wins: 0, losses: 0) == 0)
    }

    @Test("Snapshot from an earlier period is stale")
    func stalePeriod() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 12))!
        let nextMonday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 12))!
        let snapshot = WidgetSnapshot(periodLabel: "This week", goalLabel: "Weekly goal", updatedAt: monday)

        #expect(snapshot.isCurrent(at: monday, calendar: calendar))
        #expect(!snapshot.isCurrent(at: nextMonday, calendar: calendar))

        let waiting = snapshot.awaitingRefresh(at: nextMonday)
        #expect(waiting.needsRefresh)
        #expect(!waiting.hasData)
    }

    @Test("Timeline checks the period boundary before the next poll")
    func refreshDateAtBoundary() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let sunday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 23, minute: 50))!
        let snapshot = WidgetSnapshot(periodLabel: "This week", goalLabel: "Weekly goal", updatedAt: sunday)

        let boundary = snapshot.nextRefreshDate(at: sunday, calendar: calendar)
        let usualPoll = calendar.date(byAdding: .minute, value: 15, to: sunday)!
        #expect(boundary < usualPoll)
        #expect(boundary > sunday)
    }

    @Test("Goal target follows the selected cadence")
    func goalTargetClamp() {
        #expect(GoalKind.monthly.clampedTarget(60) == 60)
        #expect(GoalKind.weekly.clampedTarget(60) == 14)
        #expect(GoalKind.weekly.clampedTarget(0) == 1)
    }
}
