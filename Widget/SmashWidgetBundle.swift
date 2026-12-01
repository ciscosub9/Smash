import WidgetKit
import SwiftUI

@main
struct SmashWidgetBundle: WidgetBundle {
    var body: some Widget {
        SmashStatsWideWidget()
        SmashGoalWidget()
    }
}

nonisolated struct WidgetSnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

nonisolated struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> WidgetSnapshotEntry {
        WidgetSnapshotEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (WidgetSnapshotEntry) -> Void) {
        completion(WidgetSnapshotEntry(
            date: .now,
            snapshot: WidgetSnapshotService.read() ?? .placeholder
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetSnapshotEntry>) -> Void) {
        let now = Date.now
        let stored = WidgetSnapshotService.read()
        let snapshot: WidgetSnapshot
        if let stored, stored.isCurrent(at: now) {
            snapshot = stored
        } else {
            // The app writes the snapshot. If its period ended, hide the old
            // numbers until the app runs again instead of relabelling them.
            snapshot = (stored ?? .placeholder).awaitingRefresh(at: now)
        }
        let entry = WidgetSnapshotEntry(date: now, snapshot: snapshot)
        completion(Timeline(entries: [entry], policy: .after(snapshot.nextRefreshDate(at: now))))
    }
}
