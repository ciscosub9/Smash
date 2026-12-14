import Foundation
import CloudKit
import Observation
import SwiftData
import os

/// Where Smash stores its data.
enum SyncMode: String, CaseIterable {
    case local
    case iCloud
    var label: String {
        switch self {
        case .local: "On this device"
        case .iCloud: "iCloud"
        }
    }
}

enum CloudDataStatus: Equatable {
    case missing
    case exists
    case unavailable(String)
}

/// Owns the app's `ModelContainer` and migrates data when the user switches
/// between local and iCloud storage in Settings.
@MainActor
@Observable
final class SmashStore {
    private(set) var container: ModelContainer
    private(set) var syncMode: SyncMode
    /// Set when iCloud was requested but could not be set up
    /// (missing entitlement, no iCloud account, …). The previous store stays active.
    private(set) var iCloudUnavailable = false
    /// Set when a store could not be opened. The app keeps running on an
    /// in-memory container so the UI doesn't crash; changes won't survive a
    /// relaunch until the underlying problem (disk, migration, …) is fixed.
    private(set) var storeError: String?
    /// Message shown after a storage switch, including when nothing was copied.
    private(set) var lastStorageMessage: String?
    /// True while iCloud is still filling its local cache. Scheduled widget
    /// snapshots wait so an empty cache doesn't become the displayed result.
    private(set) var cloudSyncPending = false

    private static let schema = Schema([
        PlaySession.self,
        TrainingSession.self,
        GymSession.self,
        Match.self,
        Tournament.self,
        Player.self,
        WalletEntry.self,
    ])

    init(syncMode: SyncMode = .local) {
        // v1.0 opened both storage modes against the same default.store. Move
        // that file before any container is created so an upgrade keeps the
        // library the user can currently see.
        Self.migrateLegacyStoreIfNeeded()
        // A previous launch fell back from iCloud. Keep reading that cached
        // file with sync off; the on-device store may be completely empty.
        let usingCloudCache = syncMode == .local
            && UserDefaults.standard.bool(forKey: Self.cloudCacheFallbackKey)
        let unavailableMessage = "iCloud isn't available right now. Smash is using on-device storage."
        let result = usingCloudCache
            ? Self.localFallback(from: .iCloud, message: unavailableMessage)
            : Self.makeContainer(for: syncMode)
        let cloudFailed = syncMode == .iCloud && !result.cloudActive
        let actualMode: SyncMode = cloudFailed ? .local : syncMode

        self.container = result.container
        self.syncMode = actualMode
        self.iCloudUnavailable = cloudFailed || usingCloudCache
        self.storeError = result.errorMessage
        self.cloudSyncPending = actualMode == .iCloud
        WidgetSnapshotRefresher.isSyncing = self.cloudSyncPending

        // If iCloud was requested but unavailable, report the store actually
        // in use. Otherwise the next switch would copy local data into local.
        if actualMode != syncMode {
            UserDefaults.standard.set(actualMode.rawValue, forKey: Self.syncModeKey)
        }
        if cloudFailed {
            UserDefaults.standard.set(true, forKey: Self.cloudCacheFallbackKey)
        }
        // The device's first store is already initialized. Mark it so a later
        // switch back can't refill it after the user deleted records there.
        // A fallback from iCloud still reads the cloud file, so that local
        // store has not been initialized yet.
        if actualMode == .local, result.storeURL == Self.storeURL(for: .local) {
            Self.markCopied(to: .local)
        }
        PlayerProfile.setStorageMode(actualMode)
    }

    /// Activates the requested store. A store is filled from the current one
    /// only the first time it is used; after that each store keeps its own
    /// records. That stops every switch from appending another full copy.
    /// `refreshProfile` is set only by the explicit "Restore from iCloud"
    /// action. A normal storage switch keeps the current profile instead.
    @discardableResult
    func migrate(
        to mode: SyncMode,
        from sourceContext: ModelContext,
        refreshProfile: Bool = false
    ) async throws -> ImportSummary? {
        guard mode != syncMode else {
            lastStorageMessage = "Already using \(mode.label)."
            return nil
        }

        let result = Self.makeContainer(for: mode)
        if mode == .iCloud && !result.cloudActive {
            // Don't leave the user on an empty/broken iCloud store.
            iCloudUnavailable = true
            storeError = result.errorMessage
            lastStorageMessage = "iCloud isn't available right now. Your data stayed on \(syncMode.label)."
            return nil
        }
        if mode == .local, let message = result.errorMessage {
            // Only an in-memory fallback can set an error here. Copying into it
            // would report success while losing every record on relaunch.
            storeError = message
            throw Backup.Failure(message: "Smash couldn't open storage on this device. Your data stayed on \(syncMode.label).")
        }

        let cloudStatus: CloudDataStatus = mode == .iCloud ? await Self.cloudDataStatus() : .missing
        if case .unavailable(let message) = cloudStatus {
            iCloudUnavailable = true
            storeError = message
            lastStorageMessage = "iCloud isn't available right now. Your data stayed on \(syncMode.label)."
            return nil
        }
        var cloudHasData = cloudStatus == .exists
        if refreshProfile, mode == .iCloud {
            // A CloudKit marker can outlive the records it guarded. Checking
            // only the marker used to switch to an empty iCloud store after
            // uninstall, leaving just the key-value profile behind.
            let hasRecords: Bool
            do {
                hasRecords = try await Self.cloudHasRecords()
            } catch {
                iCloudUnavailable = true
                storeError = "iCloud couldn't be reached right now. Your data stayed on \(syncMode.label)."
                lastStorageMessage = storeError
                return nil
            }
            if let blocker = Self.iCloudRestoreBlocker(hasRecords: hasRecords, currentMode: syncMode) {
                throw Backup.Failure(message: blocker)
            }
            cloudHasData = true
        }

        // Claim before copying. A create-only marker means two devices that
        // both see an empty store can't both fill it.
        var claimedMarker = false
        if mode == .iCloud {
            switch await Self.claimICloudInitialized() {
            case .claimed:
                claimedMarker = true
            case .exists:
                // A marker can exist before the winning device has written any
                // records. Only skip this device's copy when records are there.
                do {
                    cloudHasData = try await Self.cloudHasRecords()
                } catch {
                    iCloudUnavailable = true
                    storeError = "iCloud couldn't be reached right now. Your data stayed on \(syncMode.label)."
                    lastStorageMessage = storeError
                    return nil
                }
            case .failed:
                iCloudUnavailable = true
                storeError = "iCloud couldn't be set up right now. Your data stayed on \(syncMode.label)."
                lastStorageMessage = storeError
                return nil
            }
        }

        let destinationContext = ModelContext(result.container)
        let shouldCopy: Bool
        do {
            shouldCopy = try Self.shouldCopy(
                into: destinationContext,
                mode: mode,
                source: sourceContext,
                cloudHasData: cloudHasData,
                // An iCloud restore never uploads local records, even if a legacy
                // account has no marker yet.
                allowFirstCopy: !refreshProfile
            )
        } catch {
            if claimedMarker { await Self.releaseICloudInitialized() }
            throw Backup.Failure(message: "Smash couldn't check \(mode.label) storage. Your data stayed on \(syncMode.label).")
        }
        guard shouldCopy else {
            Self.markCopied(to: mode)
            activate(result, mode: mode, refreshProfile: refreshProfile)
            if refreshProfile {
                lastStorageMessage = "Connected to iCloud. Nothing was copied from this device."
            } else if mode == .iCloud && cloudHasData {
                do {
                    lastStorageMessage = try Self.hasRecords(in: destinationContext)
                        ? "Restored your data from iCloud."
                        : "Connected to iCloud. Your records are still syncing."
                } catch {
                    lastStorageMessage = "Connected to iCloud. Smash couldn't check your records yet."
                }
            } else {
                lastStorageMessage = "Switched to \(mode.label). This storage already had your data, so nothing was copied."
            }
            if mode == .iCloud { await settleCloudSyncForWidget() }
            return nil
        }

        // These records were created by the app itself, so migration skips the
        // untrusted-file sanitizer and copies them as they are.
        let bundle = try Backup.makeBundle(context: sourceContext)
        // Keep the profile in its current store until the records commit. The
        // iCloud observer can pull cloud values into UserDefaults the moment
        // the mode changes, and a failed copy must not leave those behind.
        let summary: ImportSummary
        do {
            // An iCloud restore must not write the local profile snapshot into
            // the cloud. Records only; the cloud profile is pulled afterwards.
            summary = try Backup.applyTrusted(
                bundle,
                into: destinationContext,
                restoreProfile: !refreshProfile
            )
        } catch {
            if claimedMarker { await Self.releaseICloudInitialized() }
            throw error
        }

        Self.markCopied(to: mode)
        activate(result, mode: mode, refreshProfile: refreshProfile)
        lastStorageMessage = "Moved to \(mode.label). \(summary.description)"
        if mode == .iCloud { await settleCloudSyncForWidget() }
        return summary
    }

    private func activate(_ result: ContainerResult, mode: SyncMode, refreshProfile: Bool = false) {
        container = result.container
        syncMode = mode
        iCloudUnavailable = false
        storeError = result.errorMessage
        UserDefaults.standard.set(mode.rawValue, forKey: Self.syncModeKey)
        UserDefaults.standard.removeObject(forKey: Self.cloudCacheFallbackKey)
        PlayerProfile.setStorageMode(mode, refreshFromCloud: refreshProfile)
        if mode == .iCloud {
            cloudSyncPending = true
            WidgetSnapshotRefresher.isSyncing = true
        } else {
            cloudSyncPending = false
            WidgetSnapshotRefresher.isSyncing = false
            WidgetSnapshotRefresher.refresh(context: container.mainContext)
        }
    }

    /// A saved iCloud mode isn't proof that sync works. Check CloudKit at
    /// launch and drop back to local when the account or container is unusable.
    func verifyCloudAvailability() async {
        guard syncMode == .iCloud else { return }
        let status = await Self.cloudDataStatus()
        guard case .unavailable(let message) = status else {
            iCloudUnavailable = false
            storeError = nil
            if cloudSyncPending { await settleCloudSyncForWidget() }
            return
        }
        // A network error is not a missing account. Keep the iCloud container
        // so edits keep syncing when the network returns.
        guard Self.shouldFallbackFromCloud(status: status, accountAvailable: Self.cloudAccountAvailable) else {
            iCloudUnavailable = true
            storeError = message
            lastStorageMessage = message
            return
        }
        // Keep the cached iCloud file visible with sync off when the account
        // itself is gone; the on-device store is empty.
        let result = Self.localFallback(from: .iCloud, message: message)
        container = result.container
        syncMode = .local
        iCloudUnavailable = true
        storeError = result.errorMessage ?? message
        lastStorageMessage = message
        UserDefaults.standard.set(SyncMode.local.rawValue, forKey: Self.syncModeKey)
        UserDefaults.standard.set(true, forKey: Self.cloudCacheFallbackKey)
        PlayerProfile.setStorageMode(.local)
        cloudSyncPending = false
        WidgetSnapshotRefresher.isSyncing = false
        WidgetSnapshotRefresher.refresh(context: container.mainContext)
    }

    /// CloudKit can keep filling the local cache after the container opens.
    /// Wait for the first remote change, or a short grace period, before the
    /// widget snapshots a store that may still be empty.
    private func settleCloudSyncForWidget() async {
        guard syncMode == .iCloud else { return }
        cloudSyncPending = true
        WidgetSnapshotRefresher.isSyncing = true
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                for await _ in NotificationCenter.default.notifications(
                    named: Notification.Name("NSPersistentStoreRemoteChangeNotification")
                ) { break }
            }
            group.addTask {
                do { try await Task.sleep(for: .seconds(2)) } catch {}
            }
            await group.next()
            group.cancelAll()
        }
        guard syncMode == .iCloud else { return }
        cloudSyncPending = false
        WidgetSnapshotRefresher.isSyncing = false
        WidgetSnapshotRefresher.refresh(context: container.mainContext)
    }

    // MARK: - Container construction

    static let syncModeKey = "SmashSyncMode"
    /// Set when a launch had to open the iCloud cache with sync off, so the
    /// next launch keeps showing those records instead of an empty local store.
    static let cloudCacheFallbackKey = "SmashCloudCacheFallback"
    private static let cloudContainerID = "iCloud.com.smashapp.smash"

    static func currentMode() -> SyncMode {
        SyncMode(rawValue: UserDefaults.standard.string(forKey: syncModeKey) ?? "") ?? .local
    }

    /// Each mode owns a different file. `cloudKitDatabase` only chooses the
    /// sync backend; without distinct URLs both modes open the same store and
    /// on-device records can leak into the iCloud-backed container.
    static func storeURL(for mode: SyncMode) -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let name = mode == .local ? "Smash-local.store" : "Smash-cloud.store"
        return support.appendingPathComponent(name)
    }

    private static func storeFiles(at url: URL) -> [URL] {
        let path = url.path
        return [url, URL(fileURLWithPath: path + "-wal"), URL(fileURLWithPath: path + "-shm")]
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The first release used `default.store` for both modes. Copy it into the
    /// file belonging to the mode in use so existing users keep their records.
    /// A copy, not a move, leaves the original intact if any sidecar fails.
    static func migrateLegacyStoreIfNeeded() {
        let files = FileManager.default
        let support = storeURL(for: .local).deletingLastPathComponent()
        try? files.createDirectory(at: support, withIntermediateDirectories: true)
        copyLegacyStore(
            from: support.appendingPathComponent("default.store"),
            to: storeURL(for: currentMode()),
            using: files
        )
    }

    /// Copies the whole legacy store, including its sidecars. A failed copy
    /// removes every file it created so no half-written store can be opened.
    static func copyLegacyStore(from legacy: URL, to target: URL, using files: FileManager = .default) {
        guard files.fileExists(atPath: legacy.path),
              !files.fileExists(atPath: target.path) else { return }
        var created: [URL] = []
        do {
            for source in storeFiles(at: legacy) {
                let suffix = String(source.path.dropFirst(legacy.path.count))
                let destination = URL(fileURLWithPath: target.path + suffix)
                try files.copyItem(at: source, to: destination)
                created.append(destination)
            }
        } catch {
            for url in created { try? files.removeItem(at: url) }
        }
    }

    /// A destination is copied into once. After that it owns its records, even
    /// if they are deleted later, so switching back can't re-append the source.
    static func shouldCopy(
        into destination: ModelContext,
        mode: SyncMode,
        source: ModelContext,
        cloudHasData: Bool = false,
        allowFirstCopy: Bool = true
    ) throws -> Bool {
        guard allowFirstCopy else { return false }
        guard destination.container !== source.container else { return false }
        // Two containers can share one file when a CloudKit mode is added to
        // a local store. That is not a migration destination at all. In-memory
        // stores are isolated by container identity instead.
        if let destinationConfig = destination.container.configurations.first,
           let sourceConfig = source.container.configurations.first,
           !destinationConfig.isStoredInMemoryOnly, !sourceConfig.isStoredInMemoryOnly,
           destinationConfig.url == sourceConfig.url { return false }
        guard !UserDefaults.standard.bool(forKey: migrationKey(for: mode)) else { return false }
        if mode == .iCloud && cloudHasData { return false }
        // An unreadable store must never be written into or reported as full.
        return try !hasRecords(in: destination)
    }

    /// Test seam. Production always checks the real account and marker.
    nonisolated(unsafe) static var iCloudDataStatusOverride: CloudDataStatus?
    /// Test seam. Production reads the real iCloud token.
    nonisolated(unsafe) static var cloudAccountOverride: Bool?

    private static var cloudAccountAvailable: Bool {
        cloudAccountOverride ?? (FileManager.default.ubiquityIdentityToken != nil)
    }

    /// Only a missing account justifies leaving the iCloud container. A
    /// network error must not silently switch the user to unsynced storage.
    static func shouldFallbackFromCloud(status: CloudDataStatus, accountAvailable: Bool) -> Bool {
        if case .unavailable = status { return !accountAvailable }
        return false
    }

    private static let cloudContainer = CKContainer(identifier: "iCloud.com.smashapp.smash")
    private nonisolated static let cloudMarkerID = CKRecord.ID(recordName: "SmashStoreInitialized")

    /// A marker in CloudKit survives app deletion, unlike UserDefaults. If it
    /// exists, iCloud already owns data and must never be filled from local.
    static func cloudDataStatus() async -> CloudDataStatus {
        if let override = iCloudDataStatusOverride { return override }

        let account = await withCheckedContinuation { continuation in
            cloudContainer.accountStatus { status, _ in continuation.resume(returning: status) }
        }
        guard account == .available else {
            return .unavailable("iCloud isn't available for Smash right now.")
        }

        do {
            if try await fetchCloudMarker() != nil { return .exists }
            // Older iCloud stores can hold records but have no marker. Check
            // the records themselves so a switch never appends local data to
            // a cloud store that already has results.
            if try await cloudHasRecords() { return .exists }
            return .missing
        } catch {
            // Never guess "has data" from a network failure: that used to
            // silently block the first copy and mark it as done.
            return .unavailable("iCloud couldn't be reached right now.")
        }
    }

    private static let cloudRecordTypes = [
        "PlaySession", "TrainingSession", "GymSession", "Match", "Tournament", "Player", "WalletEntry",
    ]

    static func cloudHasRecords() async throws -> Bool {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for recordType in cloudRecordTypes {
                group.addTask { try await hasCloudRecord(ofType: recordType) }
            }
            for try await found in group where found {
                group.cancelAll()
                return true
            }
            return false
        }
    }

    private static func hasCloudRecord(ofType recordType: String) async throws -> Bool {
        let query = CKQuery(recordType: recordType, predicate: NSPredicate(value: true))
        do {
            return try await withCheckedThrowingContinuation { continuation in
                cloudContainer.privateCloudDatabase.fetch(
                    withQuery: query,
                    inZoneWith: nil,
                    desiredKeys: nil,
                    resultsLimit: 1
                ) { result in
                    switch result {
                    case .success(let output):
                        continuation.resume(returning: !output.matchResults.isEmpty)
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    }
                }
            }
        } catch let error as CKError where error.code == .unknownItem {
            // That record type hasn't been created in this account yet.
            return false
        }
    }

    private static func fetchCloudMarker() async throws -> CKRecord? {
        try await withCheckedThrowingContinuation { continuation in
            cloudContainer.privateCloudDatabase.fetch(withRecordIDs: [cloudMarkerID]) { result in
                switch result {
                case .failure(let error):
                    continuation.resume(throwing: error)
                case .success(let records):
                    guard let entry = records[cloudMarkerID] else {
                        continuation.resume(returning: nil)
                        return
                    }
                    switch entry {
                    case .success(let record):
                        continuation.resume(returning: record)
                    case .failure(let error as CKError) where error.code == .unknownItem:
                        continuation.resume(returning: nil)
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    }
                }
            }
        }
    }

    private enum CloudClaim: Equatable {
        case claimed
        case exists
        case failed
    }

    /// Create-only marker write. CloudKit rejects a second claim, so only one
    /// device can fill a store that starts out empty.
    private static func claimICloudInitialized() async -> CloudClaim {
        let record = CKRecord(recordType: "SmashStoreState", recordID: cloudMarkerID)
        let outcome: CloudClaim = await withCheckedContinuation { continuation in
            let operation = CKModifyRecordsOperation(recordsToSave: [record], recordIDsToDelete: nil)
            operation.savePolicy = .ifServerRecordUnchanged
            operation.modifyRecordsResultBlock = { result in
                switch result {
                case .success:
                    continuation.resume(returning: .claimed)
                case .failure(let error):
                    continuation.resume(returning: claimResult(for: error))
                }
            }
            cloudContainer.privateCloudDatabase.add(operation)
        }
        guard outcome == .failed else { return outcome }
        // Two devices can pass the "no marker" check together. The loser's
        // write fails, and a transient error can look like a failure too, so
        // confirm: if the marker now exists, another device claimed it.
        if (try? await fetchCloudMarker()) != nil { return .exists }
        return .failed
    }

    private static func claimResult(for error: Error) -> CloudClaim {
        guard let ck = error as? CKError else { return .failed }
        if ck.code == .serverRecordChanged { return .exists }
        if ck.code == .partialFailure,
           let failures = ck.userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: Error],
           failures.values.contains(where: { ($0 as? CKError)?.code == .serverRecordChanged }) {
            return .exists
        }
        return .failed
    }

    /// Undo a claim if the copy fails so the next attempt can try again.
    private static func releaseICloudInitialized() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let operation = CKModifyRecordsOperation(recordsToSave: nil, recordIDsToDelete: [cloudMarkerID])
            operation.modifyRecordsResultBlock = { _ in continuation.resume() }
            cloudContainer.privateCloudDatabase.add(operation)
        }
    }

    static func markCopied(to mode: SyncMode) {
        UserDefaults.standard.set(true, forKey: migrationKey(for: mode))
    }

    static func migrationKey(for mode: SyncMode) -> String {
        "\(syncModeKey).\(mode.rawValue).copied"
    }

    /// An explicit restore needs real CloudKit records, not just the marker
    /// that may be left behind after records were deleted or never uploaded.
    static func iCloudRestoreBlocker(hasRecords: Bool, currentMode: SyncMode) -> String? {
        guard !hasRecords else { return nil }
        return "iCloud has no records to restore. Your data stayed on \(currentMode.label)."
    }

    /// Fetch failures are thrown so callers can't mistake a broken store for
    /// one that already holds the user's records.
    static func hasRecords(in context: ModelContext) throws -> Bool {
        if try context.fetchCount(FetchDescriptor<PlaySession>()) > 0 { return true }
        if try context.fetchCount(FetchDescriptor<TrainingSession>()) > 0 { return true }
        if try context.fetchCount(FetchDescriptor<GymSession>()) > 0 { return true }
        if try context.fetchCount(FetchDescriptor<Match>()) > 0 { return true }
        if try context.fetchCount(FetchDescriptor<Tournament>()) > 0 { return true }
        if try context.fetchCount(FetchDescriptor<Player>()) > 0 { return true }
        if try context.fetchCount(FetchDescriptor<WalletEntry>()) > 0 { return true }
        return false
    }

    private struct ContainerResult {
        let container: ModelContainer
        let cloudActive: Bool
        let errorMessage: String?
        let storeURL: URL
    }

    private static func configuration(for mode: SyncMode, cloudKit: Bool) -> ModelConfiguration {
        ModelConfiguration(
            schema: schema,
            url: storeURL(for: mode),
            cloudKitDatabase: cloudKit ? .private(cloudContainerID) : .none
        )
    }

    private static func makeContainer(for mode: SyncMode) -> ContainerResult {
        switch mode {
        case .local:
            let config = configuration(for: .local, cloudKit: false)
            do {
                return ContainerResult(
                    container: try ModelContainer(for: schema, configurations: [config]),
                    cloudActive: false,
                    errorMessage: nil,
                    storeURL: config.url
                )
            } catch {
                Logger(subsystem: "com.smashapp.smash", category: "Store")
                    .error("Local store unavailable, using memory: \(error.localizedDescription)")
                return fallback(error: error)
            }

        case .iCloud:
            // A CloudKit-backed container can be created while signed out or
            // before the container is provisioned. Neither state will sync, so
            // require an iCloud account before claiming iCloud is active.
            let unavailableMessage = "iCloud isn't available right now. Smash is using on-device storage."
            if case .unavailable = iCloudDataStatusOverride {
                return localFallback(from: .iCloud, message: unavailableMessage)
            }
            guard Self.cloudAccountAvailable else {
                return localFallback(from: .iCloud, message: unavailableMessage)
            }
            do {
                let config = configuration(for: .iCloud, cloudKit: true)
                let container = try ModelContainer(for: schema, configurations: [config])
                return ContainerResult(
                    container: container,
                    cloudActive: true,
                    errorMessage: nil,
                    storeURL: config.url
                )
            } catch {
                Logger(subsystem: "com.smashapp.smash", category: "Store")
                    .error("iCloud unavailable, falling back to local: \(error.localizedDescription)")
                return localFallback(from: .iCloud, message: unavailableMessage)
            }
        }
    }

    /// When iCloud is requested but unusable, keep reading that mode's cached
    /// file with sync off. Opening the empty on-device store instead would hide
    /// every record the user could see a moment earlier.
    private static func localFallback(from mode: SyncMode, message: String) -> ContainerResult {
        let config = configuration(for: mode, cloudKit: false)
        do {
            return ContainerResult(
                container: try ModelContainer(for: schema, configurations: [config]),
                cloudActive: false,
                errorMessage: message,
                storeURL: config.url
            )
        } catch {
            Logger(subsystem: "com.smashapp.smash", category: "Store")
                .error("Local store also unavailable: \(error.localizedDescription)")
            return fallback(error: error)
        }
    }

    /// Last resort: keep the app running with a transient store and surface
    /// the reason in Settings. A fixed-schema in-memory container only fails
    /// for an impossible system state, so the forced try is confined here.
    private static func fallback(error: Error) -> ContainerResult {
        let message = "Smash couldn't open your saved data (\(error.localizedDescription)). Changes made now won't be kept after you close the app."
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try! ModelContainer(for: schema, configurations: [config])
        return ContainerResult(
            container: container,
            cloudActive: false,
            errorMessage: message,
            storeURL: config.url
        )
    }
}
