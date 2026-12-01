import Foundation
import SwiftData
import WidgetKit

/// Writes the current snapshot and asks WidgetKit to redraw. Called when the
/// app becomes active or backgrounds, and when a relevant setting changes.
@MainActor
enum WidgetSnapshotRefresher {
    static func refresh(context: ModelContext) {
        let snapshot = WidgetSnapshotBuilder.make(context: context)
        WidgetSnapshotService.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
