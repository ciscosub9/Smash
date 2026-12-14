import Foundation
import SwiftData
import CryptoKit
import CommonCrypto

// MARK: - Snapshots
//
// Plain `Codable` structs mirroring each model. Backups are deliberately
// decoupled from SwiftData so they stay readable, diffable, and stable
// across schema migrations. Nothing here is trusted until `Backup.prepare`
// has sanitized it.

nonisolated struct PlaySessionSnapshot: Codable, Sendable {
    var date: Date
    var durationMinutes: Int
    var discipline: String
    var intensity: String?
    var location: String?
    var opponents: [String]
    var notes: String?

    init(_ session: PlaySession) {
        date = session.date
        durationMinutes = session.durationMinutes
        discipline = session.disciplineRaw
        intensity = session.intensityRaw
        location = session.location
        opponents = session.opponents
        notes = session.notes
    }

    func insert(into context: ModelContext) {
        let session = PlaySession()
        session.date = date
        session.durationMinutes = durationMinutes
        session.disciplineRaw = discipline
        session.intensityRaw = intensity
        session.location = location
        session.opponents = opponents
        session.notes = notes
        context.insert(session)
    }
}

nonisolated struct TrainingSessionSnapshot: Codable, Sendable {
    var date: Date
    var durationMinutes: Int
    var focusAreas: [String]
    var drillsDescription: String
    var drillNames: [String]
    var drillSets: [Int]
    var drillIntensities: [String]
    var setsDone: Int?
    var intensity: String?
    var notes: String?

    /// Older backups stored one `drillName`; it becomes the first entry of
    /// `drillNames`. A legacy `coach` key is ignored during decoding.
    var drillName: String?

    private enum CodingKeys: String, CodingKey {
        case date, durationMinutes, focusAreas, drillsDescription
        case drillNames, drillSets, drillIntensities, setsDone, intensity, notes, drillName
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        date = try values.decode(Date.self, forKey: .date)
        durationMinutes = try values.decode(Int.self, forKey: .durationMinutes)
        focusAreas = try values.decodeIfPresent([String].self, forKey: .focusAreas) ?? []
        drillsDescription = try values.decodeIfPresent(String.self, forKey: .drillsDescription) ?? ""
        drillNames = try values.decodeIfPresent([String].self, forKey: .drillNames) ?? []
        drillSets = try values.decodeIfPresent([Int].self, forKey: .drillSets) ?? []
        drillIntensities = try values.decodeIfPresent([String].self, forKey: .drillIntensities) ?? []
        setsDone = try values.decodeIfPresent(Int.self, forKey: .setsDone)
        intensity = try values.decodeIfPresent(String.self, forKey: .intensity)
        notes = try values.decodeIfPresent(String.self, forKey: .notes)
        drillName = try values.decodeIfPresent(String.self, forKey: .drillName)
    }

    init(_ session: TrainingSession) {
        date = session.date
        durationMinutes = session.durationMinutes
        focusAreas = session.focusAreas
        drillsDescription = session.drillsDescription
        drillNames = session.drillNames
        drillSets = session.drillSets
        drillIntensities = session.drillIntensities
        setsDone = session.setsDone
        intensity = session.intensityRaw
        notes = session.notes
        drillName = nil
    }

    func insert(into context: ModelContext) {
        let session = TrainingSession()
        session.date = date
        session.durationMinutes = durationMinutes
        session.focusAreas = focusAreas
        session.drillsDescription = drillsDescription
        let names = drillNames.isEmpty ? (drillName.map { [$0] } ?? []) : drillNames
        session.drillNames = names
        if !drillSets.isEmpty || !drillIntensities.isEmpty {
            session.drillSets = drillSets
            session.drillIntensities = drillIntensities
        } else {
            session.drillSets = setsDone.map { Array(repeating: $0, count: names.count) } ?? []
            session.drillIntensities = intensity.map { Array(repeating: $0, count: names.count) } ?? []
        }
        session.setsDone = setsDone
        session.intensityRaw = intensity
        session.notes = notes
        context.insert(session)
    }
}

nonisolated struct GymSessionSnapshot: Codable, Sendable {
    var date: Date
    var durationMinutes: Int
    var focusAreas: [String]
    var workoutDescription: String
    var exerciseNames: [String]
    var exerciseSets: [Int]
    var exerciseReps: [Int]
    var exerciseWeights: [Double]
    var notes: String?

    private enum CodingKeys: String, CodingKey {
        case date, durationMinutes, focusAreas, workoutDescription
        case exerciseNames, exerciseSets, exerciseReps, exerciseWeights, notes
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        date = try values.decode(Date.self, forKey: .date)
        durationMinutes = try values.decode(Int.self, forKey: .durationMinutes)
        focusAreas = try values.decodeIfPresent([String].self, forKey: .focusAreas) ?? []
        workoutDescription = try values.decodeIfPresent(String.self, forKey: .workoutDescription) ?? ""
        exerciseNames = try values.decodeIfPresent([String].self, forKey: .exerciseNames) ?? []
        exerciseSets = try values.decodeIfPresent([Int].self, forKey: .exerciseSets) ?? []
        exerciseReps = try values.decodeIfPresent([Int].self, forKey: .exerciseReps) ?? []
        exerciseWeights = try values.decodeIfPresent([Double].self, forKey: .exerciseWeights) ?? []
        notes = try values.decodeIfPresent(String.self, forKey: .notes)
    }

    init(_ session: GymSession) {
        date = session.date
        durationMinutes = session.durationMinutes
        focusAreas = session.focusAreas
        workoutDescription = session.workoutDescription
        exerciseNames = session.exerciseNames
        exerciseSets = session.exerciseSets
        exerciseReps = session.exerciseReps
        exerciseWeights = session.exerciseWeights
        notes = session.notes
    }

    func insert(into context: ModelContext) {
        let session = GymSession()
        session.date = date
        session.durationMinutes = durationMinutes
        session.focusAreas = focusAreas
        session.workoutDescription = workoutDescription
        session.exerciseNames = exerciseNames
        session.exerciseSets = exerciseSets
        session.exerciseReps = exerciseReps
        session.exerciseWeights = exerciseWeights
        session.notes = notes
        context.insert(session)
    }
}

nonisolated struct TournamentSnapshot: Codable, Sendable {
    var id: UUID
    var name: String
    var type: String
    /// Optional so backups made before these fields existed still import.
    var discipline: String?
    var ageGroup: String?
    var tier: String?
    var startDate: Date
    var endDate: Date?
    var placement: String?
    var strategyNotes: String?

    init(_ tournament: Tournament) {
        id = tournament.id
        name = tournament.name
        type = tournament.typeRaw
        discipline = tournament.disciplineRaw
        ageGroup = tournament.ageGroupRaw
        tier = tournament.tierRaw
        startDate = tournament.startDate
        endDate = tournament.endDate
        placement = tournament.placementRaw
        strategyNotes = tournament.strategyNotes
    }

    func insert(into context: ModelContext) -> Tournament {
        let tournament = Tournament()
        tournament.id = id
        tournament.name = name
        tournament.typeRaw = type
        tournament.disciplineRaw = discipline ?? Discipline.singles.rawValue
        tournament.ageGroupRaw = ageGroup ?? AgeGroup.open.rawValue
        tournament.tierRaw = tier ?? TournamentTier.club.rawValue
        tournament.startDate = startDate
        tournament.endDate = endDate
        tournament.placementRaw = placement
        tournament.strategyNotes = strategyNotes
        context.insert(tournament)
        return tournament
    }
}

nonisolated struct MatchSnapshot: Codable, Sendable {
    var date: Date
    var opponent: String
    /// Optional so backups made before partners existed still import cleanly.
    var partner: String?
    var discipline: String
    var pointSystem: String
    var format: String
    var myGameScores: [Int]
    var opponentGameScores: [Int]
    var notes: String?
    var opponentLevel: String?
    var intensity: String?
    var tournamentID: UUID?

    init(_ match: Match) {
        date = match.date
        opponent = match.opponent
        partner = match.partner.isEmpty ? nil : match.partner
        discipline = match.disciplineRaw
        pointSystem = match.pointSystemRaw
        format = match.formatRaw
        myGameScores = match.myGameScores
        opponentGameScores = match.opponentGameScores
        notes = match.notes
        opponentLevel = match.opponentLevelRaw
        intensity = match.intensityRaw
        tournamentID = match.tournament?.id
    }

    func insert(into context: ModelContext, tournament: Tournament?) {
        let match = Match()
        match.date = date
        match.opponent = opponent
        match.partner = partner ?? ""
        match.disciplineRaw = discipline
        match.pointSystemRaw = pointSystem
        match.formatRaw = format
        match.myGameScores = myGameScores
        match.opponentGameScores = opponentGameScores
        match.notes = notes
        match.opponentLevelRaw = opponentLevel
        match.intensityRaw = intensity
        match.tournament = tournament
        context.insert(match)
    }
}

nonisolated struct PlayerSnapshot: Codable, Sendable {
    var name: String
    var level: String?
    var notes: String?
    var addedAt: Date

    init(_ player: Player) {
        name = player.name
        level = player.levelRaw
        notes = player.notes
        addedAt = player.addedAt
    }

    func insert(into context: ModelContext) {
        context.insert(Player(name: name, level: level.flatMap(SkillLevel.init(rawValue:)), notes: notes, addedAt: addedAt))
    }
}

nonisolated struct WalletEntrySnapshot: Codable, Sendable {
    var date: Date
    /// Canonical money value. Older development backups used an `amount`
    /// decimal field; it is converted below and never written again.
    var amountMinor: Int64
    /// `expense` or `income`. Backups from before income existed default to
    /// expense.
    var kind: String
    var category: String
    var notes: String?

    private enum CodingKeys: String, CodingKey {
        case date, amountMinor, amount, kind, category, notes
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        date = try values.decode(Date.self, forKey: .date)
        if let minor = try values.decodeIfPresent(Int64.self, forKey: .amountMinor) {
            amountMinor = minor
        } else if let legacy = try values.decodeIfPresent(Decimal.self, forKey: .amount) {
            amountMinor = WalletEntry.minorUnits(from: legacy)
        } else {
            amountMinor = 0
        }
        kind = try values.decodeIfPresent(String.self, forKey: .kind) ?? MoneyKind.expense.rawValue
        category = try values.decodeIfPresent(String.self, forKey: .category) ?? ""
        notes = try values.decodeIfPresent(String.self, forKey: .notes)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(date, forKey: .date)
        try values.encode(amountMinor, forKey: .amountMinor)
        try values.encode(kind, forKey: .kind)
        try values.encode(category, forKey: .category)
        try values.encodeIfPresent(notes, forKey: .notes)
    }

    init(_ entry: WalletEntry) {
        date = entry.date
        amountMinor = entry.amountMinor
        kind = entry.kind.rawValue
        category = entry.category
        notes = entry.notes
    }

    func insert(into context: ModelContext) {
        let entry = WalletEntry()
        entry.date = date
        entry.amountMinor = amountMinor
        entry.kindRaw = kind
        entry.category = category
        entry.notes = notes
        context.insert(entry)
    }
}

nonisolated struct BackupBundle: Codable, Sendable {
    /// Bump when the snapshot format changes; importers can migrate.
    var formatVersion: Int = 1
    var exportedAt: Date = Date()
    var player: PlayerProfileSnapshot?
    var playSessions: [PlaySessionSnapshot] = []
    var trainingSessions: [TrainingSessionSnapshot] = []
    var gymSessions: [GymSessionSnapshot] = []
    var tournaments: [TournamentSnapshot] = []
    var matches: [MatchSnapshot] = []
    var players: [PlayerSnapshot] = []
    /// New backups write `walletEntries`. The old `expenses` key is still
    /// decoded so backups made before income existed keep importing. Each
    /// snapshot carries its own expense/income kind.
    var walletEntries: [WalletEntrySnapshot] = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case formatVersion, exportedAt, player
        case playSessions, trainingSessions, gymSessions, tournaments, matches, players
        case walletEntries, expenses
    }

    /// Snapshots from older versions omit keys added later. Defaults only apply
    /// when decoding is written by hand, so every key is optional here.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        formatVersion = try values.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
        exportedAt = try values.decodeIfPresent(Date.self, forKey: .exportedAt) ?? Date()
        player = try values.decodeIfPresent(PlayerProfileSnapshot.self, forKey: .player)
        playSessions = try values.decodeIfPresent([PlaySessionSnapshot].self, forKey: .playSessions) ?? []
        trainingSessions = try values.decodeIfPresent([TrainingSessionSnapshot].self, forKey: .trainingSessions) ?? []
        gymSessions = try values.decodeIfPresent([GymSessionSnapshot].self, forKey: .gymSessions) ?? []
        tournaments = try values.decodeIfPresent([TournamentSnapshot].self, forKey: .tournaments) ?? []
        matches = try values.decodeIfPresent([MatchSnapshot].self, forKey: .matches) ?? []
        players = try values.decodeIfPresent([PlayerSnapshot].self, forKey: .players) ?? []
        if let current = try values.decodeIfPresent([WalletEntrySnapshot].self, forKey: .walletEntries) {
            walletEntries = current
        } else {
            walletEntries = try values.decodeIfPresent([WalletEntrySnapshot].self, forKey: .expenses) ?? []
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(formatVersion, forKey: .formatVersion)
        try values.encode(exportedAt, forKey: .exportedAt)
        try values.encodeIfPresent(player, forKey: .player)
        try values.encode(playSessions, forKey: .playSessions)
        try values.encode(trainingSessions, forKey: .trainingSessions)
        try values.encode(gymSessions, forKey: .gymSessions)
        try values.encode(tournaments, forKey: .tournaments)
        try values.encode(matches, forKey: .matches)
        try values.encode(players, forKey: .players)
        try values.encode(walletEntries, forKey: .walletEntries)
    }
}

/// A fully decoded, bounds-checked snapshot. Created off the main actor by
/// `Backup.prepare`, then handed to `Backup.apply` for the SwiftData writes.
nonisolated struct ValidatedBackup: Sendable {
    var player: PlayerProfileSnapshot?
    var playSessions: [PlaySessionSnapshot] = []
    var trainingSessions: [TrainingSessionSnapshot] = []
    var gymSessions: [GymSessionSnapshot] = []
    var tournaments: [TournamentSnapshot] = []
    var matches: [MatchSnapshot] = []
    var players: [PlayerSnapshot] = []
    var walletEntries: [WalletEntrySnapshot] = []
    var droppedGames = 0
}

// MARK: - Encryption
//
// Optional password protection for exported files:
// PBKDF2-SHA256 derives the key, AES-GCM authenticates and encrypts.
// A wrong password fails loudly (GCM tag mismatch) — never silently
// imports garbage. Attacker-controlled encryption parameters are validated
// before they reach CommonCrypto so a bad file can't trap or hang the app.

nonisolated enum BackupCrypto {
    private struct EncryptedFile: Codable {
        /// Marker distinguishing encrypted files from plain JSON.
        var smashEncryptedBackup: Payload
    }

    private struct Payload: Codable {
        var salt: String
        var iterations: Int
        /// AES-GCM combined box: nonce + ciphertext + tag, base64.
        var ciphertext: String
    }

    static let iterations = 600_000
    /// Iterations are file metadata, not a knob an imported file gets to pick.
    /// Accepting arbitrary values lets a crafted backup force seconds of PBKDF2
    /// work or claim a trivially weak KDF, so only the value we write is valid.
    static let minIterations = iterations
    static let maxIterations = iterations
    private static let minSaltBytes = 8
    private static let maxSaltBytes = 64
    /// AES-GCM combined boxes carry a 12-byte nonce and a 16-byte tag.
    private static let gcmOverhead = 28

    static func isEncrypted(_ data: Data) -> Bool {
        (try? JSONDecoder().decode(EncryptedFile.self, from: data)) != nil
    }

    static func encrypt(_ plaintext: Data, password: String) throws -> Data {
        guard !password.isEmpty else {
            throw Backup.Failure(message: "Password can't be empty.")
        }
        guard plaintext.count <= BackupFormat.maxBackupBytes else {
            throw Backup.Failure(message: "This backup is too large to encrypt.")
        }

        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!)
        }
        guard status == errSecSuccess else {
            throw Backup.Failure(message: "Couldn't generate encryption salt.")
        }

        let key = try Self.key(password: password, salt: salt, iterations: iterations)
        let box = try AES.GCM.seal(plaintext, using: key)
        guard let combined = box.combined else {
            throw Backup.Failure(message: "Encryption failed.")
        }

        let file = EncryptedFile(smashEncryptedBackup: Payload(
            salt: salt.base64EncodedString(),
            iterations: iterations,
            ciphertext: combined.base64EncodedString()
        ))
        return try prettyJSONEncoder().encode(file)
    }

    static func decrypt(_ data: Data, password: String) throws -> Data {
        guard data.count <= BackupFormat.maxEncryptedBackupBytes else {
            throw Backup.Failure(message: "This backup file is too large to import.")
        }
        let file: EncryptedFile
        do {
            file = try JSONDecoder().decode(EncryptedFile.self, from: data)
        } catch {
            throw Backup.Failure(message: "This isn't a password-protected Smash backup.")
        }
        let payload = file.smashEncryptedBackup

        guard payload.iterations >= minIterations, payload.iterations <= maxIterations else {
            throw Backup.Failure(message: "This backup's encryption settings are unsupported.")
        }
        guard let salt = Data(base64Encoded: payload.salt),
              (minSaltBytes...maxSaltBytes).contains(salt.count) else {
            throw Backup.Failure(message: "Backup file is damaged (invalid salt).")
        }
        guard let combined = Data(base64Encoded: payload.ciphertext),
              combined.count >= Self.gcmOverhead,
              combined.count <= BackupFormat.maxBackupBytes + Self.gcmOverhead else {
            throw Backup.Failure(message: "Backup file is damaged (invalid ciphertext).")
        }
        guard !password.isEmpty else {
            throw Backup.Failure(message: "Password can't be empty.")
        }

        let key = try Self.key(password: password, salt: salt, iterations: payload.iterations)
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            let plaintext = try AES.GCM.open(box, using: key)
            guard plaintext.count <= BackupFormat.maxBackupBytes else {
                throw Backup.Failure(message: "This backup file is too large to import (over 50 MB).")
            }
            return plaintext
        } catch let failure as Backup.Failure {
            throw failure
        } catch {
            throw Backup.Failure(message: "Wrong password — the backup couldn't be decrypted.")
        }
    }

    private static func key(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        SymmetricKey(data: try pbkdf2(password: password, salt: salt, iterations: iterations))
    }

    /// PBKDF2-SHA256 via CommonCrypto. Every parameter is validated before it
    /// is converted or passed to C — no traps, no unbounded work.
    private static func pbkdf2(password: String, salt: Data, iterations: Int, keyLength: Int = 32) throws -> Data {
        guard (minIterations...maxIterations).contains(iterations) else {
            throw Backup.Failure(message: "This backup's encryption settings are unsupported.")
        }
        guard (minSaltBytes...maxSaltBytes).contains(salt.count) else {
            throw Backup.Failure(message: "Backup file is damaged (invalid salt).")
        }
        let passwordData = Data(password.utf8)
        guard !passwordData.isEmpty else {
            throw Backup.Failure(message: "Password can't be empty.")
        }
        var derived = Data(repeating: 0, count: keyLength)

        let status = derived.withUnsafeMutableBytes { derivedBytes in
            salt.withUnsafeBytes { saltBytes in
                passwordData.withUnsafeBytes { passwordBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.bindMemory(to: Int8.self).baseAddress,
                        passwordData.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(iterations),
                        derivedBytes.bindMemory(to: UInt8.self).baseAddress,
                        keyLength
                    )
                }
            }
        }
        guard status == kCCSuccess else {
            throw Backup.Failure(message: "Couldn't derive an encryption key from this password.")
        }
        return derived
    }

    private static func prettyJSONEncoder() -> JSONEncoder {
        BackupFormat.prettyJSONEncoder()
    }
}

/// Shared limits and encoder used by `BackupCrypto` and `Backup`.
nonisolated enum BackupFormat {
    /// A backup's records, profile and plaintext JSON are capped here.
    static let maxBackupBytes = 50 * 1024 * 1024
    /// Encrypted files are base64, so a maximum-size backup grows by about a
    /// third. The import cap has to cover the largest file `encrypt` can make.
    static let maxEncryptedBackupBytes = 70 * 1024 * 1024
    static let maxRecordsPerKind = 50_000
    static let maxTotalRecords = 100_000
    static let maxDurationMinutes = 365 * 24 * 60
    static let maxGamesPerMatch = 100
    /// The forms allow any number of games up to 20. Best-of-three uses three.
    static let maxContinuousGames = 20
    static let maxPointsPerGame = 1_000
    static let maxDrillsPerSession = 50
    static let maxExercisesPerSession = 50
    static let maxWeightKg = 1_000.0
    static let maxTextLength = 20_000
    /// Imported dates are clamped so a malformed file can't push an extreme
    /// timestamp into date formatting or stats calculations.
    static let minDate = Date(timeIntervalSince1970: 0)
    static let maxDate = Date(timeIntervalSince1970: 4_102_444_800) // 2100-01-01

    static func prettyJSONEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

// MARK: - Export / import

nonisolated struct ImportSummary: Equatable, Sendable {
    var playSessions = 0
    var trainingSessions = 0
    var gymSessions = 0
    var tournaments = 0
    var matches = 0
    var players = 0
    var walletEntries = 0
    var reusedTournaments = 0
    var droppedGames = 0
    var restoredProfile = false

    var description: String {
        var parts: [String] = []
        if playSessions > 0 { parts.append("\(playSessions) play") }
        if trainingSessions > 0 { parts.append("\(trainingSessions) training") }
        if gymSessions > 0 { parts.append("\(gymSessions) gym") }
        if matches > 0 { parts.append("\(matches) match" + (matches == 1 ? "" : "es")) }
        if tournaments > 0 { parts.append("\(tournaments) tournament" + (tournaments == 1 ? "" : "s")) }
        if players > 0 { parts.append("\(players) player" + (players == 1 ? "" : "s")) }
        if walletEntries > 0 { parts.append("\(walletEntries) entr" + (walletEntries == 1 ? "y" : "ies")) }

        let reusedNote = "\(reusedTournaments) tournament\(reusedTournaments == 1 ? "" : "s") already in Smash."
        var message: String
        if parts.isEmpty {
            message = reusedTournaments > 0
                ? "Nothing new to add. \(reusedNote)"
                : "No new records in the file."
        } else {
            message = "Added " + parts.joined(separator: ", ") + "."
            if reusedTournaments > 0 { message += " \(reusedNote)" }
        }
        if droppedGames > 0 {
            message += " Skipped \(droppedGames) impossible game score\(droppedGames == 1 ? "" : "s")."
        }
        return message
    }
}

nonisolated enum Backup {
    /// Human-readable failure messages surfaced directly in the Settings alert.
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: Export

    /// Builds the snapshot from the store. Runs on the main actor because it
    /// reads SwiftData models and the locally cached profile values.
    static func makeBundle(context: ModelContext) throws -> BackupBundle {
        var bundle = BackupBundle()

        bundle.player = PlayerProfileSnapshot(
            name: PlayerProfile.name,
            skillLevel: PlayerProfile.skillLevel,
            avatar: PlayerProfile.avatar,
            avatarColor: PlayerProfile.avatarColor,
            goalKind: PlayerGoal.kind,
            goalTarget: PlayerGoal.target,
            appearance: AppearancePreference.current,
            dashboardPeriod: DashboardPeriod.current,
            timeFormat: TimePreference.format,
            currency: CurrencyPreference.code
        )
        bundle.playSessions = try context.fetch(FetchDescriptor<PlaySession>()).map(PlaySessionSnapshot.init)
        bundle.trainingSessions = try context.fetch(FetchDescriptor<TrainingSession>()).map(TrainingSessionSnapshot.init)
        bundle.gymSessions = try context.fetch(FetchDescriptor<GymSession>()).map(GymSessionSnapshot.init)
        bundle.tournaments = try context.fetch(FetchDescriptor<Tournament>()).map(TournamentSnapshot.init)
        bundle.matches = try context.fetch(FetchDescriptor<Match>()).map(MatchSnapshot.init)
        bundle.players = try context.fetch(FetchDescriptor<Player>()).map(PlayerSnapshot.init)
        bundle.walletEntries = try context.fetch(FetchDescriptor<WalletEntry>()).map(WalletEntrySnapshot.init)

        return bundle
    }

    /// Pure JSON encoding — safe to call from a detached task.
    static func encode(_ bundle: BackupBundle) throws -> Data {
        let data = try BackupFormat.prettyJSONEncoder().encode(bundle)
        guard data.count <= BackupFormat.maxBackupBytes else {
            throw Failure(message: "This backup is too large to export (over 50 MB).")
        }
        return data
    }

    /// Convenience for tests and manual exports; migration uses the granular API.
    static func exportData(context: ModelContext) throws -> Data {
        try encode(makeBundle(context: context))
    }

    // MARK: Validation

    /// Decodes and sanitizes a backup without touching SwiftData or
    /// UserDefaults. Safe to call from a detached task: nothing here mutates
    /// app state, and every value is bounded before models are created.
    static func prepare(_ data: Data) throws -> ValidatedBackup {
        guard data.count <= BackupFormat.maxBackupBytes else {
            throw Failure(message: "This backup file is too large to import (over 50 MB).")
        }

        // Count the arrays before building typed models. A 50 MB file of tiny
        // objects can expand into millions of Swift structs; reject it while
        // the in-memory representation is still cheap. If this quick parse
        // fails, the typed decode below returns the proper format error.
        if let root = try? JSONSerialization.jsonObject(with: data),
           let json = root as? [String: Any] {
            var total = 0
            for key in [
                "playSessions", "trainingSessions", "gymSessions", "tournaments",
                "matches", "players", "walletEntries", "expenses",
            ] {
                let count = (json[key] as? [Any])?.count ?? 0
                guard count <= BackupFormat.maxRecordsPerKind else {
                    throw Failure(message: "This backup contains too many records to import.")
                }
                total += count
            }
            guard total <= BackupFormat.maxTotalRecords else {
                throw Failure(message: "This backup contains too many records to import.")
            }
        }

        let bundle: BackupBundle
        do {
            bundle = try JSONDecoder().decode(BackupBundle.self, from: data)
        } catch {
            throw Failure(message: "This isn't a Smash backup file.")
        }

        guard bundle.formatVersion == 1 else {
            throw Failure(message: "This backup uses format version \(bundle.formatVersion); this version of Smash supports version 1 only.")
        }

        let counts = [
            bundle.playSessions.count, bundle.trainingSessions.count,
            bundle.gymSessions.count, bundle.tournaments.count,
            bundle.matches.count, bundle.players.count,
            bundle.walletEntries.count,
        ]
        guard counts.allSatisfy({ $0 <= BackupFormat.maxRecordsPerKind }),
              counts.reduce(0, +) <= BackupFormat.maxTotalRecords else {
            throw Failure(message: "This backup contains too many records to import.")
        }

        var result = ValidatedBackup()
        result.player = sanitize(bundle.player)
        result.playSessions = bundle.playSessions.map(sanitize)
        result.trainingSessions = bundle.trainingSessions.map(sanitize)
        result.gymSessions = bundle.gymSessions.map(sanitize)
        result.tournaments = bundle.tournaments.map(sanitize)
        let matches = bundle.matches.map(sanitize)
        result.matches = matches.map(\.match)
        result.droppedGames = matches.reduce(0) { $0 + $1.droppedGames }
        result.players = bundle.players.map(sanitize)
        result.walletEntries = bundle.walletEntries.map(sanitize)
        return result
    }

    private static func text(_ value: String?, limit: Int = BackupFormat.maxTextLength) -> String? {
        value.map { String($0.prefix(limit)) }
    }

    private static func duration(_ minutes: Int) -> Int {
        min(max(minutes, 0), BackupFormat.maxDurationMinutes)
    }

    private static func boundedDate(_ date: Date) -> Date {
        min(max(date, BackupFormat.minDate), BackupFormat.maxDate)
    }

    private static func sanitize(_ snapshot: PlayerProfileSnapshot?) -> PlayerProfileSnapshot? {
        guard var player = snapshot else { return nil }
        player.name = String(player.name.prefix(200))
        player.skillLevel = player.skillLevel.flatMap { SkillLevel(rawValue: $0)?.rawValue }
        player.avatar = player.avatar.flatMap { PlayerProfile.avatarChoices.contains($0) ? $0 : nil }
        player.avatarColor = player.avatarColor.flatMap { PlayerProfile.avatarColors.contains($0) ? $0 : nil }
        player.goalKind = player.goalKind.flatMap { GoalKind(rawValue: $0)?.rawValue }
        player.goalTarget = player.goalTarget.map {
            min(max($0, 1), GoalKind.monthly.targetRange.upperBound)
        }
        player.appearance = player.appearance.flatMap { AppearancePreference(rawValue: $0)?.rawValue }
        player.dashboardPeriod = player.dashboardPeriod.flatMap { DashboardPeriod.Period(rawValue: $0)?.rawValue }
        player.timeFormat = player.timeFormat.flatMap { TimePreference.Format(rawValue: $0)?.rawValue }
        player.currency = player.currency.flatMap {
            let normalized = $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return CurrencyPreference.isValid(normalized) ? normalized : nil
        }
        return player
    }

    private static func sanitize(_ snapshot: PlaySessionSnapshot) -> PlaySessionSnapshot {
        var session = snapshot
        session.date = boundedDate(session.date)
        session.durationMinutes = duration(session.durationMinutes)
        session.discipline = (Discipline(rawValue: session.discipline) ?? .singles).rawValue
        session.intensity = session.intensity.flatMap { Intensity(rawValue: $0)?.rawValue }
        session.location = text(session.location, limit: 500)
        session.notes = text(session.notes)
        session.opponents = Array(session.opponents.prefix(100).map { String($0.prefix(200)) })
        return session
    }

    private static func sanitize(_ snapshot: TrainingSessionSnapshot) -> TrainingSessionSnapshot {
        var session = snapshot
        session.date = boundedDate(session.date)
        session.durationMinutes = duration(session.durationMinutes)
        session.focusAreas = Array(session.focusAreas.prefix(50).map { String($0.prefix(100)) })
        session.drillsDescription = text(session.drillsDescription) ?? ""
        session.notes = text(session.notes)
        session.setsDone = session.setsDone.map { min(max($0, 1), 50) }
        session.intensity = session.intensity.flatMap { Intensity(rawValue: $0)?.rawValue }

        let legacyName = session.drillName.flatMap { text($0, limit: 200) }.flatMap { $0.isEmpty ? nil : $0 }
        let names = session.drillNames.isEmpty
            ? (legacyName.map { [$0] } ?? [])
            : session.drillNames
        let drills = Array(names.prefix(BackupFormat.maxDrillsPerSession)
            .map { String($0.prefix(200)) }
            .filter { !$0.isEmpty })

        // Parallel arrays always match the drill count: pad or trim instead of
        // letting a malformed file leave the detail view reading past an index.
        var sets = Array(session.drillSets.prefix(drills.count))
        sets.append(contentsOf: repeatElement(1, count: drills.count - sets.count))
        var intensities = Array(session.drillIntensities.prefix(drills.count))
        intensities.append(contentsOf: repeatElement("", count: drills.count - intensities.count))

        session.drillNames = drills
        session.drillSets = sets.map { min(max($0, 1), 50) }
        session.drillIntensities = intensities.map { Intensity(rawValue: $0)?.rawValue ?? "" }
        session.drillName = nil
        return session
    }

    private static func sanitize(_ snapshot: GymSessionSnapshot) -> GymSessionSnapshot {
        var session = snapshot
        session.date = boundedDate(session.date)
        session.durationMinutes = duration(session.durationMinutes)
        session.focusAreas = Array(session.focusAreas.prefix(50).map { String($0.prefix(100)) })
        session.workoutDescription = text(session.workoutDescription) ?? ""
        session.notes = text(session.notes)

        let names = Array(session.exerciseNames.prefix(BackupFormat.maxExercisesPerSession)
            .map { String($0.prefix(200)) }
            .filter { !$0.isEmpty })

        // Parallel arrays always match the exercise count: pad or trim instead
        // of letting a malformed file leave the card reading past an index.
        var sets = Array(session.exerciseSets.prefix(names.count))
        sets.append(contentsOf: repeatElement(3, count: names.count - sets.count))
        var reps = Array(session.exerciseReps.prefix(names.count))
        reps.append(contentsOf: repeatElement(10, count: names.count - reps.count))
        var weights = Array(session.exerciseWeights.prefix(names.count))
        weights.append(contentsOf: repeatElement(0, count: names.count - weights.count))

        session.exerciseNames = names
        session.exerciseSets = sets.map { min(max($0, 1), 20) }
        session.exerciseReps = reps.map { min(max($0, 1), 100) }
        session.exerciseWeights = weights.map {
            guard $0.isFinite else { return 0 }
            return min(max($0, 0), BackupFormat.maxWeightKg)
        }
        return session
    }

    private static func sanitize(_ snapshot: TournamentSnapshot) -> TournamentSnapshot {
        var tournament = snapshot
        tournament.name = text(tournament.name, limit: 200) ?? ""
        tournament.type = (TournamentType(rawValue: tournament.type) ?? .roundRobin).rawValue
        tournament.discipline = (Discipline(rawValue: tournament.discipline ?? "") ?? .singles).rawValue
        tournament.ageGroup = (AgeGroup(rawValue: tournament.ageGroup ?? "") ?? .open).rawValue
        tournament.tier = (TournamentTier(rawValue: tournament.tier ?? "") ?? .club).rawValue
        tournament.placement = tournament.placement.flatMap { raw in
            (raw == Placement.legacyThirdRaw ? Placement.semiFinal : Placement(rawValue: raw))?.rawValue
        }
        tournament.strategyNotes = text(tournament.strategyNotes)
        tournament.startDate = boundedDate(tournament.startDate)
        tournament.endDate = tournament.endDate.map(boundedDate)
        if let end = tournament.endDate, end < tournament.startDate { tournament.endDate = nil }
        return tournament
    }

    private static func sanitize(_ snapshot: MatchSnapshot) -> (match: MatchSnapshot, droppedGames: Int) {
        var match = snapshot
        match.date = boundedDate(match.date)
        match.opponent = text(match.opponent, limit: 200) ?? ""
        match.partner = text(match.partner, limit: 200)
        match.discipline = (Discipline(rawValue: match.discipline) ?? .singles).rawValue
        let pointSystem = PointSystem(rawValue: match.pointSystem) ?? .points21
        match.pointSystem = pointSystem.rawValue
        let decodedFormat = MatchFormat(rawValue: match.format)
        let format: MatchFormat
        if pointSystem.supportsBestOf3 {
            format = decodedFormat ?? .bestOf3
        } else {
            // Older continuous records used best of three. Keep that stored
            // format so their saved win/loss rule stays the same. New
            // continuous records are created with any number of games.
            format = decodedFormat ?? .singleGame
        }
        match.format = format.rawValue
        match.opponentLevel = match.opponentLevel.flatMap { SkillLevel(rawValue: $0)?.rawValue }
        match.intensity = match.intensity.flatMap { Intensity(rawValue: $0)?.rawValue }
        match.notes = text(match.notes)

        // Outcome reads every score slot, but validation only checks the slots
        // the format allows. Trim first so a malformed file can't smuggle extra
        // games past validation and flip the recorded result.
        let gameLimit = format == .bestOf3 ? 3 : BackupFormat.maxContinuousGames
        let count = min(max(match.myGameScores.count, match.opponentGameScores.count), gameLimit)
        var mine = Array(match.myGameScores.prefix(count))
        var theirs = Array(match.opponentGameScores.prefix(count))
        mine.append(contentsOf: repeatElement(0, count: count - mine.count))
        theirs.append(contentsOf: repeatElement(0, count: count - theirs.count))
        mine = mine.map { min(max($0, 0), BackupFormat.maxPointsPerGame) }
        theirs = theirs.map { min(max($0, 0), BackupFormat.maxPointsPerGame) }

        // A file can claim a game no scoring system could produce. Zero both
        // sides so it reads as unplayed instead of skewing every downstream
        // outcome, rating and stat.
        let invalid = MatchLogic.invalidGameIndexes(
            myGameScores: mine,
            opponentGameScores: theirs,
            format: format,
            pointSystem: pointSystem,
            gameCount: count
        )
        var dropped = 0
        for index in invalid where mine.indices.contains(index) {
            guard mine[index] > 0 || theirs[index] > 0 else { continue }
            mine[index] = 0
            theirs[index] = 0
            dropped += 1
        }
        match.myGameScores = mine
        match.opponentGameScores = theirs
        return (match, dropped)
    }

    private static func sanitize(_ snapshot: PlayerSnapshot) -> PlayerSnapshot {
        var player = snapshot
        player.addedAt = boundedDate(player.addedAt)
        player.name = text(player.name, limit: 200) ?? ""
        player.level = player.level.flatMap { SkillLevel(rawValue: $0)?.rawValue }
        player.notes = text(player.notes)
        return player
    }

    private static func sanitize(_ snapshot: WalletEntrySnapshot) -> WalletEntrySnapshot {
        var entry = snapshot
        entry.date = boundedDate(entry.date)
        entry.amountMinor = min(max(entry.amountMinor, 0), WalletEntry.maxAmountMinor)
        let kind = MoneyKind(rawValue: entry.kind) ?? .expense
        entry.kind = kind.rawValue
        let category = text(entry.category, limit: 80)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        entry.category = category.isEmpty
            ? (kind == .income ? IncomeCategory.other.rawValue : ExpenseCategory.other.rawValue)
            : category
        entry.notes = text(entry.notes)
        return entry
    }

    // MARK: Import

    /// Convenience for callers that already hold raw file bytes. Import is
    /// validated before any model is inserted, and the profile is written
    /// only after the SwiftData save succeeds.
    static func importData(_ data: Data, into context: ModelContext) throws -> ImportSummary {
        try apply(prepare(data), into: context)
    }

    /// Inserts every record in the validated snapshot, saves once, then
    /// restores the profile. Existing records are never touched or replaced;
    /// tournament ↔ match links are re-established defensively.
    static func apply(
        _ backup: ValidatedBackup,
        into context: ModelContext,
        restoreProfile: Bool = true
    ) throws -> ImportSummary {
        var summary = ImportSummary()
        summary.droppedGames = backup.droppedGames
        var tournamentsById: [UUID: Tournament] = [:]
        var storedTournamentIDs = Set<UUID>()
        var reportedReused = Set<UUID>()

        do {
            // Reuse tournaments that are already in the store. Import stays
            // additive, but it must not create a second copy with the same ID
            // and steal the original's matches. Fetch only `id` so SwiftData
            // doesn't materialize the relationship graph just to deduplicate.
            var existingTournaments = FetchDescriptor<Tournament>()
            existingTournaments.propertiesToFetch = [\Tournament.id]
            existingTournaments.relationshipKeyPathsForPrefetching = []
            for existing in try context.fetch(existingTournaments) {
                guard tournamentsById[existing.id] == nil else { continue }
                tournamentsById[existing.id] = existing
                storedTournamentIDs.insert(existing.id)
            }
            // Duplicate IDs are legal in an edited backup file; keep the first
            // and reuse it for every linked match instead of inserting again.
            for snapshot in backup.tournaments {
                if tournamentsById[snapshot.id] != nil {
                    if storedTournamentIDs.contains(snapshot.id),
                       reportedReused.insert(snapshot.id).inserted {
                        summary.reusedTournaments += 1
                    }
                    continue
                }
                tournamentsById[snapshot.id] = snapshot.insert(into: context)
                summary.tournaments += 1
            }
            for snapshot in backup.playSessions {
                snapshot.insert(into: context)
                summary.playSessions += 1
            }
            for snapshot in backup.trainingSessions {
                snapshot.insert(into: context)
                summary.trainingSessions += 1
            }
            for snapshot in backup.gymSessions {
                snapshot.insert(into: context)
                summary.gymSessions += 1
            }
            for snapshot in backup.matches {
                snapshot.insert(into: context, tournament: snapshot.tournamentID.flatMap { tournamentsById[$0] })
                summary.matches += 1
            }
            for snapshot in backup.players {
                snapshot.insert(into: context)
                summary.players += 1
            }
            for snapshot in backup.walletEntries {
                snapshot.insert(into: context)
                summary.walletEntries += 1
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        // Only now, once the records are safely committed, do we overwrite the
        // profile. A failed save leaves both the store and the profile alone.
        if restoreProfile, let player = backup.player {
            applyProfile(player)
            summary.restoredProfile = true
        }
        return summary
    }

    /// Migration copies records created by the app itself, so it skips the
    /// untrusted-file sanitizer. Bounds are already enforced when data is saved.
    static func applyTrusted(
        _ bundle: BackupBundle,
        into context: ModelContext,
        restoreProfile: Bool = true
    ) throws -> ImportSummary {
        var validated = ValidatedBackup()
        validated.player = bundle.player
        validated.playSessions = bundle.playSessions
        validated.trainingSessions = bundle.trainingSessions
        validated.gymSessions = bundle.gymSessions
        validated.tournaments = bundle.tournaments
        validated.matches = bundle.matches
        validated.players = bundle.players
        validated.walletEntries = bundle.walletEntries
        return try apply(validated, into: context, restoreProfile: restoreProfile)
    }

    private static func applyProfile(_ player: PlayerProfileSnapshot) {
        PlayerProfile.name = player.name
        PlayerProfile.skillLevel = player.skill
        if let avatar = player.avatar { PlayerProfile.avatar = avatar }
        if let color = player.avatarColor { PlayerProfile.avatarColor = color }
        PlayerGoal.restore(kind: player.goal, target: player.goalTarget)
        if let appearance = player.appearance {
            PlayerProfile.setPersonalization(appearance, forKey: AppearancePreference.storageKey)
        }
        if let dashboardPeriod = player.dashboardPeriod {
            PlayerProfile.setPersonalization(dashboardPeriod, forKey: DashboardPeriod.storageKey)
        }
        if let timeFormat = player.timeFormat {
            PlayerProfile.setPersonalization(timeFormat, forKey: TimePreference.storageKey)
        }
        if let currency = player.currency {
            PlayerProfile.setPersonalization(currency, forKey: CurrencyPreference.storageKey)
        }
    }
}
