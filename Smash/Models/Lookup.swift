import Foundation

// MARK: - Shared option sets
//
// Enums are persisted as raw `String` values (not as Codable payloads) so that
// they stay CloudKit-compatible and usable in SwiftData predicates. Each model
// exposes a typed computed accessor over the raw property.

nonisolated enum Discipline: String, CaseIterable, Identifiable {
    case singles
    case doubles
    case mixedDoubles

    var id: String { rawValue }

    var label: String {
        switch self {
        case .singles: "Singles"
        case .doubles: "Doubles"
        case .mixedDoubles: "Mixed doubles"
        }
    }

    var symbol: String {
        switch self {
        case .singles: "person"
        case .doubles: "person.2"
        case .mixedDoubles: "person.2.wave.2"
        }
    }

    /// Partners only exist in doubles and mixed doubles.
    var usesPartner: Bool { self != .singles }
}

nonisolated enum Intensity: String, CaseIterable, Identifiable {
    case easy
    case moderate
    case hard

    var id: String { rawValue }

    var label: String {
        switch self {
        case .easy: "Easy"
        case .moderate: "Moderate"
        case .hard: "Hard"
        }
    }
}

/// Skill tiers — used for opponents on matches and for the player's own profile.
nonisolated enum SkillLevel: String, CaseIterable, Identifiable {
    case beginner
    case amateur
    case intermediate
    case advanced
    case professional

    var id: String { rawValue }

    var label: String {
        switch self {
        case .beginner: "Beginner"
        case .amateur: "Amateur"
        case .intermediate: "Intermediate"
        case .advanced: "Advanced"
        case .professional: "Professional"
        }
    }
}

// MARK: - Match scoring

nonisolated enum PointSystem: String, CaseIterable, Identifiable {
    /// Traditional 15-point system (side-in scoring era).
    case points15
    /// Modern rally-point system, games to 21.
    case points21
    /// Free play with no fixed point cap, across as many games as were played.
    case continuous

    var id: String { rawValue }

    var label: String {
        switch self {
        case .points15: "15 points"
        case .points21: "21 points"
        case .continuous: "Continuous"
        }
    }

    var summary: String {
        switch self {
        case .points15: "Games to 15 · win by 2 · cap at 21"
        case .points21: "Games to 21 · win by 2 · cap at 30"
        case .continuous: "No point cap · add a game for every game played"
        }
    }

    /// Points needed to win a game. `nil` for continuous play.
    var targetPoints: Int? {
        switch self {
        case .points15: 15
        case .points21: 21
        case .continuous: nil
        }
    }

    /// Hard ceiling on a game's score. `nil` for continuous play.
    var capPoints: Int? {
        switch self {
        case .points15: 21
        case .points21: 30
        case .continuous: nil
        }
    }

    /// Continuous play has no fixed target or cap, so a best-of-three wrapper
    /// would only add game slots with no meaning. It always allows any number
    /// of games.
    var supportsBestOf3: Bool { self != .continuous }
}

nonisolated enum MatchFormat: String, CaseIterable, Identifiable {
    case singleGame
    case bestOf3

    var id: String { rawValue }

    var label: String {
        switch self {
        case .singleGame: "Any number of games"
        case .bestOf3: "Best of 3"
        }
    }

    /// Continuous scores still read as "Continuous games" in the forms and
    /// detail screen, even though the stored format allows any number of games.
    func label(for pointSystem: PointSystem) -> String {
        if self == .singleGame, pointSystem == .continuous { return "Continuous games" }
        return label
    }

    var gameCount: Int {
        switch self {
        case .singleGame: 1
        case .bestOf3: 3
        }
    }

    /// Game counts after a format choice. Leaving Best of 3 keeps the games
    /// already entered instead of falling back to the remembered one-game
    /// default of a new form. Switching back remembers the open-ended length.
    static func gameCounts(
        switchingTo newValue: MatchFormat,
        from oldValue: MatchFormat,
        gameCount: Int,
        continuousGameCount: Int
    ) -> (gameCount: Int, continuousGameCount: Int) {
        if newValue == .bestOf3 {
            let remembered = oldValue == .bestOf3 ? continuousGameCount : gameCount
            return (3, max(1, remembered))
        }
        let remembered = oldValue == .bestOf3
            ? max(continuousGameCount, gameCount)
            : continuousGameCount
        return (max(1, remembered), max(1, remembered))
    }
}

// MARK: - Tournament

nonisolated enum TournamentType: String, CaseIterable, Identifiable {
    case roundRobin
    case knockout
    case league
    case ladder
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .roundRobin: "Round robin"
        case .knockout: "Knockout"
        case .league: "League"
        case .ladder: "Ladder"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .roundRobin: "arrow.triangle.2.circlepath"
        case .knockout: "flag.2.crossed"
        case .league: "tablecells"
        case .ladder: "list.number"
        case .other: "trophy"
        }
    }
}

nonisolated enum Placement: String, CaseIterable, Identifiable {
    case champion
    case runnerUp
    case semiFinal
    case quarterFinal
    case groupStage
    case participated

    /// Old records used a separate third-place option. In badminton both
    /// semi-final losers are third, so that value now reads as semi-final.
    static let legacyThirdRaw = "third"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .champion: "Champion"
        case .runnerUp: "Runner-up"
        case .semiFinal: "Semi-final"
        case .quarterFinal: "Quarter-final"
        case .groupStage: "Group stage"
        case .participated: "Participated"
        }
    }

}

/// Competition level, from club events up to BWF-sanctioned ones.
nonisolated enum TournamentTier: String, CaseIterable, Identifiable {
    case corporate
    case club
    case district
    case state
    case zonal
    case national
    case bwfGrade = "bwfGrade"
    case international
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .corporate: "Corporate"
        case .club: "Club"
        case .district: "District"
        case .state: "State"
        case .zonal: "Zonal"
        case .national: "National"
        case .bwfGrade: "BWF Grade"
        case .international: "International"
        case .other: "Other"
        }
    }
}

/// Time range shown on the Tournaments screen. It is local to that screen —
/// unrelated to the Dashboard or Wallet period preferences.
nonisolated enum TournamentPeriod: String, CaseIterable, Identifiable {
    case all
    case week
    case month
    case year
    case custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "All time"
        case .week: "This week"
        case .month: "This month"
        case .year: "This year"
        case .custom: "Custom"
        }
    }

    func interval(
        now: Date = .now,
        calendar: Calendar = .current,
        customStart: Date,
        customEnd: Date
    ) -> DateInterval? {
        switch self {
        case .all:
            return nil
        case .week:
            // Monday-to-Sunday, matching the Dashboard's week.
            var mondayFirst = calendar
            mondayFirst.firstWeekday = 2
            return mondayFirst.dateInterval(of: .weekOfYear, for: now)
        case .month:
            return calendar.dateInterval(of: .month, for: now)
        case .year:
            return calendar.dateInterval(of: .year, for: now)
        case .custom:
            let from = calendar.startOfDay(for: min(customStart, customEnd))
            let toDay = calendar.startOfDay(for: max(customStart, customEnd))
            let to = calendar.dateInterval(of: .day, for: toDay)?.end ?? toDay
            return DateInterval(start: from, end: to)
        }
    }
}

/// Age divisions used by badminton events. Juniors run to U19 (the BWF World
/// Junior limit); seniors start at 35+ in five-year steps through 80+ (BWF
/// World Senior Championships). "Open" is the ordinary adult category.
nonisolated enum AgeGroup: String, CaseIterable, Identifiable {
    case open
    case u9, u11, u13, u15, u17, u19
    case senior35 = "35plus"
    case senior40 = "40plus"
    case senior45 = "45plus"
    case senior50 = "50plus"
    case senior55 = "55plus"
    case senior60 = "60plus"
    case senior65 = "65plus"
    case senior70 = "70plus"
    case senior75 = "75plus"
    case senior80 = "80plus"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .open: "Open"
        case .u9: "U9"
        case .u11: "U11"
        case .u13: "U13"
        case .u15: "U15"
        case .u17: "U17"
        case .u19: "U19"
        case .senior35: "35+"
        case .senior40: "40+"
        case .senior45: "45+"
        case .senior50: "50+"
        case .senior55: "55+"
        case .senior60: "60+"
        case .senior65: "65+"
        case .senior70: "70+"
        case .senior75: "75+"
        case .senior80: "80+"
        }
    }
}

/// One drill in the training library. Names are the stored value; free text is
/// still allowed on the form, so the library is a shortcut, not a cage.
struct BadmintonDrill: Identifiable, Hashable {
    let name: String
    let category: String
    let detail: String

    var id: String { name }
}

/// A broad, searchable library of badminton drills across the main skill
/// areas. Used by the training form and its drill browser.
nonisolated enum BadmintonDrillLibrary {
    static let categories = [
        "Footwork", "Clears", "Smashes", "Drops", "Net play", "Serves",
        "Defense", "Drives", "Multishuttle", "Conditioning", "Doubles", "Match play",
    ]

    static let drills: [BadmintonDrill] = [
        // Footwork
        BadmintonDrill(name: "Shadow footwork", category: "Footwork",
                       detail: "Move through the six corners without a shuttle; recover to base after every stroke."),
        BadmintonDrill(name: "Footwork ladder", category: "Footwork",
                       detail: "Agility-ladder patterns for quick first steps and split-step timing."),
        BadmintonDrill(name: "Six-point footwork", category: "Footwork",
                       detail: "Coach calls six corners at random; sprint, recover, and play a shadow stroke."),
        BadmintonDrill(name: "Split-step drill", category: "Footwork",
                       detail: "Split-step on the coach's feed, then push off to the called corner."),
        BadmintonDrill(name: "Court coverage", category: "Footwork",
                       detail: "Cover lures to the front and rear court, returning to base after each."),
        BadmintonDrill(name: "Side-to-side shuffles", category: "Footwork",
                       detail: "Lateral shuffles between sidelines with a low stance and fast recovery."),
        // Clears
        BadmintonDrill(name: "Clear drills", category: "Clears",
                       detail: "Repeat high, deep clears to the back court, alternating straight and cross-court."),
        BadmintonDrill(name: "High clear consistency", category: "Clears",
                       detail: "Feed shuttle after shuttle to the rear court; aim for height and a repeatable swing."),
        BadmintonDrill(name: "Backhand clear", category: "Clears",
                       detail: "Rear-court backhand clears focused on wrist snap and a high contact point."),
        BadmintonDrill(name: "Clear to corners", category: "Clears",
                       detail: "Call the target corner before each clear and score the landing zone."),
        BadmintonDrill(name: "Underarm clear", category: "Clears",
                       detail: "Defensive underarm clears from a deep, pressured position."),
        // Smashes
        BadmintonDrill(name: "Smash practice", category: "Smashes",
                       detail: "Half-court smashes with a feed, concentrating on steep angle and recovery."),
        BadmintonDrill(name: "Half-court smash", category: "Smashes",
                       detail: "Work only the front half of the opponent's court; placement over power."),
        BadmintonDrill(name: "Jump smash reps", category: "Smashes",
                       detail: "Timed jump smashes with controlled landings and immediate base recovery."),
        BadmintonDrill(name: "Smash to zones", category: "Smashes",
                       detail: "Aim smashes at called zones: body, wide forehand, wide backhand."),
        BadmintonDrill(name: "Smash and net kill", category: "Smashes",
                       detail: "Smash, recover, then rush the net for the kill on a blocked return."),
        // Drops
        BadmintonDrill(name: "Drop shots", category: "Drops",
                       detail: "Slow drops from the rear court to the front third, alternating slice and fast drops."),
        BadmintonDrill(name: "Slice drop", category: "Drops",
                       detail: "Use a slicing action to disguise the drop until contact."),
        BadmintonDrill(name: "Fast drop", category: "Drops",
                       detail: "A steeper, quicker drop aimed just over the net."),
        BadmintonDrill(name: "Drop to target", category: "Drops",
                       detail: "Place drops into a target hoop in the front court."),
        // Net play
        BadmintonDrill(name: "Net shots", category: "Net play",
                       detail: "Tight net shots with tumbling spin and a low trajectory over the tape."),
        BadmintonDrill(name: "Hairpin net shot", category: "Net play",
                       detail: "Play a hairpin that peaks just above the tape and dies on the far side."),
        BadmintonDrill(name: "Net kill", category: "Net play",
                       detail: "Punish a lifted shuttle with a downward kill from above tape height."),
        BadmintonDrill(name: "Net lift", category: "Net play",
                       detail: "Lift a tight net shot deep to the rear court under pressure."),
        BadmintonDrill(name: "Net rally", category: "Net play",
                       detail: "Sustained net-only rally to build touch, control, and patience."),
        // Serves
        BadmintonDrill(name: "Serve accuracy", category: "Serves",
                       detail: "Low serves to called spots in the opponent's front service court."),
        BadmintonDrill(name: "Low serve", category: "Serves",
                       detail: "Keep the shuttle below the tape and land it just past the short service line."),
        BadmintonDrill(name: "High serve", category: "Serves",
                       detail: "Deep high serves to the back court with consistent height and landing."),
        BadmintonDrill(name: "Flick serve", category: "Serves",
                       detail: "A quick flick over an opponent reaching for the low serve."),
        BadmintonDrill(name: "Serve and third shot", category: "Serves",
                       detail: "Serve, read the return, then play a pre-planned third shot."),
        // Defense
        BadmintonDrill(name: "Defense drills", category: "Defense",
                       detail: "Block and lift returns against smashes, then counter-attack."),
        BadmintonDrill(name: "Block defense", category: "Defense",
                       detail: "Block smashes softly to the front court and recover to base."),
        BadmintonDrill(name: "Lift defense", category: "Defense",
                       detail: "Lift smashes high and deep to reset the rally."),
        BadmintonDrill(name: "Drive defense", category: "Defense",
                       detail: "Counter fast drives with flat, low returns down the line."),
        BadmintonDrill(name: "Counter-attack", category: "Defense",
                       detail: "Turn a defensive block into an attacking clear or drop."),
        // Drives
        BadmintonDrill(name: "Drive rally", category: "Drives",
                       detail: "Flat, fast drives down the sidelines with a compact swing."),
        BadmintonDrill(name: "Cross-court drive", category: "Drives",
                       detail: "Drive diagonally across the court; change direction only when called."),
        BadmintonDrill(name: "Drive to body", category: "Drives",
                       detail: "Aim drives at the opponent's body to jam their swing."),
        // Multishuttle
        BadmintonDrill(name: "Multi-shuttle", category: "Multishuttle",
                       detail: "Coach feeds a continuous sequence of shuttles; play the called shot each time."),
        BadmintonDrill(name: "Multiball clear-smash", category: "Multishuttle",
                       detail: "Alternate a high clear with a smash on consecutive feeds."),
        BadmintonDrill(name: "Multiball footwork", category: "Multishuttle",
                       detail: "Feed to moving targets while you cover the court and return to base."),
        // Conditioning
        BadmintonDrill(name: "Conditioning", category: "Conditioning",
                       detail: "Court sprints, shadow rallies, and a short core circuit between blocks."),
        BadmintonDrill(name: "Court sprints", category: "Conditioning",
                       detail: "Repeat six-corner sprints with short, timed rest between sets."),
        BadmintonDrill(name: "Shadow rally", category: "Conditioning",
                       detail: "Play a full rally with no shuttle to rehearse movement and timing."),
        BadmintonDrill(name: "Jump rope", category: "Conditioning",
                       detail: "Skip-rope intervals for foot speed and stamina."),
        // Doubles
        BadmintonDrill(name: "Front-back rotation", category: "Doubles",
                       detail: "Attacking formation: one at the net, one at the rear, rotating after each shot."),
        BadmintonDrill(name: "Side-by-side defense", category: "Doubles",
                       detail: "Hold a parallel defensive shape and cover smashes down the middle and wide."),
        BadmintonDrill(name: "Serve return patterns", category: "Doubles",
                       detail: "Drill low and flick serve returns with a planned third shot."),
        BadmintonDrill(name: "Third-shot follow-up", category: "Doubles",
                       detail: "After the serve return, both players move into the planned attacking shape."),
        // Match play
        BadmintonDrill(name: "Match simulation", category: "Match play",
                       detail: "Play short games with scoring, tactics, and a clear game plan."),
        BadmintonDrill(name: "Pressure games", category: "Match play",
                       detail: "Start at 18–18 or 10–10 to practise closing out tight finishes."),
        BadmintonDrill(name: "Best-of-one review", category: "Match play",
                       detail: "Play one game, then note three things to repeat and one to fix."),
    ]

    /// Names only, for the training form's quick-pick menu.
    static var presets: [String] { drills.map(\.name) }

}

// MARK: - Gym

/// One exercise in the gym library. Names are the stored value; free text is
/// still allowed on the form, so the library is a shortcut, not a cage.
struct GymExercise: Identifiable, Hashable {
    let name: String
    let category: String

    var id: String { name }
}

/// A broad, searchable library of common gym movements. Used by the gym form's
/// inline exercise menu.
nonisolated enum GymExerciseLibrary {
    static let categories = [
        "Chest", "Back", "Shoulders", "Arms", "Legs", "Glutes", "Core", "Cardio", "Mobility",
    ]

    static let exercises: [GymExercise] = [
        // Chest
        GymExercise(name: "Bench press", category: "Chest"),
        GymExercise(name: "Incline dumbbell press", category: "Chest"),
        GymExercise(name: "Dumbbell fly", category: "Chest"),
        GymExercise(name: "Cable crossover", category: "Chest"),
        GymExercise(name: "Push-up", category: "Chest"),
        // Back
        GymExercise(name: "Deadlift", category: "Back"),
        GymExercise(name: "Pull-up", category: "Back"),
        GymExercise(name: "Lat pulldown", category: "Back"),
        GymExercise(name: "Barbell row", category: "Back"),
        GymExercise(name: "Seated cable row", category: "Back"),
        GymExercise(name: "Face pull", category: "Back"),
        // Shoulders
        GymExercise(name: "Overhead press", category: "Shoulders"),
        GymExercise(name: "Lateral raise", category: "Shoulders"),
        GymExercise(name: "Front raise", category: "Shoulders"),
        GymExercise(name: "Rear delt fly", category: "Shoulders"),
        // Arms
        GymExercise(name: "Bicep curl", category: "Arms"),
        GymExercise(name: "Hammer curl", category: "Arms"),
        GymExercise(name: "Tricep pushdown", category: "Arms"),
        GymExercise(name: "Overhead tricep extension", category: "Arms"),
        GymExercise(name: "Dips", category: "Arms"),
        // Legs
        GymExercise(name: "Back squat", category: "Legs"),
        GymExercise(name: "Front squat", category: "Legs"),
        GymExercise(name: "Leg press", category: "Legs"),
        GymExercise(name: "Romanian deadlift", category: "Legs"),
        GymExercise(name: "Walking lunge", category: "Legs"),
        GymExercise(name: "Leg extension", category: "Legs"),
        GymExercise(name: "Leg curl", category: "Legs"),
        GymExercise(name: "Calf raise", category: "Legs"),
        // Glutes
        GymExercise(name: "Hip thrust", category: "Glutes"),
        GymExercise(name: "Glute bridge", category: "Glutes"),
        GymExercise(name: "Bulgarian split squat", category: "Glutes"),
        GymExercise(name: "Cable kickback", category: "Glutes"),
        // Core
        GymExercise(name: "Plank", category: "Core"),
        GymExercise(name: "Crunch", category: "Core"),
        GymExercise(name: "Hanging leg raise", category: "Core"),
        GymExercise(name: "Russian twist", category: "Core"),
        GymExercise(name: "Cable woodchop", category: "Core"),
        GymExercise(name: "Ab wheel", category: "Core"),
        // Cardio
        GymExercise(name: "Treadmill", category: "Cardio"),
        GymExercise(name: "Rowing machine", category: "Cardio"),
        GymExercise(name: "Stationary bike", category: "Cardio"),
        GymExercise(name: "Jump rope", category: "Cardio"),
        GymExercise(name: "Stair climber", category: "Cardio"),
        // Mobility
        GymExercise(name: "Stretching", category: "Mobility"),
        GymExercise(name: "Foam rolling", category: "Mobility"),
        GymExercise(name: "Yoga flow", category: "Mobility"),
        GymExercise(name: "Hip mobility", category: "Mobility"),
        GymExercise(name: "Shoulder dislocates", category: "Mobility"),
    ]

    /// Names only, for the gym form's quick-pick menu.
    static var presets: [String] { exercises.map(\.name) }
}

/// Common focus areas offered as quick chips on the gym form.
nonisolated enum GymFocus: String, CaseIterable, Identifiable {
    case fullBody
    case upperBody
    case lowerBody
    case push
    case pull
    case legs
    case core
    case cardio
    case mobility
    case conditioning

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fullBody: "Full body"
        case .upperBody: "Upper body"
        case .lowerBody: "Lower body"
        case .push: "Push"
        case .pull: "Pull"
        case .legs: "Legs"
        case .core: "Core"
        case .cardio: "Cardio"
        case .mobility: "Mobility"
        case .conditioning: "Conditioning"
        }
    }
}

// MARK: - Training

/// Common focus areas offered as quick chips on the training form.
nonisolated enum TrainingFocus: String, CaseIterable, Identifiable {
    case footwork
    case clears
    case smashes
    case drops
    case netPlay
    case serves
    case defense
    case strategy

    var id: String { rawValue }

    var label: String {
        switch self {
        case .footwork: "Footwork"
        case .clears: "Clears"
        case .smashes: "Smashes"
        case .drops: "Drops"
        case .netPlay: "Net play"
        case .serves: "Serves"
        case .defense: "Defense"
        case .strategy: "Strategy"
        }
    }
}
