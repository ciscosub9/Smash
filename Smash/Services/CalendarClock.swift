import Foundation
import Observation

/// A day-granular clock shared by the Dashboard and the widget refresh.
/// SwiftUI views read `date` so they recompute when the calendar day (and
/// therefore the week or month) changes while the app stays open.
@MainActor
@Observable
final class CalendarClock {
    private(set) var date: Date
    private var dayStart: Date

    init(now: Date = .now, calendar: Calendar = .current) {
        self.date = now
        self.dayStart = calendar.startOfDay(for: now)
    }

    /// Called by the root timeline. Only a new calendar day invalidates views.
    func tick(at now: Date, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: now)
        guard start != dayStart else { return }
        dayStart = start
        date = now
    }
}
