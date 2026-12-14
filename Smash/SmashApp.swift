import SwiftUI
import SwiftData

@main
struct SmashApp: App {
    @State private var store = SmashStore(syncMode: SmashStore.currentMode())
    @State private var tipJar = TipJar()
    @AppStorage(AppearancePreference.storageKey) private var appearanceRaw = AppearancePreference.dark.rawValue

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(store.container)
                .environment(store)
                .environment(tipJar)
                .tint(.accentColor)
                .preferredColorScheme(AppearancePreference(rawValue: appearanceRaw)?.colorScheme)
                .task {
                    // Finishes tips that arrive from outside the purchase
                    // sheet, such as Ask to Buy approvals.
                    tipJar.start()
                    await store.verifyCloudAvailability()
                    // Demo content is a test-only aid; never seed it in a
                    // shipping build (Apple 2.5.19, no dormant features).
                    #if DEBUG
                    if CommandLine.arguments.contains("-sampleData") {
                        SampleData.seedIfNeeded(context: store.container.mainContext)
                        WidgetSnapshotRefresher.refresh(context: store.container.mainContext)
                    }
                    #endif
                }
        }
    }
}
