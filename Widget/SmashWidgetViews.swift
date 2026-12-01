import SwiftUI
import WidgetKit

// MARK: - Widgets

struct SmashStatsWideWidget: Widget {
    let kind = "SmashStatsWideWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            themed(WideRatingWidgetView(snapshot: entry.snapshot), appearance: entry.snapshot.appearance)
        }
        .configurationDisplayName("Smash stats")
        .description("Form rating, court time, matches and win rate.")
        .supportedFamilies([.systemMedium])
    }
}

struct SmashGoalWidget: Widget {
    let kind = "SmashGoalWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            themed(GoalWidgetView(snapshot: entry.snapshot), appearance: entry.snapshot.appearance)
        }
        .configurationDisplayName("Smash goal")
        .description("Sessions played against your goal.")
        .supportedFamilies([.systemSmall])
    }
}

@ViewBuilder
func themed<Content: View>(_ content: Content, appearance: WidgetAppearance) -> some View {
    switch appearance {
    case .dark:
        content.environment(\.colorScheme, .dark)
    case .light:
        content.environment(\.colorScheme, .light)
    case .system:
        content
    }
}

/// WidgetKit can resolve UIKit dynamic colours from the system appearance even
/// when SwiftUI has an explicit colour scheme. These fixed values keep the
/// widget on the appearance chosen in Smash.
private enum WidgetPalette {
    static func container(_ appearance: WidgetAppearance) -> Color {
        switch appearance {
        case .light: rgb(0xF2, 0xF2, 0xF7)
        case .dark: rgb(0x1C, 0x1C, 0x1E)
        case .system: Color(uiColor: .secondarySystemGroupedBackground)
        }
    }

    static func tile(_ appearance: WidgetAppearance) -> Color {
        switch appearance {
        case .light: rgb(0xE5, 0xE5, 0xEA)
        case .dark: rgb(0x2C, 0x2C, 0x2E)
        case .system: Color(uiColor: .tertiarySystemGroupedBackground)
        }
    }

    static func primary(_ appearance: WidgetAppearance) -> Color {
        switch appearance {
        case .light: .black
        case .dark: .white
        case .system: .primary
        }
    }

    static func secondary(_ appearance: WidgetAppearance) -> Color {
        switch appearance {
        case .light: rgb(0x6E, 0x6E, 0x73)
        case .dark: rgb(0xAE, 0xAE, 0xB2)
        case .system: .secondary
        }
    }

    static func positive(_ appearance: WidgetAppearance) -> Color {
        switch appearance {
        case .light: rgb(0x1B, 0x7F, 0x3B)
        case .dark: rgb(0x30, 0xD1, 0x58)
        case .system: SmashColor.winText
        }
    }

    static func negative(_ appearance: WidgetAppearance) -> Color {
        switch appearance {
        case .light: rgb(0xC0, 0x27, 0x1E)
        case .dark: rgb(0xFF, 0x45, 0x3A)
        case .system: SmashColor.lossText
        }
    }

    private static func rgb(_ red: Int, _ green: Int, _ blue: Int) -> Color {
        Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }
}

private enum WidgetContent {
    static func lossDetail(_ snapshot: WidgetSnapshot) -> String {
        guard snapshot.decidedMatches > 0 else { return "No results yet" }
        return "\(WidgetFormat.percent(snapshot.lossRate)) loss"
    }

    static func periodDetail(_ snapshot: WidgetSnapshot) -> String {
        snapshot.periodLabel.replacingOccurrences(of: "This ", with: "").lowercased()
    }

    static func trendDetail(_ snapshot: WidgetSnapshot) -> String {
        guard snapshot.formTrend != 0 else { return "steady" }
        return snapshot.formTrend > 0 ? "+\(snapshot.formTrend)" : "\(snapshot.formTrend)"
    }

    static func trendLine(_ snapshot: WidgetSnapshot) -> String {
        guard snapshot.hasRatedMatches else { return "Not rated yet" }
        return snapshot.formTrend == 0 ? "Steady over 30 days" : "\(trendDetail(snapshot)) over 30 days"
    }

    static func trendColor(_ snapshot: WidgetSnapshot, appearance: WidgetAppearance) -> Color {
        guard snapshot.hasRatedMatches else { return WidgetPalette.secondary(appearance) }
        return snapshot.formTrend >= 0
            ? WidgetPalette.positive(appearance)
            : WidgetPalette.negative(appearance)
    }
}

private extension View {
    func widgetTile(_ appearance: WidgetAppearance) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: SmashRadius.tile, style: .continuous)
                    .fill(WidgetPalette.tile(appearance))
            )
    }
}

// MARK: - Stats widget

private struct WideRatingWidgetView: View {
    let snapshot: WidgetSnapshot

    private var appearance: WidgetAppearance { snapshot.appearance }

    var body: some View {
        VStack(spacing: 8) {
            if snapshot.needsRefresh {
                WidgetRefreshState(appearance: appearance)
            } else if snapshot.hasData {
                WidgetRatingBanner(snapshot: snapshot, appearance: appearance)
                HStack(spacing: 8) {
                    WidgetStatColumn(
                        title: "Court time",
                        value: WidgetFormat.compactDuration(snapshot.courtMinutes),
                        detail: WidgetContent.periodDetail(snapshot),
                        appearance: appearance
                    )
                    WidgetStatColumn(
                        title: "Matches",
                        value: "\(snapshot.matchesPlayed)",
                        detail: WidgetContent.periodDetail(snapshot),
                        appearance: appearance
                    )
                    WidgetStatColumn(
                        title: "Win rate",
                        value: snapshot.decidedMatches > 0 ? WidgetFormat.percent(snapshot.winRate) : "–",
                        detail: WidgetContent.lossDetail(snapshot),
                        appearance: appearance
                    )
                }
            } else {
                WidgetEmptyState(appearance: appearance)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(.xSmall ... .xLarge)
        .foregroundStyle(WidgetPalette.primary(appearance))
        .containerBackground(for: .widget) {
            WidgetPalette.container(appearance)
        }
    }
}

private struct WidgetRatingBanner: View {
    let snapshot: WidgetSnapshot
    let appearance: WidgetAppearance

    @ScaledMetric(relativeTo: .largeTitle) private var ratingSize: CGFloat = 32

    private var secondaryText: Color { WidgetPalette.secondary(appearance) }

    var body: some View {
        Group {
            if snapshot.hasRatedMatches {
                ratedContent
            } else {
                unratedContent
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .widgetTile(appearance)
        .accessibilityElement(children: .combine)
    }

    private var ratedContent: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(snapshot.formRating)")
                .font(.system(size: ratingSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            VStack(alignment: .leading, spacing: 1) {
                Text("Form rating")
                    .font(.caption2.weight(.semibold))
                Text(WidgetContent.trendLine(snapshot))
                    .font(.caption2)
                    .foregroundStyle(WidgetContent.trendColor(snapshot, appearance: appearance))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Spacer(minLength: 0)

            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.title3)
                .foregroundStyle(secondaryText)
        }
        .accessibilityLabel("Form rating \(snapshot.formRating), \(WidgetContent.trendLine(snapshot))")
    }

    private var unratedContent: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.title2)
                .foregroundStyle(secondaryText)

            VStack(alignment: .leading, spacing: 1) {
                Text("Form rating")
                    .font(.caption2.weight(.semibold))
                Text("Not rated yet")
                    .font(.subheadline.weight(.semibold))
                Text("Log a scored match to see it here.")
                    .font(.caption2)
                    .foregroundStyle(secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Spacer(minLength: 0)
        }
        .accessibilityLabel("Form rating not rated yet")
    }
}

private struct WidgetStatColumn: View {
    let title: String
    let value: String
    let detail: String
    let appearance: WidgetAppearance
    var detailColor: Color? = nil

    private var secondaryText: Color { WidgetPalette.secondary(appearance) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(value)
                .font(.headline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(detailColor ?? secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
        .padding(6)
        .widgetTile(appearance)
        .accessibilityElement(children: .combine)
    }
}

private struct WidgetEmptyState: View {
    let appearance: WidgetAppearance

    private var secondaryText: Color { WidgetPalette.secondary(appearance) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Image(systemName: "figure.play")
                .font(.title2)
                .foregroundStyle(secondaryText)
            Text("No plays yet")
                .font(.subheadline.weight(.semibold))
            Text("Log a session in Smash to see it here.")
                .font(.caption2)
                .foregroundStyle(secondaryText)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct WidgetRefreshState: View {
    let appearance: WidgetAppearance

    private var secondaryText: Color { WidgetPalette.secondary(appearance) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.title2)
                .foregroundStyle(secondaryText)
            Text("Open Smash to refresh")
                .font(.subheadline.weight(.semibold))
            Text("New numbers appear when the app runs.")
                .font(.caption2)
                .foregroundStyle(secondaryText)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Goal widget

private struct GoalWidgetView: View {
    let snapshot: WidgetSnapshot

    @ScaledMetric(relativeTo: .title) private var goalCountSize: CGFloat = 24

    private var appearance: WidgetAppearance { snapshot.appearance }
    private var secondaryText: Color { WidgetPalette.secondary(appearance) }

    var body: some View {
        Group {
            if snapshot.needsRefresh {
                WidgetRefreshState(appearance: appearance)
            } else if snapshot.goalLabel == "Goal off" {
                goalOff
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(snapshot.goalLabel, systemImage: "target")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                    progressRing
                        .frame(width: 78, height: 78)
                    Text(statusLine)
                        .font(.caption2)
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(.xSmall ... .xLarge)
        .foregroundStyle(WidgetPalette.primary(appearance))
        .containerBackground(for: .widget) {
            WidgetPalette.container(appearance)
        }
    }

    private var progressRing: some View {
        ZStack {
            Circle()
                .stroke(WidgetPalette.tile(appearance), lineWidth: 11)
            Circle()
                .trim(from: 0, to: snapshot.goalProgress)
                .stroke(
                    WidgetPalette.positive(appearance),
                    style: StrokeStyle(lineWidth: 11, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(snapshot.goalCount)")
                    .font(.system(size: goalCountSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("/ \(snapshot.goalTarget)")
                    .font(.caption2)
                    .foregroundStyle(secondaryText)
            }
        }
        .accessibilityLabel("\(snapshot.goalCount) of \(snapshot.goalTarget) sessions")
    }

    private var statusLine: String {
        let remaining = snapshot.goalTarget - snapshot.goalCount
        if remaining <= 0 { return "Goal reached" }
        return remaining == 1 ? "1 session to go" : "\(remaining) sessions to go"
    }

    private var goalOff: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 0)
            Image(systemName: "target")
                .font(.title2)
                .foregroundStyle(secondaryText)
            Text("Goal off")
                .font(.subheadline.weight(.semibold))
            Text("Set an activity goal in your profile.")
                .font(.caption2)
                .foregroundStyle(secondaryText)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
