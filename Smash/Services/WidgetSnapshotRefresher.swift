import Foundation
import SwiftData
import WidgetKit

/// Writes the current snapshot and asks WidgetKit to redraw. Called when the
/// app becomes active or backgrounds, and when a relevant setting changes.
@MainActor
enum WidgetSnapshotRefresher {
    /// True while iCloud is still filling its local cache. The store mirrors
    /// `SmashStore.cloudSyncPending` so every save path shares one gate.
    static var isSyncing = false

    static func refresh(context: ModelContext) {
        // Writing now would snapshot a half-filled cache and show zeros.
        guard !isSyncing else { return }
        // A failed read must not write a zero-filled snapshot over good data.
        guard let snapshot = try? WidgetSnapshotBuilder.make(context: context) else { return }
        WidgetSnapshotService.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
