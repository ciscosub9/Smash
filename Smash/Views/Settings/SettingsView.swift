import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    /// When pushed from Profile, the surrounding NavigationStack is supplied
    /// by ProfileView, so this view doesn't wrap itself in another one.
    var embedded = false

    @Environment(SmashStore.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppearancePreference.storageKey) private var appearanceRaw = AppearancePreference.dark.rawValue
    @AppStorage(TimePreference.storageKey) private var timeFormatRaw = TimePreference.Format.twelveHour.rawValue
    @AppStorage(DashboardPeriod.storageKey) private var dashboardPeriodRaw = DashboardPeriod.Period.weekly.rawValue
    @AppStorage(CurrencyPreference.storageKey) private var currencyCode = CurrencyPreference.deviceDefault

    // App tour
    @State private var showTour = false

    // Export
    @State private var encryptExport = false
    @State private var exportPassword = ""
    @State private var exportPasswordVerify = ""
    @State private var shareFile: ShareableFile?

    // Import
    @State private var showRestoreOptions = false
    @State private var showImporter = false
    @State private var pendingEncrypted: Data?
    @State private var importPassword = ""

    // Storage migration
    @State private var pendingStorageMode: SyncMode?
    @State private var migratingStorage = false

    // Backup work (PBKDF2, JSON, file I/O) runs off the main actor.
    @State private var processingBackup = false

    // Alerts
    @State private var importResult: String?
    @State private var importedProfile = false
    @State private var storageResult: String?
    @State private var errorMessage: String?
    @State private var restoringICloud = false

    var body: some View {
        Group {
            if embedded {
                settingsContent
            } else {
                NavigationStack {
                    settingsContent
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { dismiss() }
                            }
                        }
                }
            }
        }
    }

    private var settingsContent: some View {
        Form {
            personalizationSection
            storageSection
            dataSection
            moreSection
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $shareFile) { file in
            ActivityShareSheet(items: [file.url]) { _, _, _, _ in
                Self.removeBackup(at: file.url)
            }
        }
        .sheet(isPresented: $showTour) {
            AppTourView()
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            handleImportResult(result)
        }
        .alert(
            "Encrypted backup",
            isPresented: Binding(
                get: { pendingEncrypted != nil },
                set: { if !$0 { pendingEncrypted = nil } }
            )
        ) {
            SecureField("Password", text: $importPassword)
            Button("Import") { importEncrypted() }
                .disabled(processingBackup)
            Button("Cancel", role: .cancel) { pendingEncrypted = nil }
        } message: {
            Text("Enter the password this backup was encrypted with.")
        }
        .alert(
            "Import complete",
            isPresented: Binding(
                get: { importResult != nil },
                set: { if !$0 { importResult = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importedProfile
                 ? "\(importResult ?? "")\n\nYour profile and settings were restored from the backup."
                 : (importResult ?? ""))
        }
        .alert(
            "Storage updated",
            isPresented: Binding(
                get: { storageResult != nil },
                set: { if !$0 { storageResult = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(storageResult ?? "")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .confirmationDialog(
            pendingStorageMode == .iCloud ? "Move data to iCloud?" : "Move data to this device?",
            isPresented: Binding(
                get: { pendingStorageMode != nil },
                set: { if !$0 { pendingStorageMode = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Move data") { performMigration() }
            Button("Cancel", role: .cancel) { pendingStorageMode = nil }
        } message: {
            Text("If \(pendingStorageMode?.label ?? "the other storage") is empty, your records and profile will be copied there once. Each storage then keeps its own records.")
        }
        .confirmationDialog(
            "Restore from backup",
            isPresented: $showRestoreOptions,
            titleVisibility: .visible
        ) {
            Button("Import backup file") { showImporter = true }
            Button(store.syncMode == .iCloud ? "Refresh iCloud profile" : "Restore from iCloud") { restoreFromICloud() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(store.syncMode == .iCloud
                 ? "Import a file or refresh your profile and settings from iCloud."
                 : "Import a file or restore your records, profile and settings from iCloud.")
        }
        .overlay {
            if migratingStorage || processingBackup {
                ProgressView(migratingStorage ? "Moving your data…" : "Working with your backup…")
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    // MARK: - Sections

    private var personalizationSection: some View {
        Section {
            Picker("Appearance", selection: Binding(
                get: { AppearancePreference(rawValue: appearanceRaw) ?? .system },
                set: { appearanceRaw = $0.rawValue }
            )) {
                ForEach(AppearancePreference.allCases) { preference in
                    Text(preference.label).tag(preference)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Picker("Time format", selection: Binding(
                get: { TimePreference.Format(rawValue: timeFormatRaw) ?? .twelveHour },
                set: { timeFormatRaw = $0.rawValue }
            )) {
                ForEach(TimePreference.Format.allCases) { format in
                    Text(format.label).tag(format)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 6) {
                Text("Dashboard view")
                    .font(.subheadline.weight(.medium))

                Picker("Dashboard view", selection: Binding(
                    get: { DashboardPeriod.Period(rawValue: dashboardPeriodRaw) ?? .weekly },
                    set: { dashboardPeriodRaw = $0.rawValue }
                )) {
                    ForEach(DashboardPeriod.Period.allCases) { period in
                        Text(period.label).tag(period)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text("Changes the stat cards and chart.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Picker("Currency", selection: Binding(
                get: {
                    CurrencyPreference.isValid(currencyCode)
                        ? currencyCode.uppercased()
                        : CurrencyPreference.deviceDefault
                },
                set: { currencyCode = $0 }
            )) {
                ForEach(CurrencyPreference.options) { option in
                    Text("\(option.code) – \(option.name)").tag(option.code)
                }
            }
            .pickerStyle(.menu)

            Button {
                showTour = true
            } label: {
                Label("Replay app tour", systemImage: "hand.point.up.left")
            }
        } header: {
            Text("Personalization")
        } footer: {
            Text("Currency sets how wallet amounts are shown. Existing entries are not converted.")
        }
    }

    @ViewBuilder private var storageSection: some View {
        Section {
            Picker("Storage", selection: Binding(
                get: { store.syncMode },
                set: { newMode in
                    if newMode != store.syncMode { pendingStorageMode = newMode }
                }
            )) {
                ForEach(SyncMode.allCases, id: \.self) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .disabled(migratingStorage || processingBackup || restoringICloud)
        } header: {
            Text("Storage")
        }

        if store.iCloudUnavailable {
            Section {
                Label(
                    "iCloud isn't available for Smash right now. Check that you're signed in to iCloud and try again.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.footnote)
                .foregroundStyle(SmashColor.warningText)
            }
        }

        if let storeError = store.storeError {
            Section {
                Label(storeError, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(SmashColor.warningText)
            }
        }
    }

    private func performMigration() {
        guard let mode = pendingStorageMode else { return }
        pendingStorageMode = nil
        migratingStorage = true
        Task { @MainActor in
            defer { migratingStorage = false }
            do {
                if let summary = try await store.migrate(to: mode, from: context) {
                    storageResult = "Moved to \(mode.label). \(summary.description)"
                } else if store.iCloudUnavailable {
                    errorMessage = store.lastStorageMessage
                        ?? "iCloud isn't available for Smash right now. Your data stayed on \(store.syncMode.label)."
                } else {
                    storageResult = store.lastStorageMessage
                        ?? "Switched to \(mode.label)."
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func restoreFromICloud() {
        guard !migratingStorage && !processingBackup && !restoringICloud else { return }
        guard store.syncMode != .iCloud else {
            guard PlayerProfile.iCloudProfileAvailable else {
                errorMessage = "iCloud isn't available for your profile right now."
                return
            }
            PlayerProfile.setStorageMode(.iCloud, refreshFromCloud: true)
            storageResult = "iCloud profile refreshed."
            return
        }
        migratingStorage = true
        restoringICloud = true
        Task { @MainActor in
            defer {
                migratingStorage = false
                restoringICloud = false
            }
            do {
                if let summary = try await store.migrate(to: .iCloud, from: context, refreshProfile: true) {
                    storageResult = "Restored from iCloud. \(summary.description)"
                } else if store.iCloudUnavailable {
                    errorMessage = store.lastStorageMessage
                        ?? "iCloud isn't available right now. Your data stayed on \(store.syncMode.label)."
                } else {
                    storageResult = store.lastStorageMessage ?? "Restored from iCloud."
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private var dataSection: some View {
        Section {
            Toggle("Encrypt with password", isOn: $encryptExport)
            if encryptExport {
                SecureField("Password", text: $exportPassword)
                SecureField("Verify password", text: $exportPasswordVerify)
                if passwordMismatch {
                    Label("Passwords don't match", systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(SmashColor.warningText)
                }
            }
            Button {
                exportData()
            } label: {
                Label("Export Data", systemImage: "square.and.arrow.up")
            }
            .disabled(passwordInvalid || processingBackup || migratingStorage)
            Button {
                showRestoreOptions = true
            } label: {
                Label("Restore from backup", systemImage: "square.and.arrow.down")
            }
            .disabled(processingBackup || migratingStorage)
        } header: {
            Text("Data")
        } footer: {
            Text(encryptExport
                 ? "A password-encrypted backup of this storage: records, profile and settings. Without the password, it can't be recovered."
                 : "A readable JSON backup of this storage: records, profile and settings.")
        }
    }

    private var moreSection: some View {
        Section {
            Link(destination: AppLinks.sourceCode) {
                Label("Source on GitHub", systemImage: "link")
            }
        } header: {
            Text("More")
        } footer: {
            Text("Smash is free, open-source badminton tracking. Your data belongs to you.")
        }
    }

    // MARK: - Export

    private var passwordMismatch: Bool {
        encryptExport && !exportPassword.isEmpty && exportPassword != exportPasswordVerify
    }

    private var passwordInvalid: Bool {
        encryptExport && (exportPassword.isEmpty || exportPassword != exportPasswordVerify)
    }

    private func exportData() {
        // Reading the store belongs on the main actor; encoding, encryption
        // and file I/O are pushed to a detached task below.
        let bundle: BackupBundle
        do {
            bundle = try Backup.makeBundle(context: context)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        let password = exportPassword
        let encrypted = encryptExport
        processingBackup = true
        Task { @MainActor in
            defer { processingBackup = false }
            do {
                let url = try await Task.detached(priority: .userInitiated) {
                    var bytes = try Backup.encode(bundle)
                    if encrypted { bytes = try BackupCrypto.encrypt(bytes, password: password) }
                    return try Self.writeBackup(bytes)
                }.value
                shareFile = ShareableFile(url: url)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private nonisolated static func writeBackup(_ data: Data) throws -> URL {
        // Keep the .json extension so the file importer still accepts encrypted
        // backups (they are JSON too). UUID avoids collisions; complete file
        // protection keeps the records at rest until the device is unlocked.
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Smash-Backup-\(UUID().uuidString).json")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    private nonisolated static func removeBackup(at url: URL) {
        guard url.path.hasPrefix(FileManager.default.temporaryDirectory.path) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Import

    private func handleImportResult(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url):
            importFrom(url)
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private enum LoadedBackup: Sendable {
        case plaintext(ValidatedBackup)
        case encrypted(Data)
    }

    /// File access, size limit, decryption detection and JSON validation all
    /// happen in a detached task. The security scope is taken there too so it
    /// stays active for the whole read.
    private nonisolated static func loadBackup(from url: URL) throws -> LoadedBackup {
        let gotAccess = url.startAccessingSecurityScopedResource()
        defer { if gotAccess { url.stopAccessingSecurityScopedResource() } }

        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values.fileSize, size > BackupFormat.maxEncryptedBackupBytes {
            throw Backup.Failure(message: "That file is too large to import.")
        }
        let data = try Data(contentsOf: url)
        if BackupCrypto.isEncrypted(data) {
            return .encrypted(data)
        }
        // Plain files still use the smaller plaintext cap inside `prepare`.
        return .plaintext(try Backup.prepare(data))
    }

    private func importFrom(_ url: URL) {
        importedProfile = false
        processingBackup = true
        Task { @MainActor in
            defer { processingBackup = false }
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try Self.loadBackup(from: url)
                }.value
                switch loaded {
                case .encrypted(let data):
                    importPassword = ""
                    pendingEncrypted = data
                case .plaintext(let validated):
                    try applyBackup(validated)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func importEncrypted() {
        guard !processingBackup, let data = pendingEncrypted else { return }
        let password = importPassword
        importedProfile = false
        processingBackup = true
        Task { @MainActor in
            defer { processingBackup = false }
            do {
                let validated = try await Task.detached(priority: .userInitiated) {
                    try Backup.prepare(BackupCrypto.decrypt(data, password: password))
                }.value
                try applyBackup(validated)
                // Keep the payload on a wrong password so the user can retry.
                pendingEncrypted = nil
            } catch {
                importPassword = ""
                errorMessage = error.localizedDescription
            }
        }
    }

    /// The only step that touches SwiftData and UserDefaults, after every
    /// byte has been decoded, bounded and validated.
    @MainActor private func applyBackup(_ validated: ValidatedBackup) throws {
        let summary = try Backup.apply(validated, into: context)
        importResult = summary.description
        importedProfile = summary.restoredProfile
        WidgetSnapshotRefresher.refresh(context: context)
    }

}

// MARK: - Share plumbing

private struct ShareableFile: Identifiable, Equatable {
    let url: URL
    var id: URL { url }
}

/// The system share sheet, so exports can go to Files, AirDrop, Mail…
private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    let onComplete: (UIActivity.ActivityType?, Bool, [Any]?, (any Error)?) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = onComplete
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
