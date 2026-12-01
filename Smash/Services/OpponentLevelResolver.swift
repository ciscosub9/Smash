import Foundation

/// Opponent skill lives with the saved player, not with each match. When a
/// session is logged, the match inherits that level so form rating and coaching
/// notes stay consistent with the Players screen.
nonisolated enum OpponentLevelResolver {
    /// Returns the first opponent that has a saved level. Doubles can hold two
    /// opponents, but a match carries one level, so the first saved level wins.
    /// The fallback keeps older imported records intact when none of their
    /// names are in Players.
    static func level(
        for opponentNames: [String],
        in players: [(name: String, level: SkillLevel?)],
        fallback: SkillLevel? = nil
    ) -> SkillLevel? {
        for name in opponentNames {
            let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !wanted.isEmpty else { continue }
            let found = players.first { player in
                player.name
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(wanted) == .orderedSame
            }
            if let level = found?.level { return level }
        }
        return fallback
    }
}
