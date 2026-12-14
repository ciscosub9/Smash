import Foundation

/// The player's own profile — name, skill tier, and activity goal.
///
/// `UserDefaults` remains the local cache that `@AppStorage` binds to. When
/// Storage is iCloud and the user is signed in, the same small values mirror
/// to `NSUbiquitousKeyValueStore` so they follow the player to other devices.
/// Local storage never reads that store. A write timestamp decides which copy
/// wins; without an iCloud account the sync layer is a no-op.
///
/// Onboarding/tour flags stay device-only: replaying a tour on one iPhone
/// shouldn't mark it seen on another.
nonisolated enum PlayerProfile {
    static let nameKey = "SmashPlayerName"
    static let skillKey = "SmashPlayerSkill"
    static let avatarKey = "SmashPlayerAvatar"
    static let avatarColorKey = "SmashPlayerAvatarColor"
    /// Profile values as they stood when Storage last moved to local.
    static let localBaselineKey = "SmashProfileLocalBaseline"
    static let onboardingKey = "SmashOnboardingDone"
    static let appTourKey = "SmashAppTourDone"

    /// Original icon artwork shipped with the app — no photo library permission.
    /// The icon name and colour are stored separately so either can change.
    static let avatarChoices = [
        "shuttle", "racquet", "bolt", "trophy", "flame", "target",
        "crown", "net", "medal", "pad", "rocket", "star",
    ]
    static let defaultAvatar = "shuttle"

    /// Colours used to tint the avatar icon. The badge stays black; only the
    /// icon changes. White is the default, paired with the swatches in the picker.
    static let avatarColors = [
        "#FFFFFF", "#34C759", "#007AFF", "#5E5CE6", "#AF52DE", "#FF2D55",
        "#FF3B30", "#FF9500", "#FFCC00", "#30B0C7", "#8E8E93", "#A2845E",
    ]
    static let defaultAvatarColor = "#FFFFFF"

    static var name: String {
        get { ProfileCloudSync.string(forKey: nameKey) ?? "" }
        set { ProfileCloudSync.set(newValue, forKey: nameKey) }
    }

    static var skillLevel: SkillLevel? {
        get { ProfileCloudSync.string(forKey: skillKey).flatMap { $0.isEmpty ? nil : SkillLevel(rawValue: $0) } }
        set { ProfileCloudSync.set(newValue?.rawValue, forKey: skillKey) }
    }

    static var avatar: String {
        get {
            let saved = ProfileCloudSync.string(forKey: avatarKey) ?? defaultAvatar
            return avatarChoices.contains(saved) ? saved : defaultAvatar
        }
        set { ProfileCloudSync.set(newValue, forKey: avatarKey) }
    }

    static var avatarColor: String {
        get {
            let saved = ProfileCloudSync.string(forKey: avatarColorKey) ?? defaultAvatarColor
            return avatarColors.contains(saved) ? saved : defaultAvatarColor
        }
        set { ProfileCloudSync.set(newValue, forKey: avatarColorKey) }
    }

    static var onboardingCompleted: Bool {
        get { UserDefaults.standard.bool(forKey: onboardingKey) }
        set { UserDefaults.standard.set(newValue, forKey: onboardingKey) }
    }

    /// Storage decides where the profile lives too. Local keeps it on device;
    /// iCloud mirrors it through the same iCloud account as the records.
    /// An explicit iCloud restore asks for the cloud copy instead of the local one.
    static func setStorageMode(_ mode: SyncMode, refreshFromCloud: Bool = false) {
        ProfileCloudSync.setMode(mode, refreshFromCloud: refreshFromCloud)
    }

    /// Writes a personalization value through the cloud-aware path so a JSON
    /// import mirrors it to iCloud when that storage is active.
    static func setPersonalization(_ value: String, forKey key: String) {
        ProfileCloudSync.set(value, forKey: key)
    }

    /// True when iCloud key-value storage is signed in and available.
    static var iCloudProfileAvailable: Bool {
        ProfileCloudSync.cloudSyncEnabled
    }

    /// The guided tour runs once after onboarding, and can be replayed from
    /// Settings whenever the player wants a reminder.
    static var appTourCompleted: Bool {
        get { UserDefaults.standard.bool(forKey: appTourKey) }
        set { UserDefaults.standard.set(newValue, forKey: appTourKey) }
    }
}

// MARK: - iCloud key-value mirror
//
// Small, self-contained helper. It never replaces UserDefaults: writes land
// locally first, then (when iCloud is available) in the ubiquitous store.
// Reads compare a per-key timestamp and prefer the newer copy. The observer
// copies remote changes back into UserDefaults so @AppStorage views update.

private nonisolated enum ProfileCloudSync {
    /// Foundation's shared store is thread-safe but not marked Sendable.
    nonisolated(unsafe) private static let store = NSUbiquitousKeyValueStore.default

    /// Profile and personalization values that follow the player to iCloud.
    /// Appearance, dashboard view, time format and currency are written by
    /// `@AppStorage`, so the UserDefaults observer below mirrors them like
    /// profile edits.
    private static let keys = [
        PlayerProfile.nameKey,
        PlayerProfile.skillKey,
        PlayerProfile.avatarKey,
        PlayerProfile.avatarColorKey,
        PlayerGoal.kindKey,
        PlayerGoal.targetKey,
        AppearancePreference.storageKey,
        DashboardPeriod.storageKey,
        TimePreference.storageKey,
        CurrencyPreference.storageKey,
    ]

    private static func stampKey(_ key: String) -> String { key + ".syncedAt" }

    /// Storage owns the profile too. Local never reads the ubiquitous store.
    nonisolated(unsafe) private static var mode: SyncMode = .local

    /// Switching storage normally carries the current profile with it. An
    /// explicit restore from iCloud asks for the cloud copy instead.
    static func setMode(_ newMode: SyncMode, refreshFromCloud: Bool = false) {
        guard newMode == .iCloud else {
            // Start a fresh baseline when leaving iCloud, and also when a
            // fallback left local mode active without one. Never overwrite a
            // baseline on an ordinary relaunch: edits must survive restarts.
            if mode == .iCloud || localBaseline == nil { captureLocalBaseline() }
            mode = .local
            return
        }
        // Stamp and upload local edits before activation's pull can compare
        // them. Store migration waits for its records to commit, so a failed
        // copy never reaches this method. An explicit restore deliberately
        // drops the baseline and takes the cloud copy instead.
        if let baseline = localBaseline, !refreshFromCloud {
            for key in keys where hasLocalEdit(key, comparedTo: baseline) {
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: stampKey(key))
            }
        }
        localBaseline = nil
        snapshotLocalValues()
        mode = newMode
        if !refreshFromCloud { mirrorLocalEdits() }
        activate()
        if refreshFromCloud { pullNewerValues(force: true) }
    }

    static var cloudSyncEnabled: Bool {
        mode == .iCloud && FileManager.default.ubiquityIdentityToken != nil
    }

    private static let install: Void = {
        // A device that has been local since the upgrade has no baseline yet.
        // From now on, edits can be told apart from older cloud values.
        if mode == .local, localBaseline == nil { captureLocalBaseline() }
        snapshotLocalValues()
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store,
            queue: .main
        ) { notification in
            guard cloudSyncEnabled,
                  let changed = notification.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] else { return }
            for key in changed where keys.contains(key) {
                let cloudStamp = store.double(forKey: stampKey(key))
                // Never let an older cloud change beat a newer local edit.
                guard cloudStamp > 0,
                      cloudStamp >= UserDefaults.standard.double(forKey: stampKey(key)),
                      let value = store.object(forKey: key) else { continue }
                UserDefaults.standard.set(value, forKey: key)
                UserDefaults.standard.set(cloudStamp, forKey: stampKey(key))
            }
        }
        // ProfileView edits the same keys through @AppStorage (plain
        // UserDefaults). Mirror those edits too, otherwise only backup imports
        // and the typed setters would ever reach iCloud.
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { _ in
            _ = mirrorLocalEdits()
        }
        _ = store.synchronize()
        pullNewerValues()
    }()

    static func activate() { _ = install }

    /// Direct @AppStorage writes don't refresh `.syncedAt` while local, so
    /// without this baseline an old stamp can lose to a newer cloud value.
    private static var localBaseline: [String: Any]? {
        get { UserDefaults.standard.dictionary(forKey: PlayerProfile.localBaselineKey) }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: PlayerProfile.localBaselineKey)
            } else {
                UserDefaults.standard.removeObject(forKey: PlayerProfile.localBaselineKey)
            }
        }
    }

    private static func captureLocalBaseline() {
        var baseline: [String: Any] = [:]
        for key in keys {
            if let value = UserDefaults.standard.object(forKey: key) { baseline[key] = value }
        }
        UserDefaults.standard.set(baseline, forKey: PlayerProfile.localBaselineKey)
    }

    private static func hasLocalEdit(_ key: String, comparedTo baseline: [String: Any]) -> Bool {
        let current = UserDefaults.standard.object(forKey: key)
        guard let previous = baseline[key] else { return current != nil }
        guard let current else { return false }
        return !sameValue(current, previous)
    }

    /// Direct @AppStorage writes in local mode have no timestamp. Give the
    /// current values one before iCloud can compare them, so freshly entered
    /// profile details don't look older than an old cloud copy.
    private static func snapshotLocalValues() {
        for key in keys {
            guard UserDefaults.standard.object(forKey: key) != nil,
                  UserDefaults.standard.double(forKey: stampKey(key)) == 0 else { continue }
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: stampKey(key))
        }
    }

    /// Copies direct @AppStorage edits into iCloud, unless the cloud copy is
    /// newer. Timestamp writes are idempotent, so the notification this posts
    /// back into UserDefaults doesn't loop.
    @discardableResult
    private static func mirrorLocalEdits() -> Bool {
        guard cloudSyncEnabled else { return false }
        var changed = false
        for key in keys {
            guard let local = UserDefaults.standard.object(forKey: key),
                  !sameValue(local, store.object(forKey: key)) else { continue }
            let localStamp = UserDefaults.standard.double(forKey: stampKey(key))
            let cloudStamp = store.double(forKey: stampKey(key))
            guard localStamp >= cloudStamp else { continue }

            let now = Date().timeIntervalSince1970
            store.set(local, forKey: key)
            store.set(now, forKey: stampKey(key))
            UserDefaults.standard.set(now, forKey: stampKey(key))
            changed = true
        }
        if changed { _ = store.synchronize() }
        return changed
    }

    private static func sameValue(_ lhs: Any?, _ rhs: Any?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case let (a as String, b as String): return a == b
        case let (a as Int, b as Int): return a == b
        default: return false
        }
    }

    /// Adopt iCloud values. Normal activation respects timestamps; switching
    /// into iCloud forces the cloud copy so a restore really restores.
    private static func pullNewerValues(force: Bool = false) {
        guard cloudSyncEnabled else { return }
        for key in keys {
            let cloudStamp = store.double(forKey: stampKey(key))
            if !force {
                guard cloudStamp > 0,
                      cloudStamp >= UserDefaults.standard.double(forKey: stampKey(key)) else { continue }
            }
            guard let value = store.object(forKey: key) else { continue }
            UserDefaults.standard.set(value, forKey: key)
            let stamp = cloudStamp > 0 ? cloudStamp : Date().timeIntervalSince1970
            UserDefaults.standard.set(stamp, forKey: stampKey(key))
            // A legacy cloud value has no stamp. Keep both sides on the same
            // timestamp so it isn't later treated as a newer local edit.
            if cloudStamp == 0 {
                store.set(stamp, forKey: stampKey(key))
                _ = store.synchronize()
            }
        }
    }

    static func string(forKey key: String) -> String? {
        guard cloudSyncEnabled else { return UserDefaults.standard.string(forKey: key) }
        activate()
        let localStamp = UserDefaults.standard.double(forKey: stampKey(key))
        let cloudStamp = store.double(forKey: stampKey(key))
        if let cloud = store.string(forKey: key), cloudStamp > localStamp { return cloud }
        return UserDefaults.standard.string(forKey: key) ?? store.string(forKey: key)
    }

    static func integer(forKey key: String) -> Int? {
        guard cloudSyncEnabled else { return UserDefaults.standard.object(forKey: key) as? Int }
        activate()
        let localStamp = UserDefaults.standard.double(forKey: stampKey(key))
        let cloudStamp = store.double(forKey: stampKey(key))
        if let cloud = store.object(forKey: key) as? Int, cloudStamp > localStamp { return cloud }
        return UserDefaults.standard.object(forKey: key) as? Int ?? (store.object(forKey: key) as? Int)
    }

    /// Empty strings stand in for "not set" so removals propagate too.
    static func set(_ value: String?, forKey key: String) {
        write(value ?? "", forKey: key)
    }

    static func set(_ value: Int?, forKey key: String) {
        write(value ?? 0, forKey: key)
    }

    private static func write(_ value: Any, forKey key: String) {
        if cloudSyncEnabled { activate() }
        let now = Date().timeIntervalSince1970
        UserDefaults.standard.set(value, forKey: key)
        UserDefaults.standard.set(now, forKey: stampKey(key))

        guard cloudSyncEnabled else { return }
        store.set(value, forKey: key)
        store.set(now, forKey: stampKey(key))
        _ = store.synchronize()
    }
}

// MARK: - Activity goal

/// Cadence of the activity goal — sessions per week or per month.
nonisolated enum GoalKind: String, CaseIterable, Identifiable {
    case none
    case weekly
    case monthly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "None"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        }
    }

    /// Unit noun for status lines.
    var unit: String {
        switch self {
        case .none: ""
        case .weekly: "week"
        case .monthly: "month"
        }
    }

    var targetRange: ClosedRange<Int> {
        switch self {
        case .none: 1...1
        case .weekly: 1...14
        case .monthly: 1...60
        }
    }

    /// Keeps a saved target inside the cadence that is actually on screen.
    func clampedTarget(_ value: Int) -> Int {
        min(max(value, targetRange.lowerBound), targetRange.upperBound)
    }
}

/// The user's activity goal — "play 5 times a week" style targets.
/// Counts play + training + gym sessions; matches are games *within* sessions.
nonisolated enum PlayerGoal {
    static let kindKey = "SmashGoalKind"
    static let targetKey = "SmashGoalTarget"

    /// Weekly by default — the goal streak card is meaningful on a fresh
    /// install without the player having to configure anything first.
    static var kind: GoalKind {
        get { ProfileCloudSync.string(forKey: kindKey).flatMap(GoalKind.init(rawValue:)) ?? .weekly }
        set {
            ProfileCloudSync.set(newValue.rawValue, forKey: kindKey)
            // Turning a saved monthly target into a weekly one would show an
            // impossible goal, so the target follows the new cadence.
            guard newValue != .none else { return }
            let bounded = newValue.clampedTarget(target)
            if bounded != target { ProfileCloudSync.set(bounded, forKey: targetKey) }
        }
    }

    /// Sessions per week/month. Default 3 — a friendly starting point.
    static var target: Int {
        get { ProfileCloudSync.integer(forKey: targetKey) ?? 3 }
        set {
            let clamped = PlayerGoal.kind.clampedTarget(newValue)
            ProfileCloudSync.set(clamped, forKey: targetKey)
        }
    }

    /// Restored backups keep their exact target even when the goal is off.
    /// The regular setter clamps against the current kind, which would turn a
    /// saved goal of 7 into 1 while the goal is disabled.
    static func restore(kind: GoalKind?, target: Int?) {
        // A stored target can outlive its kind. "Off" keeps the saved number
        // ready, but an explicit weekly/monthly backup is bounded to its range.
        let upperBound: Int
        if let kind {
            upperBound = kind == .none
                ? GoalKind.monthly.targetRange.upperBound
                : kind.targetRange.upperBound
        } else {
            upperBound = PlayerGoal.kind == .none
                ? GoalKind.monthly.targetRange.upperBound
                : PlayerGoal.kind.targetRange.upperBound
        }
        if let kind { ProfileCloudSync.set(kind.rawValue, forKey: kindKey) }
        if let target {
            let bounded = min(max(target, 1), upperBound)
            ProfileCloudSync.set(bounded, forKey: targetKey)
        }
    }
}

/// A snapshot of the profile, goal and personalization settings for backups.
nonisolated struct PlayerProfileSnapshot: Codable, Equatable, Sendable {
    var name: String = ""
    var skillLevel: String? = nil
    var avatar: String? = nil
    var avatarColor: String? = nil
    var goalKind: String? = nil
    var goalTarget: Int? = nil
    var appearance: String? = nil
    var dashboardPeriod: String? = nil
    var timeFormat: String? = nil
    var currency: String? = nil

    init(
        name: String,
        skillLevel: SkillLevel?,
        avatar: String? = nil,
        avatarColor: String? = nil,
        goalKind: GoalKind? = nil,
        goalTarget: Int? = nil,
        appearance: AppearancePreference? = nil,
        dashboardPeriod: DashboardPeriod.Period? = nil,
        timeFormat: TimePreference.Format? = nil,
        currency: String? = nil
    ) {
        self.name = name
        self.skillLevel = skillLevel?.rawValue
        self.avatar = avatar
        self.avatarColor = avatarColor
        self.goalKind = goalKind?.rawValue
        self.goalTarget = goalTarget
        self.appearance = appearance?.rawValue
        self.dashboardPeriod = dashboardPeriod?.rawValue
        self.timeFormat = timeFormat?.rawValue
        self.currency = currency
    }

    private enum CodingKeys: String, CodingKey {
        case name, skillLevel, avatar, avatarColor, goalKind, goalTarget
        case appearance, dashboardPeriod, timeFormat, currency
    }

    /// Older backups predate the avatar, colour, goal and personalization fields.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        skillLevel = try values.decodeIfPresent(String.self, forKey: .skillLevel)
        avatar = try values.decodeIfPresent(String.self, forKey: .avatar)
        avatarColor = try values.decodeIfPresent(String.self, forKey: .avatarColor)
        goalKind = try values.decodeIfPresent(String.self, forKey: .goalKind)
        goalTarget = try values.decodeIfPresent(Int.self, forKey: .goalTarget)
        appearance = try values.decodeIfPresent(String.self, forKey: .appearance)
        dashboardPeriod = try values.decodeIfPresent(String.self, forKey: .dashboardPeriod)
        timeFormat = try values.decodeIfPresent(String.self, forKey: .timeFormat)
        currency = try values.decodeIfPresent(String.self, forKey: .currency)
    }

    var skill: SkillLevel? {
        skillLevel.flatMap(SkillLevel.init(rawValue:))
    }

    var goal: GoalKind? {
        goalKind.flatMap(GoalKind.init(rawValue:))
    }
}
