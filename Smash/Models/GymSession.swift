import Foundation
import SwiftData

/// One exercise inside a gym session, with its own sets, reps and load.
nonisolated struct GymExerciseEntry: Identifiable, Hashable {
    /// Picker tag for an exercise the player types instead of choosing.
    static let customSentinel = "__custom__"

    let id = UUID()
    var name: String
    var customName: String = ""
    var sets: Int = 3
    var reps: Int = 10
    /// Load in kilograms. `nil` means bodyweight or not recorded.
    var weight: Double? = nil
    /// What the player typed in the weight field, kept as text so the form
    /// doesn't fight the keyboard while they type.
    var weightText: String = ""

    /// Parses a weight typed with either a dot or a comma decimal separator.
    /// Blank, zero and non-numeric input return `nil`.
    static func weightValue(from text: String) -> Double? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty,
              let value = Double(cleaned),
              value.isFinite,
              value > 0 else { return nil }
        return value
    }

    /// Editable text for a stored load. No grouping separator, so the text can
    /// be parsed back with `weightValue(from:)` unchanged.
    static func weightText(from value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    var weightLabel: String? {
        guard let weight, weight > 0 else { return nil }
        let text = weight.formatted(.number.precision(.fractionLength(0...2)))
        return "\(text) kg"
    }
}

/// A gym session — strength or conditioning work away from the badminton court.
@Model
final class GymSession {
    var date: Date = Date()
    /// Duration of the session in minutes.
    var durationMinutes: Int = 60
    /// Quick chips describing what the session focused on.
    var focusAreas: [String] = []
    /// Free-form description of the workout.
    var workoutDescription: String = ""
    /// Every exercise worked on in the session, preset or custom.
    var exerciseNames: [String] = []
    /// Sets completed for each exercise. Parallel to `exerciseNames`.
    var exerciseSets: [Int] = []
    /// Reps completed per set for each exercise. Parallel to `exerciseNames`.
    var exerciseReps: [Int] = []
    /// Load in kilograms for each exercise. `0` means bodyweight or not set.
    /// Parallel to `exerciseNames`.
    var exerciseWeights: [Double] = []
    var notes: String? = nil

    init(
        date: Date = Date(),
        durationMinutes: Int = 60,
        focusAreas: [String] = [],
        workoutDescription: String = "",
        exerciseNames: [String] = [],
        exerciseSets: [Int] = [],
        exerciseReps: [Int] = [],
        exerciseWeights: [Double] = [],
        notes: String? = nil
    ) {
        self.date = date
        self.durationMinutes = durationMinutes
        self.focusAreas = focusAreas
        self.workoutDescription = workoutDescription
        self.exerciseNames = exerciseNames
        self.exerciseSets = exerciseSets
        self.exerciseReps = exerciseReps
        self.exerciseWeights = exerciseWeights
        self.notes = notes
    }

    /// Per-exercise entries, padding any parallel array that is shorter than
    /// the name list so a hand-edited backup can't read past an index.
    var exerciseEntries: [GymExerciseEntry] {
        exerciseNames.enumerated().map { index, name in
            let sets = index < exerciseSets.count ? exerciseSets[index] : 3
            let reps = index < exerciseReps.count ? exerciseReps[index] : 10
            let rawWeight = index < exerciseWeights.count ? exerciseWeights[index] : 0
            let weight = rawWeight > 0 ? rawWeight : nil
            return GymExerciseEntry(
                name: name,
                sets: max(1, sets),
                reps: max(1, reps),
                weight: weight,
                weightText: weight.map(GymExerciseEntry.weightText(from:)) ?? ""
            )
        }
    }

    /// All sets logged in the session, handy for a compact summary line.
    var totalSets: Int {
        exerciseSets.reduce(0, +)
    }

    var duration: TimeInterval { TimeInterval(durationMinutes) * 60 }
}
