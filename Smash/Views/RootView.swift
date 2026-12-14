import SwiftData
import SwiftUI

/// Root navigation: five tabs — Dashboard, Players, Sessions, Tournaments and
/// Wallet. Everything you log lives in Sessions or Wallet, so there's one
/// place to look for each kind of record. The player card, with Settings inside
/// it, sits in the Dashboard's top-left corner.
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SmashStore.self) private var store
    @AppStorage(AppearancePreference.storageKey) private var appearanceRaw = AppearancePreference.dark.rawValue
    @AppStorage(DashboardPeriod.storageKey) private var dashboardPeriodRaw = DashboardPeriod.Period.weekly.rawValue
    @AppStorage(PlayerGoal.kindKey) private var goalKindRaw = GoalKind.weekly.rawValue
    @AppStorage(PlayerGoal.targetKey) private var goalTarget = 3

    @State private var selection = Tab.initialFromLaunchArguments
    /// Tabs are built on first visit and kept afterwards, so opening the app
    /// doesn't materialize five independent query sets at once.
    @State private var visitedTabs: Set<Tab> = [Tab.initialFromLaunchArguments]
    @State private var showOnboarding = !PlayerProfile.onboardingCompleted
    @State private var showTour = PlayerProfile.onboardingCompleted && !PlayerProfile.appTourCompleted
    /// Starts true on a fresh process and is cleared once the splash finishes.
    /// The value survives background/foreground, so it never replays there.
    @State private var showSplash = true
    /// Used to refresh the widget at a week or month rollover while the app
    /// stays open. Normal edits refresh directly from the form that made them.
    @State private var lastWidgetPeriod = ""
    /// Day-granular clock: views read it so cards refresh at midnight even
    /// when the week or month itself hasn't rolled over.
    @State private var clock = CalendarClock()
    /// Coalesces bursts of CloudKit notifications into one widget snapshot.
    @State private var widgetRefreshTask: Task<Void, Never>?

    enum Tab: String, CaseIterable {
        case dashboard, players, sessions, wallet, tournaments

        /// Screenshots and UI tests can open the app directly on a tab:
        /// `simctl launch com.smashapp.smash -tab sessions`
        static var initialFromLaunchArguments: Tab {
            let arguments = ProcessInfo.processInfo.arguments
            guard let index = arguments.firstIndex(of: "-tab"), index + 1 < arguments.count,
                  let tab = Tab(rawValue: arguments[index + 1]) else { return .dashboard }
            return tab
        }
    }

    var body: some View {
        TabView(selection: $selection) {
            tabContent(.dashboard) { DashboardView() }
            tabContent(.players) { PlayersView() }
            tabContent(.sessions) { SessionsView() }
            tabContent(.tournaments) { TournamentListView() }
            tabContent(.wallet) { WalletView() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .onChange(of: selection) { _, tab in visitedTabs.insert(tab) }
        .sheet(isPresented: $showOnboarding) {
            OnboardingView()
                .interactiveDismissDisabled()
        }
        .sheet(isPresented: $showTour) {
            AppTourView()
        }
        .onChange(of: showOnboarding) { _, isShowing in
            if !isShowing && !PlayerProfile.appTourCompleted { showTour = true }
        }
        .overlay {
            if showSplash {
                SplashView { showSplash = false }
            }
        }
        .environment(\.tabSelection, $selection)
        .environment(clock)
        .background {
            TimelineView(.periodic(from: .now, by: 60)) { timeline in
                Color.clear
                    .onChange(of: timeline.date) { _, date in
                        clock.tick(at: date)
                        let key = widgetPeriodKey(at: date)
                        guard key != lastWidgetPeriod else { return }
                        lastWidgetPeriod = key
                        refreshWidget()
                    }
            }
        }
        .onAppear {
            lastWidgetPeriod = widgetPeriodKey()
            refreshWidget()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: Notification.Name("NSPersistentStoreRemoteChangeNotification")
        )) { _ in scheduleWidgetRefresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active || phase == .background { scheduleWidgetRefresh() }
            // A launch-time network error leaves iCloud mode intact; retry when
            // the app becomes active again so the warning clears.
            if phase == .active, store.iCloudUnavailable {
                Task { await store.verifyCloudAvailability() }
            }
        }
        .onChange(of: appearanceRaw) { _, _ in scheduleWidgetRefresh() }
        .onChange(of: dashboardPeriodRaw) { _, _ in scheduleWidgetRefresh() }
        .onChange(of: goalKindRaw) { _, _ in scheduleWidgetRefresh() }
        .onChange(of: goalTarget) { _, _ in scheduleWidgetRefresh() }
    }

    @ViewBuilder
    private func tabContent<Content: View>(
        _ tab: Tab,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Group {
            if visitedTabs.contains(tab) {
                content()
            } else {
                // EmptyView can fail to register a tab item on some iOS
                // versions. A clear colour keeps the tab present while its
                // content stays unbuilt until first visit.
                Color.clear
            }
        }
        .tabItem { label(for: tab) }
        .tag(tab)
    }

    @ViewBuilder
    private func label(for tab: Tab) -> some View {
        switch tab {
        case .dashboard: Label("Dashboard", systemImage: "square.grid.2x2")
        case .players: Label("Players", systemImage: "person.2")
        case .sessions: Label("Sessions", systemImage: "figure.play")
        case .wallet: Label("Wallet", systemImage: "dollarsign.circle")
        case .tournaments: Label("Tournaments", systemImage: "medal")
        }
    }

    private func scheduleWidgetRefresh() {
        widgetRefreshTask?.cancel()
        widgetRefreshTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            widgetRefreshTask = nil
            refreshWidget()
        }
    }

    private func refreshWidget() {
        widgetRefreshTask?.cancel()
        widgetRefreshTask = nil
        guard !store.cloudSyncPending else { return }
        WidgetSnapshotRefresher.refresh(context: context)
    }

    private func widgetPeriodKey(at date: Date = .now) -> String {
        let day = Calendar.current.startOfDay(for: date).timeIntervalSince1970
        let dashboard = Stats.interval(for: DashboardPeriod.current.goalKind, at: date)?.start
            .timeIntervalSince1970 ?? 0
        let goal = Stats.interval(for: PlayerGoal.kind, at: date)?.start
            .timeIntervalSince1970 ?? 0
        return "\(Int(day))-\(Int(dashboard))-\(Int(goal))"
    }
}

/// Lets a screen send the user back to All sessions after saving an edit, no
/// matter which tab they opened the detail from.
private struct TabSelectionKey: EnvironmentKey {
    static let defaultValue: Binding<RootView.Tab> = .constant(.dashboard)
}

extension EnvironmentValues {
    var tabSelection: Binding<RootView.Tab> {
        get { self[TabSelectionKey.self] }
        set { self[TabSelectionKey.self] = newValue }
    }
}

#Preview {
    RootView()
        .modelContainer(PreviewContainer.container)
        .environment(SmashStore(syncMode: .local))
}
