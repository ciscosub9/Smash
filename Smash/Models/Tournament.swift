import Foundation
import SwiftData

/// A badminton tournament the user took part in, grouping related matches.
@Model
final class Tournament {
    /// Stable identity for backups — survives export/import round-trips.
    var id: UUID = UUID()
    var name: String = ""
    var typeRaw: String = TournamentType.roundRobin.rawValue
    /// Singles, doubles or mixed doubles — the game played at the event.
    var disciplineRaw: String = Discipline.singles.rawValue
    /// Junior (U9–U19), Open or senior (35+–80+) division.
    var ageGroupRaw: String = AgeGroup.open.rawValue
    /// Competition level: club, district, national, BWF Grade and so on.
    var tierRaw: String = TournamentTier.club.rawValue
    var startDate: Date = Date()
    var endDate: Date? = nil
    var placementRaw: String? = nil
    /// Tactics, game plans, lessons learned.
    var strategyNotes: String? = nil

    /// Optional relationship is a CloudKit requirement (all relationships
    /// must be optional).
    @Relationship(deleteRule: .nullify)
    var matches: [Match]? = []

    init(
        name: String = "",
        type: TournamentType = .roundRobin,
        startDate: Date = Date(),
        endDate: Date? = nil,
        placement: Placement? = nil,
        strategyNotes: String? = nil,
        discipline: Discipline = .singles,
        ageGroup: AgeGroup = .open,
        tier: TournamentTier = .club
    ) {
        self.name = name
        self.typeRaw = type.rawValue
        self.disciplineRaw = discipline.rawValue
        self.ageGroupRaw = ageGroup.rawValue
        self.tierRaw = tier.rawValue
        self.startDate = startDate
        self.endDate = endDate
        self.placementRaw = placement?.rawValue
        self.strategyNotes = strategyNotes
    }

    var type: TournamentType {
        get { TournamentType(rawValue: typeRaw) ?? .roundRobin }
        set { typeRaw = newValue.rawValue }
    }

    var discipline: Discipline {
        get { Discipline(rawValue: disciplineRaw) ?? .singles }
        set { disciplineRaw = newValue.rawValue }
    }

    var ageGroup: AgeGroup {
        get { AgeGroup(rawValue: ageGroupRaw) ?? .open }
        set { ageGroupRaw = newValue.rawValue }
    }

    var tier: TournamentTier {
        get { TournamentTier(rawValue: tierRaw) ?? .club }
        set { tierRaw = newValue.rawValue }
    }

    var placement: Placement? {
        get {
            guard let placementRaw else { return nil }
            if placementRaw == Placement.legacyThirdRaw { return .semiFinal }
            return Placement(rawValue: placementRaw)
        }
        set { placementRaw = newValue?.rawValue }
    }
}

extension Tournament {
    /// A multi-day event belongs to a range when any part of it falls inside.
    func overlaps(_ interval: DateInterval) -> Bool {
        let end = endDate ?? startDate
        return startDate < interval.end && end >= interval.start
    }
}

/// Career totals across every saved tournament, used by the list's summary card.
struct TournamentSummary {
    let played: Int
    let championships: Int

    init(tournaments: [Tournament]) {
        played = tournaments.count
        championships = tournaments.count { $0.placement == .champion }
    }
}
