import Testing
import Foundation
import SwiftData
@testable import Smash

/// One in-memory schema for every backup and storage test.
private let testSchema = Schema([
    Player.self,
    PlaySession.self,
    TrainingSession.self,
    GymSession.self,
    Match.self,
    Tournament.self,
    WalletEntry.self,
])

private func makeTestContainer() throws -> ModelContainer {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    return try ModelContainer(for: testSchema, configurations: [config])
}

private func makeStoreContainer(at url: URL) throws -> ModelContainer {
    let config = ModelConfiguration(schema: testSchema, url: url, cloudKitDatabase: .none)
    return try ModelContainer(for: testSchema, configurations: [config])
}

@Suite("Backup export / import")
struct BackupTests {

    // MARK: Helpers

    // MARK: Plain round-trip

    @Test("Export then import preserves every record type")
    func roundTrip() throws {
        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        PlayerGoal.kind = .weekly
        PlayerGoal.target = 5

        let sourceMatches = try source.mainContext.fetch(FetchDescriptor<Match>())
        let sourcePlay = try source.mainContext.fetch(FetchDescriptor<PlaySession>())
        let sourceTraining = try source.mainContext.fetch(FetchDescriptor<TrainingSession>())
        let sourceGym = try source.mainContext.fetch(FetchDescriptor<GymSession>())
        let sourceTournaments = try source.mainContext.fetch(FetchDescriptor<Tournament>())
        source.mainContext.insert(WalletEntry(date: .now, amountMinor: 4_550, category: ExpenseCategory.coaching.rawValue, notes: "Weekly lesson"))
        source.mainContext.insert(WalletEntry(date: .now, amountMinor: 25_000, kind: .income, category: IncomeCategory.tournamentPrize.rawValue, notes: "Club Open win"))
        let sourceEntries = try source.mainContext.fetch(FetchDescriptor<WalletEntry>())

        let data = try Backup.exportData(context: source.mainContext)

        let destination = try makeTestContainer()
        let summary = try Backup.importData(data, into: destination.mainContext)

        #expect(summary.matches == sourceMatches.count)
        #expect(summary.playSessions == sourcePlay.count)
        #expect(summary.trainingSessions == sourceTraining.count)
        #expect(summary.gymSessions == sourceGym.count)
        #expect(summary.tournaments == sourceTournaments.count)
        #expect(summary.walletEntries == sourceEntries.count)

        // The goal rides along in the backup.
        #expect(PlayerGoal.kind == .weekly)
        #expect(PlayerGoal.target == 5)
        PlayerGoal.kind = .none

        let importedMatches = try destination.mainContext.fetch(FetchDescriptor<Match>())
        #expect(importedMatches.count == sourceMatches.count)
        let importedEntries = try destination.mainContext.fetch(FetchDescriptor<WalletEntry>())
        #expect(importedEntries.count == sourceEntries.count)
        let importedExpense = importedEntries.first { $0.kind == .expense }
        #expect(importedExpense?.category == ExpenseCategory.coaching.rawValue)
        #expect(importedExpense?.amountMinor == 4_550)

        let importedIncome = importedEntries.first { $0.kind == .income }
        #expect(importedIncome?.category == IncomeCategory.tournamentPrize.rawValue)
        #expect(importedIncome?.amountMinor == 25_000)

        let importedTournaments = try destination.mainContext.fetch(FetchDescriptor<Tournament>())
        #expect(importedTournaments.first { $0.name == "City Ladder League" }?.discipline == .doubles)
        #expect(importedTournaments.first { $0.name == "City Ladder League" }?.ageGroup == .u17)
        #expect(importedTournaments.first { $0.name == "City Ladder League" }?.tier == .district)
        #expect(importedTournaments.first { $0.name == "Club Open 2026" }?.tier == .national)
        #expect(importedTournaments.first { $0.name == "Friday Round Robin" }?.placement == .semiFinal)

        // Tournament ↔ match link survives the trip.
        let clubOpenMatch = importedMatches.first {
            $0.tournament?.name == "Club Open 2026" && $0.opponent == "Ravi"
        }
        #expect(clubOpenMatch != nil)
        #expect(clubOpenMatch?.opponentLevel == .intermediate)
        #expect(clubOpenMatch?.intensity == .hard)

        let importedTraining = try destination.mainContext.fetch(FetchDescriptor<TrainingSession>())
        let multiShuttle = importedTraining.first { $0.drillNames.contains("Multi-shuttle") }
        #expect(multiShuttle != nil)
        #expect(multiShuttle?.drillNames == ["Multi-shuttle", "Net kills"])
        #expect(multiShuttle?.drillSets == [6, 4])
        #expect(multiShuttle?.drillEntries.map(\.intensity) == [.hard, .moderate])

        let importedGym = try destination.mainContext.fetch(FetchDescriptor<GymSession>())
        #expect(importedGym.count == sourceGym.count)
        let benchDay = importedGym.first { $0.exerciseNames.contains("Bench press") }
        #expect(benchDay != nil)
        #expect(benchDay?.exerciseSets.count == benchDay?.exerciseNames.count)
        #expect(benchDay?.exerciseReps.count == benchDay?.exerciseNames.count)
        #expect(benchDay?.exerciseWeights.count == benchDay?.exerciseNames.count)
    }

    @Test("Gym exercises are bounded and parallel arrays padded on import")
    func sanitizesGymSession() throws {
        let session = GymSession(
            date: .now,
            durationMinutes: 45,
            focusAreas: (0..<60).map { "Focus \($0)" },
            exerciseNames: ["Bench press", "Back squat", "Leg press"],
            exerciseSets: [3],
            exerciseReps: [8, 12],
            exerciseWeights: [0, -10, 5_000]
        )
        var bundle = BackupBundle()
        bundle.gymSessions = [GymSessionSnapshot(session)]

        let validated = try Backup.prepare(try Backup.encode(bundle))
        let gym = try #require(validated.gymSessions.first)

        #expect(gym.exerciseNames == ["Bench press", "Back squat", "Leg press"])
        #expect(gym.exerciseSets == [3, 3, 3])
        #expect(gym.exerciseReps == [8, 12, 10])
        #expect(gym.exerciseWeights == [0, 0, 1_000])
        #expect(gym.focusAreas.count == 50)
    }

    // MARK: Encryption

    @Test("Encrypted round-trip returns the original bytes")
    func encryptedRoundTrip() throws {
        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        let plaintext = try Backup.exportData(context: source.mainContext)

        let encrypted = try BackupCrypto.encrypt(plaintext, password: "smash123")

        #expect(BackupCrypto.isEncrypted(encrypted))
        #expect(!BackupCrypto.isEncrypted(plaintext))

        let decrypted = try BackupCrypto.decrypt(encrypted, password: "smash123")
        #expect(decrypted == plaintext)
    }

    @Test("A large encrypted backup can be decrypted again")
    func largeEncryptedBackupRoundTrips() throws {
        let plaintext = Data(repeating: 7, count: 40 * 1024 * 1024)
        let encrypted = try BackupCrypto.encrypt(plaintext, password: "smash123")
        #expect(encrypted.count > BackupFormat.maxBackupBytes)
        #expect(encrypted.count <= BackupFormat.maxEncryptedBackupBytes)
        let decrypted = try BackupCrypto.decrypt(encrypted, password: "smash123")
        #expect(decrypted == plaintext)
    }

    @Test("Wrong password fails loudly, not silently")
    func wrongPasswordThrows() throws {
        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        let plaintext = try Backup.exportData(context: source.mainContext)

        let encrypted = try BackupCrypto.encrypt(plaintext, password: "correct-horse")

        #expect(throws: (any Error).self) {
            try BackupCrypto.decrypt(encrypted, password: "battery-staple")
        }
    }

    @Test("Empty password is rejected before encryption")
    func emptyPasswordRejected() throws {
        #expect(throws: (any Error).self) {
            try BackupCrypto.encrypt(Data("secret".utf8), password: "")
        }
    }

    @Test("Encrypted backup rejects an attacker-chosen work factor")
    func rejectsUnsupportedIterations() throws {
        let file: [String: Any] = [
            "smashEncryptedBackup": [
                "salt": Data(repeating: 1, count: 16).base64EncodedString(),
                "iterations": 1_000_000,
                "ciphertext": Data(repeating: 0, count: 28).base64EncodedString(),
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: file)
        #expect(throws: (any Error).self) {
            try BackupCrypto.decrypt(data, password: "smash123")
        }
    }

    // MARK: Import hardening

    private func bundleJSON(matches: [[String: Any]] = [], players: [[String: Any]] = []) throws -> Data {
        let root: [String: Any] = [
            "formatVersion": 1,
            "exportedAt": 0,
            "playSessions": [],
            "trainingSessions": [],
            "tournaments": [],
            "matches": matches,
            "players": players,
        ]
        return try JSONSerialization.data(withJSONObject: root)
    }

    private func matchJSON(games mine: [Int] = [21], _ theirs: [Int] = [10], date: Double = 0) -> [String: Any] {
        [
            "date": date,
            "opponent": "Ravi",
            "discipline": "singles",
            "pointSystem": "points21",
            "format": "bestOf3",
            "myGameScores": mine,
            "opponentGameScores": theirs,
        ]
    }

    @Test("Import bounds extreme dates and keeps future dates")
    func boundsImportedDates() throws {
        let future = Date.now.addingTimeInterval(60 * 60 * 24 * 30)
        let data = try bundleJSON(
            matches: [matchJSON(date: 1e300), matchJSON(date: future.timeIntervalSinceReferenceDate)],
            players: [["name": "Ravi", "addedAt": -1e300]]
        )
        let validated = try Backup.prepare(data)
        #expect(validated.matches.count == 2)
        #expect(validated.matches[0].date == BackupFormat.maxDate)
        #expect(abs(validated.matches[1].date.timeIntervalSince1970 - future.timeIntervalSince1970) < 1)
        #expect(validated.players[0].addedAt == BackupFormat.minDate)
    }

    @Test("Backups missing keys added later still import")
    func legacyBackupWithMissingKeys() throws {
        let root: [String: Any] = [
            "matches": [matchJSON()],
            "player": ["name": "Old profile", "skillLevel": "intermediate"],
        ]
        let data = try JSONSerialization.data(withJSONObject: root)
        let validated = try Backup.prepare(data)
        #expect(validated.matches.count == 1)
        #expect(validated.player?.name == "Old profile")
        #expect(validated.player?.goalKind == nil)
        #expect(validated.players.isEmpty)
        #expect(validated.tournaments.isEmpty)
    }

    @Test("Impossible imported scores are dropped, not recorded")
    func dropsImpossibleScores() throws {
        let data = try bundleJSON(matches: [matchJSON(games: [30, 21], [12, 18])])
        let validated = try Backup.prepare(data)
        #expect(validated.matches[0].myGameScores == [0, 21])
        #expect(validated.matches[0].opponentGameScores == [0, 18])
        #expect(validated.droppedGames == 1)
    }

    @Test("Import trims games a format never validates")
    func trimsExtraGames() throws {
        let data = try bundleJSON(matches: [matchJSON(games: [21, 10, 21, 50, 99], [10, 21, 15, 1, 1])])
        let validated = try Backup.prepare(data)
        #expect(validated.matches[0].myGameScores.count == 3)
        #expect(validated.matches[0].opponentGameScores.count == 3)
    }

    @Test("Import keeps a legacy continuous best-of-three result")
    func preservesLegacyContinuousFormat() throws {
        var match = matchJSON(games: [57, 20, 0], [41, 60, 0])
        match["pointSystem"] = "continuous"
        match["format"] = "bestOf3"
        let data = try bundleJSON(matches: [match])
        let validated = try Backup.prepare(data)
        let imported = validated.matches[0]
        #expect(imported.pointSystem == PointSystem.continuous.rawValue)
        #expect(imported.format == MatchFormat.bestOf3.rawValue)
        #expect(imported.myGameScores == [57, 20, 0])
        #expect(imported.opponentGameScores == [41, 60, 0])

        let before = MatchLogic.matchOutcome(
            myGameScores: [57, 20, 0],
            opponentGameScores: [41, 60, 0],
            format: .bestOf3
        )
        let after = MatchLogic.matchOutcome(
            myGameScores: imported.myGameScores,
            opponentGameScores: imported.opponentGameScores,
            format: MatchFormat(rawValue: imported.format)!
        )
        #expect(before == .loss)
        #expect(after == before)
    }

    @Test("Import falls back to any number of games for an unknown continuous format")
    func continuousWithUnknownFormatUsesAnyNumberOfGames() throws {
        var match = matchJSON(games: [57, 41], [50, 39])
        match["pointSystem"] = "continuous"
        match["format"] = "unknown"
        let data = try bundleJSON(matches: [match])
        let validated = try Backup.prepare(data)
        #expect(validated.matches[0].format == MatchFormat.singleGame.rawValue)
    }

    @Test("Import rejects an oversized record count before decoding models")
    func rejectsOversizedImport() throws {
        let matches = (0..<(BackupFormat.maxRecordsPerKind + 1)).map { _ in matchJSON() }
        let data = try bundleJSON(matches: matches)
        #expect(throws: (any Error).self) {
            try Backup.prepare(data)
        }
    }
}

@Suite("Storage switching", .serialized)
@MainActor
struct StorageSwitchingTests {
    @Test("A storage is filled once, then reused")
    func copiesOnlyOnce() throws {
        let key = SmashStore.migrationKey(for: .iCloud)
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        let destination = try makeTestContainer()

        #expect(try !SmashStore.hasRecords(in: destination.mainContext))
        #expect(try SmashStore.shouldCopy(into: destination.mainContext, mode: .iCloud, source: source.mainContext))

        let data = try Backup.exportData(context: source.mainContext)
        _ = try Backup.importData(data, into: destination.mainContext)
        SmashStore.markCopied(to: .iCloud)

        #expect(try SmashStore.hasRecords(in: destination.mainContext))
        #expect(try !SmashStore.shouldCopy(into: destination.mainContext, mode: .iCloud, source: source.mainContext))
    }

    @Test("Reimporting the same tournament reports it as already present")
    func reusedTournamentIsReported() throws {
        let source = try makeTestContainer()
        source.mainContext.insert(Tournament(name: "Club Open"))
        try source.mainContext.save()
        let data = try Backup.exportData(context: source.mainContext)

        let destination = try makeTestContainer()
        let first = try Backup.importData(data, into: destination.mainContext)
        #expect(first.tournaments == 1)

        let second = try Backup.importData(data, into: destination.mainContext)
        #expect(second.tournaments == 0)
        #expect(second.reusedTournaments == 1)
        #expect(!second.description.contains("No new records"))
        #expect(second.description.contains("already in Smash"))
    }

    @Test("A store that already has records is never filled again")
    func populatedStoreStaysSeparate() throws {
        let key = SmashStore.migrationKey(for: .iCloud)
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        let destination = try makeTestContainer()
        SampleData.seed(context: destination.mainContext)

        #expect(try SmashStore.hasRecords(in: destination.mainContext))
        #expect(try !SmashStore.shouldCopy(into: destination.mainContext, mode: .iCloud, source: source.mainContext))
    }

    @Test("A container is never copied into itself")
    func neverCopiesIntoItself() throws {
        let key = SmashStore.migrationKey(for: .local)
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let container = try makeTestContainer()
        SampleData.seed(context: container.mainContext)

        #expect(try !SmashStore.shouldCopy(
            into: container.mainContext,
            mode: .local,
            source: container.mainContext
        ))
    }

    @Test("Storage modes use separate store files")
    func storageFilesAreSeparate() {
        let local = SmashStore.storeURL(for: .local)
        let cloud = SmashStore.storeURL(for: .iCloud)
        #expect(local != cloud)
        #expect(local.lastPathComponent == "Smash-local.store")
        #expect(cloud.lastPathComponent == "Smash-cloud.store")
    }

    @Test("A container using the same file is never a copy destination")
    func sameFileIsNeverCopiedInto() throws {
        let key = SmashStore.migrationKey(for: .local)
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let shared = root.appendingPathComponent("shared.store")
        let source = try makeStoreContainer(at: shared)
        let destination = try makeStoreContainer(at: shared)

        #expect(try !SmashStore.shouldCopy(
            into: destination.mainContext,
            mode: .local,
            source: source.mainContext
        ))
    }

    @Test("Records stay in their own store until an explicit copy")
    func storesDoNotShareRecords() throws {
        let key = SmashStore.migrationKey(for: .iCloud)
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = try makeStoreContainer(at: root.appendingPathComponent("Smash-local.store"))
        let cloud = try makeStoreContainer(at: root.appendingPathComponent("Smash-cloud.store"))

        local.mainContext.insert(Player(name: "Local only"))
        try local.mainContext.save()

        #expect(try SmashStore.hasRecords(in: local.mainContext))
        #expect(try !SmashStore.hasRecords(in: cloud.mainContext))
        #expect(try SmashStore.shouldCopy(
            into: cloud.mainContext,
            mode: .iCloud,
            source: local.mainContext
        ))
    }

    @Test("Existing iCloud data blocks another copy")
    func cloudDataBlocksCopy() throws {
        let key = SmashStore.migrationKey(for: .iCloud)
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        let destination = try makeTestContainer()

        #expect(try !SmashStore.shouldCopy(
            into: destination.mainContext,
            mode: .iCloud,
            source: source.mainContext,
            cloudHasData: true
        ))
    }

    @Test("An iCloud restore never uploads from the local store")
    func iCloudRestoreNeverCopiesLocal() throws {
        let key = SmashStore.migrationKey(for: .iCloud)
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        let destination = try makeTestContainer()

        #expect(try !SmashStore.shouldCopy(
            into: destination.mainContext,
            mode: .iCloud,
            source: source.mainContext,
            cloudHasData: false,
            allowFirstCopy: false
        ))
    }

    @Test("Local mode reads only the local profile")
    func localProfileStaysLocal() {
        PlayerProfile.setStorageMode(.local)
        UserDefaults.standard.set("Local name", forKey: PlayerProfile.nameKey)
        defer { UserDefaults.standard.removeObject(forKey: PlayerProfile.nameKey) }

        #expect(PlayerProfile.name == "Local name")
    }

    @Test("Existing local profile edits get a timestamp before an iCloud switch")
    func localEditsGetStampBeforeCloudSwitch() {
        let key = PlayerProfile.nameKey
        let stampKey = key + ".syncedAt"
        let previousValue = UserDefaults.standard.object(forKey: key)
        let previousStamp = UserDefaults.standard.double(forKey: stampKey)
        defer {
            PlayerProfile.setStorageMode(.local)
            if let previousValue {
                UserDefaults.standard.set(previousValue, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
            UserDefaults.standard.set(previousStamp, forKey: stampKey)
        }

        PlayerProfile.setStorageMode(.local)
        UserDefaults.standard.removeObject(forKey: stampKey)
        UserDefaults.standard.set("Direct", forKey: key)

        PlayerProfile.setStorageMode(.iCloud)
        #expect(UserDefaults.standard.double(forKey: stampKey) > 0)
    }

    @Test("A local edit over an older stamp still wins the cloud switch")
    func localEditBeatsOlderCloudStamp() {
        let key = PlayerProfile.nameKey
        let stampKey = key + ".syncedAt"
        let previousValue = UserDefaults.standard.object(forKey: key)
        let previousStamp = UserDefaults.standard.double(forKey: stampKey)
        let previousBaseline = UserDefaults.standard.object(forKey: PlayerProfile.localBaselineKey)
        defer {
            PlayerProfile.setStorageMode(.local)
            if let previousValue {
                UserDefaults.standard.set(previousValue, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
            UserDefaults.standard.set(previousStamp, forKey: stampKey)
            if let previousBaseline {
                UserDefaults.standard.set(previousBaseline, forKey: PlayerProfile.localBaselineKey)
            } else {
                UserDefaults.standard.removeObject(forKey: PlayerProfile.localBaselineKey)
            }
        }

        let oldStamp = Date().timeIntervalSince1970 - 1_000
        UserDefaults.standard.set("Cloud copy", forKey: key)
        UserDefaults.standard.set(oldStamp, forKey: stampKey)

        PlayerProfile.setStorageMode(.iCloud)
        PlayerProfile.setStorageMode(.local)
        // @AppStorage writes UserDefaults directly without touching the stamp.
        UserDefaults.standard.set("Local edit", forKey: key)

        PlayerProfile.setStorageMode(.iCloud)
        #expect(UserDefaults.standard.double(forKey: stampKey) > oldStamp)
        #expect(PlayerProfile.name == "Local edit")
    }

    /// Personalization is written straight to UserDefaults by @AppStorage, so
    /// the mirror relies on the same baseline/stamp path as profile edits.
    private func assertMirroredPreference(key: String, value: String) {
        let stampKey = key + ".syncedAt"
        let previousValue = UserDefaults.standard.object(forKey: key)
        let previousStamp = UserDefaults.standard.double(forKey: stampKey)
        let previousBaseline = UserDefaults.standard.object(forKey: PlayerProfile.localBaselineKey)
        defer {
            PlayerProfile.setStorageMode(.local)
            if let previousValue {
                UserDefaults.standard.set(previousValue, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
            UserDefaults.standard.set(previousStamp, forKey: stampKey)
            if let previousBaseline {
                UserDefaults.standard.set(previousBaseline, forKey: PlayerProfile.localBaselineKey)
            } else {
                UserDefaults.standard.removeObject(forKey: PlayerProfile.localBaselineKey)
            }
        }

        // Start from a fresh-install baseline, then edit the value directly.
        UserDefaults.standard.removeObject(forKey: PlayerProfile.localBaselineKey)
        PlayerProfile.setStorageMode(.local)
        UserDefaults.standard.removeObject(forKey: stampKey)
        UserDefaults.standard.set(value, forKey: key)

        PlayerProfile.setStorageMode(.iCloud)
        #expect(UserDefaults.standard.double(forKey: stampKey) > 0, "\(key) was not mirrored")
    }

    @Test("Appearance follows the profile into iCloud")
    func appearanceMirrorsToCloud() {
        assertMirroredPreference(key: AppearancePreference.storageKey, value: "light")
    }

    @Test("Dashboard view follows the profile into iCloud")
    func dashboardPeriodMirrorsToCloud() {
        assertMirroredPreference(key: DashboardPeriod.storageKey, value: "monthly")
    }

    @Test("Time format follows the profile into iCloud")
    func timeFormatMirrorsToCloud() {
        assertMirroredPreference(key: TimePreference.storageKey, value: "twentyFourHour")
    }

    @Test("Currency follows the profile into iCloud")
    func currencyMirrorsToCloud() {
        assertMirroredPreference(key: CurrencyPreference.storageKey, value: "EUR")
    }

    @Test("A JSON backup carries personalization settings")
    func jsonBackupCarriesPersonalization() throws {
        let keys = [
            AppearancePreference.storageKey,
            DashboardPeriod.storageKey,
            TimePreference.storageKey,
            CurrencyPreference.storageKey,
        ]
        let values = ["light", "monthly", "twentyFourHour", "EUR"]
        var previous: [String: Any] = [:]
        for key in keys {
            if let value = UserDefaults.standard.object(forKey: key) { previous[key] = value }
        }
        defer {
            PlayerProfile.setStorageMode(.local)
            for key in keys {
                if let value = previous[key] {
                    UserDefaults.standard.set(value, forKey: key)
                } else {
                    UserDefaults.standard.removeObject(forKey: key)
                }
            }
        }

        PlayerProfile.setStorageMode(.local)
        for (key, value) in zip(keys, values) {
            UserDefaults.standard.set(value, forKey: key)
        }

        let source = try makeTestContainer()
        let bundle = try Backup.makeBundle(context: source.mainContext)
        #expect(bundle.player?.appearance == "light")
        #expect(bundle.player?.dashboardPeriod == "monthly")
        #expect(bundle.player?.timeFormat == "twentyFourHour")
        #expect(bundle.player?.currency == "EUR")

        let validated = try Backup.prepare(try Backup.encode(bundle))
        #expect(validated.player?.appearance == "light")
        #expect(validated.player?.dashboardPeriod == "monthly")
        #expect(validated.player?.timeFormat == "twentyFourHour")
        #expect(validated.player?.currency == "EUR")

        // Change the live settings, then import the backup over them.
        for (key, value) in zip(keys, ["dark", "weekly", "twelveHour", "USD"]) {
            UserDefaults.standard.set(value, forKey: key)
        }
        let destination = try makeTestContainer()
        let summary = try Backup.apply(validated, into: destination.mainContext)
        #expect(summary.restoredProfile)
        for (key, value) in zip(keys, values) {
            #expect(UserDefaults.standard.string(forKey: key) == value, "\(key) was not restored")
        }
    }

    @Test("Invalid personalization values in a backup are dropped")
    func invalidPersonalizationIsDropped() throws {
        let root: [String: Any] = [
            "player": [
                "name": "Ravi",
                "appearance": "neon",
                "dashboardPeriod": "yearly",
                "timeFormat": "metric",
                "currency": "XYZ",
            ],
        ]
        let validated = try Backup.prepare(try JSONSerialization.data(withJSONObject: root))
        #expect(validated.player?.appearance == nil)
        #expect(validated.player?.dashboardPeriod == nil)
        #expect(validated.player?.timeFormat == nil)
        #expect(validated.player?.currency == nil)
    }

    @Test("An older backup leaves current settings alone")
    func olderBackupKeepsSettings() throws {
        let key = AppearancePreference.storageKey
        let previous = UserDefaults.standard.object(forKey: key)
        defer {
            PlayerProfile.setStorageMode(.local)
            if let previous { UserDefaults.standard.set(previous, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        PlayerProfile.setStorageMode(.local)
        UserDefaults.standard.set("light", forKey: key)

        let context = try makeTestContainer()
        let legacy = try JSONSerialization.data(withJSONObject: ["matches": [] as [Any]])
        let validated = try Backup.prepare(legacy)
        #expect(validated.player == nil)
        try Backup.apply(validated, into: context.mainContext)
        #expect(UserDefaults.standard.string(forKey: key) == "light")
    }

    @Test("A fresh install defaults to local storage")
    func freshInstallDefaultsToLocal() {
        UserDefaults.standard.removeObject(forKey: SmashStore.syncModeKey)
        defer { UserDefaults.standard.removeObject(forKey: SmashStore.syncModeKey) }

        #expect(SmashStore.currentMode() == .local)

        UserDefaults.standard.set("not-a-mode", forKey: SmashStore.syncModeKey)
        #expect(SmashStore.currentMode() == .local)

        UserDefaults.standard.set(SyncMode.iCloud.rawValue, forKey: SmashStore.syncModeKey)
        #expect(SmashStore.currentMode() == .iCloud)
    }

    @Test("A saved iCloud mode falls back when CloudKit is unavailable")
    func savedICloudModeFallsBack() {
        let modeKey = SmashStore.syncModeKey
        let copiedKey = SmashStore.migrationKey(for: .local)
        let previousMode = UserDefaults.standard.string(forKey: modeKey)
        let previousCopied = UserDefaults.standard.object(forKey: copiedKey)
        UserDefaults.standard.set(SyncMode.iCloud.rawValue, forKey: modeKey)
        SmashStore.iCloudDataStatusOverride = .unavailable("offline")
        defer {
            SmashStore.iCloudDataStatusOverride = nil
            UserDefaults.standard.removeObject(forKey: SmashStore.cloudCacheFallbackKey)
            if let previousMode {
                UserDefaults.standard.set(previousMode, forKey: modeKey)
            } else {
                UserDefaults.standard.removeObject(forKey: modeKey)
            }
            if let previousCopied {
                UserDefaults.standard.set(previousCopied, forKey: copiedKey)
            } else {
                UserDefaults.standard.removeObject(forKey: copiedKey)
            }
        }

        let store = SmashStore(syncMode: .iCloud)
        #expect(store.syncMode == .local)
        #expect(store.iCloudUnavailable)
        #expect(UserDefaults.standard.string(forKey: modeKey) == SyncMode.local.rawValue)
    }

    @Test("A cloud fallback keeps the cached file visible after relaunch")
    func cloudFallbackSurvivesRelaunch() {
        UserDefaults.standard.set(true, forKey: SmashStore.cloudCacheFallbackKey)
        defer { UserDefaults.standard.removeObject(forKey: SmashStore.cloudCacheFallbackKey) }

        let store = SmashStore(syncMode: .local)
        #expect(store.syncMode == .local)
        #expect(store.iCloudUnavailable)
        #expect(store.container.configurations.first?.url == SmashStore.storeURL(for: .iCloud))
    }

    @Test("CloudKit failures are reported as unavailable, not as existing data")
    func cloudFailureIsNotExistingData() async {
        SmashStore.iCloudDataStatusOverride = .unavailable("offline")
        defer { SmashStore.iCloudDataStatusOverride = nil }

        let status = await SmashStore.cloudDataStatus()
        #expect(status == .unavailable("offline"))
    }

    @Test("A restore with real iCloud records is allowed")
    func restoreAllowsCloudRecords() {
        #expect(SmashStore.iCloudRestoreBlocker(hasRecords: true, currentMode: .local) == nil)
    }

    @Test("A marker-only iCloud store reports that nothing can be restored")
    func restoreBlocksEmptyCloudStore() {
        let message = SmashStore.iCloudRestoreBlocker(hasRecords: false, currentMode: .local)
        #expect(message?.contains("no records to restore") == true)
        #expect(message?.contains("On this device") == true)
    }

    @Test("Importing the same tournament twice reuses the existing one")
    func repeatedTournamentImportDoesNotDuplicate() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let tournament: [String: Any] = [
            "id": UUID().uuidString,
            "name": "Open",
            "type": "roundRobin",
            "startDate": 0,
        ]
        let data = try JSONSerialization.data(withJSONObject: [
            "formatVersion": 1,
            "exportedAt": 0,
            "player": NSNull(),
            "playSessions": [],
            "trainingSessions": [],
            "tournaments": [tournament],
            "matches": [],
            "players": [],
        ])
        let backup = try Backup.prepare(data)

        _ = try Backup.apply(backup, into: context)
        // Persist between imports: this is the "already on disk" state a
        // relaunch sees, not just uncommitted objects in one context.
        try context.save()
        _ = try Backup.apply(backup, into: context)

        #expect(try context.fetchCount(FetchDescriptor<Tournament>()) == 1)
    }

    @Test("Trusted migration keeps dates the app already saved")
    func trustedMigrationDoesNotClampDates() throws {
        let sourceContainer = try makeTestContainer()
        let source = sourceContainer.mainContext
        let future = Date().addingTimeInterval(60 * 60 * 24 * 30)
        let session = PlaySession()
        session.date = future
        session.durationMinutes = 60
        session.disciplineRaw = "singles"
        source.insert(session)
        let bundle = try Backup.makeBundle(context: source)

        let destinationContainer = try makeTestContainer()
        let destination = destinationContainer.mainContext
        _ = try Backup.applyTrusted(bundle, into: destination)

        let saved = try destination.fetch(FetchDescriptor<PlaySession>())
        #expect(saved.count == 1)
        #expect(saved[0].date == future)
    }

    @Test("An iCloud restore copies records without overwriting the cloud profile")
    func trustedRecordCopyCanSkipProfile() throws {
        PlayerProfile.setStorageMode(.local)
        let previousName = PlayerProfile.name
        let previousTarget = PlayerGoal.target
        defer {
            PlayerProfile.name = previousName
            PlayerGoal.target = previousTarget
        }

        UserDefaults.standard.set("Cloud name", forKey: PlayerProfile.nameKey)
        var bundle = BackupBundle()
        bundle.player = PlayerProfileSnapshot(
            name: "Local name",
            skillLevel: nil,
            avatar: nil,
            avatarColor: nil,
            goalKind: .none,
            goalTarget: 7
        )
        let destination = try makeTestContainer()
        _ = try Backup.applyTrusted(bundle, into: destination.mainContext, restoreProfile: false)

        #expect(PlayerProfile.name == "Cloud name")
        #expect(PlayerGoal.target == previousTarget)
    }

    @Test("A restored weekly goal stays inside the weekly range")
    func restoredWeeklyGoalIsBounded() {
        let previousKind = PlayerGoal.kind
        let previousTarget = PlayerGoal.target
        defer {
            PlayerGoal.kind = previousKind
            PlayerGoal.target = previousTarget
        }

        PlayerGoal.restore(kind: .weekly, target: 60)
        #expect(PlayerGoal.target == 14)
    }

    @Test("A goal target is kept even when the goal is off")
    func goalTargetSurvivesWhenGoalIsOff() throws {
        let previousKind = PlayerGoal.kind
        let previousTarget = PlayerGoal.target
        defer {
            PlayerGoal.kind = previousKind
            PlayerGoal.target = previousTarget
        }
        PlayerGoal.kind = .none
        PlayerGoal.target = 9

        var bundle = BackupBundle()
        bundle.player = PlayerProfileSnapshot(
            name: "Cisco",
            skillLevel: nil,
            avatar: nil,
            avatarColor: nil,
            goalKind: .none,
            goalTarget: 7
        )

        let destination = try makeTestContainer()
        _ = try Backup.applyTrusted(bundle, into: destination.mainContext)
        #expect(PlayerGoal.target == 7)
    }
}

@Suite("Reinstall backup restore", .serialized)
@MainActor
struct ReinstallRestoreTests {
    private let preferenceKeys = [
        PlayerProfile.nameKey,
        PlayerProfile.skillKey,
        PlayerProfile.avatarKey,
        PlayerProfile.avatarColorKey,
        PlayerGoal.kindKey,
        PlayerGoal.targetKey,
        SmashStore.syncModeKey,
    ]

    private func resetPreferences() {
        for key in preferenceKeys {
            UserDefaults.standard.removeObject(forKey: key)
            UserDefaults.standard.removeObject(forKey: key + ".syncedAt")
        }
        for mode in SyncMode.allCases {
            UserDefaults.standard.removeObject(forKey: SmashStore.migrationKey(for: mode))
        }
    }

    @Test("A backup made in local storage restores into a fresh install")
    func localBackupRestoresFreshInstall() throws {
        resetPreferences()
        defer { resetPreferences() }

        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        PlayerProfile.name = "Cisco"
        PlayerProfile.skillLevel = .advanced
        PlayerGoal.kind = .weekly
        PlayerGoal.target = 5
        let data = try Backup.exportData(context: source.mainContext)

        let expectedPlay = try source.mainContext.fetchCount(FetchDescriptor<PlaySession>())
        let expectedTraining = try source.mainContext.fetchCount(FetchDescriptor<TrainingSession>())
        let expectedMatches = try source.mainContext.fetchCount(FetchDescriptor<Match>())
        let expectedTournaments = try source.mainContext.fetchCount(FetchDescriptor<Tournament>())
        let expectedPlayers = try source.mainContext.fetchCount(FetchDescriptor<Player>())

        // Deleting the app wipes UserDefaults and the local store.
        resetPreferences()
        let fresh = try makeTestContainer()
        #expect(try !SmashStore.hasRecords(in: fresh.mainContext))
        #expect(SmashStore.currentMode() == .local)

        let summary = try Backup.importData(data, into: fresh.mainContext)

        #expect(summary.playSessions == expectedPlay)
        #expect(summary.trainingSessions == expectedTraining)
        #expect(summary.matches == expectedMatches)
        #expect(summary.tournaments == expectedTournaments)
        #expect(summary.players == expectedPlayers)

        #expect(try fresh.mainContext.fetchCount(FetchDescriptor<PlaySession>()) == expectedPlay)
        #expect(try fresh.mainContext.fetchCount(FetchDescriptor<TrainingSession>()) == expectedTraining)
        #expect(try fresh.mainContext.fetchCount(FetchDescriptor<Match>()) == expectedMatches)
        #expect(try fresh.mainContext.fetchCount(FetchDescriptor<Tournament>()) == expectedTournaments)
        #expect(try fresh.mainContext.fetchCount(FetchDescriptor<Player>()) == expectedPlayers)

        #expect(UserDefaults.standard.string(forKey: PlayerProfile.nameKey) == "Cisco")
        #expect(UserDefaults.standard.string(forKey: PlayerProfile.skillKey) == SkillLevel.advanced.rawValue)
        #expect(UserDefaults.standard.string(forKey: PlayerGoal.kindKey) == GoalKind.weekly.rawValue)
        #expect(UserDefaults.standard.integer(forKey: PlayerGoal.targetKey) == 5)
    }

    @Test("A backup made in iCloud storage restores into a fresh install")
    func iCloudBackupRestoresFreshInstall() throws {
        resetPreferences()
        defer { resetPreferences() }

        UserDefaults.standard.set(SyncMode.iCloud.rawValue, forKey: SmashStore.syncModeKey)
        let source = try makeTestContainer()
        SampleData.seed(context: source.mainContext)
        PlayerProfile.name = "Cloud Cisco"
        PlayerGoal.kind = .monthly
        PlayerGoal.target = 8
        let data = try Backup.exportData(context: source.mainContext)

        let expectedMatches = try source.mainContext.fetchCount(FetchDescriptor<Match>())
        let expectedPlay = try source.mainContext.fetchCount(FetchDescriptor<PlaySession>())

        // Deleting the app clears the saved mode, so the reinstall starts local.
        resetPreferences()
        let fresh = try makeTestContainer()
        #expect(SmashStore.currentMode() == .local)

        _ = try Backup.importData(data, into: fresh.mainContext)

        #expect(try fresh.mainContext.fetchCount(FetchDescriptor<Match>()) == expectedMatches)
        #expect(try fresh.mainContext.fetchCount(FetchDescriptor<PlaySession>()) == expectedPlay)
        #expect(UserDefaults.standard.string(forKey: PlayerProfile.nameKey) == "Cloud Cisco")
        #expect(UserDefaults.standard.string(forKey: PlayerGoal.kindKey) == GoalKind.monthly.rawValue)
        #expect(UserDefaults.standard.integer(forKey: PlayerGoal.targetKey) == 8)
    }
}

@Suite("Wallet backup")
struct WalletBackupTests {
    @Test("Old backups without wallet entries still import")
    func oldBackupWithoutExpenses() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "formatVersion": 1,
            "playSessions": [],
            "trainingSessions": [],
            "tournaments": [],
            "matches": [],
            "players": []
        ])
        let validated = try Backup.prepare(data)
        #expect(validated.walletEntries.isEmpty)
    }

    @Test("Wallet fields are sanitized on import")
    func sanitizesExpense() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "formatVersion": 1,
            "expenses": [[
                "date": 0,
                "amountMinor": -5,
                "category": "  Custom grips  ",
                "notes": "ok"
            ]]
        ])
        let validated = try Backup.prepare(data)
        #expect(validated.walletEntries.count == 1)
        #expect(validated.walletEntries[0].amountMinor == 0)
        #expect(validated.walletEntries[0].kind == MoneyKind.expense.rawValue)
        #expect(validated.walletEntries[0].category == "Custom grips")
    }

    @Test("Income kind and category survive a backup")
    func incomeKindRoundTrip() throws {
        let source = try makeTestContainer()
        source.mainContext.insert(WalletEntry(
            date: .now,
            amountMinor: 50_000,
            kind: .income,
            category: IncomeCategory.sponsorship.rawValue
        ))
        let data = try Backup.exportData(context: source.mainContext)
        let validated = try Backup.prepare(data)
        #expect(validated.walletEntries.first?.kind == MoneyKind.income.rawValue)
        #expect(validated.walletEntries.first?.category == IncomeCategory.sponsorship.rawValue)

        let destination = try makeTestContainer()
        _ = try Backup.importData(data, into: destination.mainContext)
        let imported = try destination.mainContext.fetch(FetchDescriptor<WalletEntry>()).first
        #expect(imported?.kind == .income)
        #expect(imported?.category == IncomeCategory.sponsorship.rawValue)
    }

    @Test("An invalid money kind falls back to expense")
    func invalidKindFallsBack() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "formatVersion": 1,
            "expenses": [[
                "date": 0,
                "amountMinor": 1_000,
                "kind": "bonus",
                "category": "Coaching"
            ]]
        ])
        let validated = try Backup.prepare(data)
        #expect(validated.walletEntries[0].kind == MoneyKind.expense.rawValue)
    }

    @Test("Wallet money stays exact in Decimal and minor units")
    func expenseMoneyIsExact() {
        let entry = WalletEntry(amountMinor: 10)
        #expect(entry.amount == Decimal(string: "0.10"))
        #expect(WalletEntry.minorUnits(from: Decimal(string: "45.505")!) == 4_551)
        #expect(WalletEntry.minorUnits(from: Decimal(string: "0.1")! + Decimal(string: "0.2")!) == 30)
    }

    @Test("Wallet backups export integer minor units")
    func exportsMinorUnits() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        context.insert(WalletEntry(
            date: Date(timeIntervalSince1970: 0),
            amountMinor: 4_550,
            category: ExpenseCategory.coaching.rawValue
        ))
        let data = try Backup.exportData(context: context)

        let object = try JSONSerialization.jsonObject(with: data)
        let root = try #require(object as? [String: Any])
        let entries = try #require(root["walletEntries"] as? [[String: Any]])
        #expect(entries[0]["amountMinor"] as? Int == 4_550)
        #expect(entries[0]["amount"] == nil)
        #expect(root["expenses"] == nil)
    }

    @Test("Legacy decimal expense amounts still import")
    func importsLegacyDecimalAmount() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "formatVersion": 1,
            "expenses": [[
                "date": 0,
                "amount": 45.505,
                "category": "Coaching"
            ]]
        ])
        let validated = try Backup.prepare(data)
        #expect(validated.walletEntries[0].amountMinor == 4_551)
    }

    @Test("Minor units win when a backup contains both amount keys")
    func minorUnitsTakePrecedence() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "formatVersion": 1,
            "expenses": [[
                "date": 0,
                "amountMinor": 1_234,
                "amount": 99.99,
                "category": "Coaching"
            ]]
        ])
        let validated = try Backup.prepare(data)
        #expect(validated.walletEntries[0].amountMinor == 1_234)
    }
}

@Suite("Legacy store migration")
@MainActor
struct LegacyStoreMigrationTests {
    @Test("Copies the store and both sidecars")
    func copiesAllFiles() throws {
        let files = FileManager.default
        let dir = files.temporaryDirectory.appendingPathComponent("SmashMigration-\(UUID())")
        try files.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: dir) }
        let legacy = dir.appendingPathComponent("default.store")
        let target = dir.appendingPathComponent("Smash-local.store")
        for suffix in ["", "-wal", "-shm"] {
            try Data("data\(suffix)".utf8).write(to: URL(fileURLWithPath: legacy.path + suffix))
        }

        SmashStore.copyLegacyStore(from: legacy, to: target, using: files)

        for suffix in ["", "-wal", "-shm"] {
            #expect(files.fileExists(atPath: target.path + suffix))
        }
    }

    @Test("A failed sidecar copy leaves no partial store")
    func cleansUpPartialCopy() throws {
        let files = FileManager.default
        let dir = files.temporaryDirectory.appendingPathComponent("SmashMigration-\(UUID())")
        try files.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: dir) }
        let legacy = dir.appendingPathComponent("default.store")
        let target = dir.appendingPathComponent("Smash-local.store")
        for suffix in ["", "-wal", "-shm"] {
            try Data("data\(suffix)".utf8).write(to: URL(fileURLWithPath: legacy.path + suffix))
        }
        try Data("old".utf8).write(to: URL(fileURLWithPath: target.path + "-wal"))

        SmashStore.copyLegacyStore(from: legacy, to: target, using: files)

        #expect(files.fileExists(atPath: target.path) == false)
        #expect(try Data(contentsOf: URL(fileURLWithPath: target.path + "-wal")) == Data("old".utf8))
    }
}
