import SwiftUI
import WidgetKit

private struct ProgressEntry: TimelineEntry {
    let date: Date
    let progress: WidgetProgressSnapshot?
    var showsSavedActivity: Bool {
        guard let progress else { return false }
        return date >= progress.validUntil
    }
}

private struct ProgressProvider: TimelineProvider {
    func placeholder(in context: Context) -> ProgressEntry {
        ProgressEntry(
            date: .now,
            progress: WidgetProgressSnapshot(
                aerobicMinutes: 40,
                aerobicTargetMinutes: 60,
                strengthDays: 1,
                strengthTargetDays: 2,
                validUntil: .distantFuture,
                rollovers: nil
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ProgressEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProgressEntry>) -> Void) {
        let now = Date.now
        let savedProgress = WidgetProgressSnapshot.load()
        var entries = [currentEntry(at: now, progress: savedProgress)]

        if let savedProgress {
            if let rollovers = savedProgress.rollovers, !rollovers.isEmpty {
                for rollover in rollovers where rollover.date > now {
                    entries.append(ProgressEntry(
                        date: rollover.date,
                        progress: savedProgress.applying(rollover)
                    ))
                }
            } else if savedProgress.validUntil > now {
                entries.append(ProgressEntry(date: savedProgress.validUntil, progress: savedProgress))
            }
        }

        completion(Timeline(entries: entries, policy: .never))
    }

    private func currentEntry(
        at date: Date = .now,
        progress: WidgetProgressSnapshot? = WidgetProgressSnapshot.load()
    ) -> ProgressEntry {
        if let progress, let rollover = progress.rollovers?.last(where: { $0.date <= date }) {
            return ProgressEntry(date: date, progress: progress.applying(rollover))
        }

        return ProgressEntry(date: date, progress: progress)
    }}

struct EnoughWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetProgressSnapshot.kind, provider: ProgressProvider()) { entry in
            ProgressWidgetView(entry: entry)
        }
        .configurationDisplayName("7-day targets")
        .description("See your aerobic minutes and strength days at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct ProgressWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    let entry: ProgressEntry

    private var blue: Color {
        colorScheme == .dark
            ? Color(red: 112 / 255, green: 169 / 255, blue: 211 / 255)
            : Color(red: 75 / 255, green: 124 / 255, blue: 164 / 255)
    }

    private var green: Color {
        colorScheme == .dark
            ? Color(red: 91 / 255, green: 180 / 255, blue: 143 / 255)
            : Color(red: 48 / 255, green: 126 / 255, blue: 99 / 255)
    }

    private var surface: Color {
        colorScheme == .dark
            ? Color(red: 18 / 255, green: 26 / 255, blue: 32 / 255)
            : .white
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let progress = entry.progress {
                if family == .systemSmall {
                    small(progress)
                } else {
                    medium(progress)
                }
            } else {
                progressCaption
                Spacer(minLength: 0)
                Text("Open Enough to update")
                    .font(.headline)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(surface, for: .widget)
        .widgetURL(URL(string: "enough://today"))
    }

    @ViewBuilder
    private func small(_ progress: WidgetProgressSnapshot) -> some View {
        if targetsMet(progress) {
            if entry.showsSavedActivity {
                caption("Saved activity")
            }
            Image(systemName: "checkmark.circle.fill")
                .font(.title)
                .foregroundStyle(green)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text("Done enough.")
                .font(.title3.bold())
                .fontWidth(.condensed)
            if progress.strengthTargetDays > 0 {
                Text("\(displayedMinutes(progress.aerobicMinutes)) min · \(strengthDaysLabel(progress.strengthDays))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("\(displayedMinutes(progress.aerobicMinutes)) min")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else {
            progressCaption
            Spacer(minLength: 0)
            aerobicMetric(progress)
            if progress.strengthTargetDays > 0 {
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text("Strength")
                        .font(.caption)
                    Spacer(minLength: 2)
                    Text("\(progress.strengthDays)/\(progress.strengthTargetDays)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                    if progress.strengthTargetDays <= 4 {
                        ForEach(0..<progress.strengthTargetDays, id: \.self) { day in
                            Circle()
                                .fill(day < progress.strengthDays ? blue : Color.secondary.opacity(0.25))
                                .frame(width: 5, height: 5)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private func medium(_ progress: WidgetProgressSnapshot) -> some View {
        if targetsMet(progress) {
            if entry.showsSavedActivity {
                caption("Saved activity")
            } else {
                Label("Targets met", systemImage: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(green)
            }
            Text("You’ve done enough.")
                .font(.title3.bold())
                .fontWidth(.condensed)
        } else {
            progressCaption
        }

        Spacer(minLength: 0)
        HStack(alignment: .top, spacing: 12) {
            aerobicMetric(progress)
            if progress.strengthTargetDays > 0 {
                Divider()
                metric(
                    title: "Strength",
                    value: Double(progress.strengthDays),
                    target: Double(progress.strengthTargetDays),
                    targetLabel: Text("/ \(strengthDaysLabel(progress.strengthTargetDays))"),
                    metLabel: "Strength met"
                )
            }
        }

        if !targetsMet(progress) {
            Spacer(minLength: 0)
            remainingLabel(progress)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }
    
    private var progressCaption: some View {
        caption(entry.showsSavedActivity ? "Saved activity" : "Last 7 days")
    }

    private func caption(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .textCase(.uppercase)
            .tracking(1)
            .foregroundStyle(.secondary)
    }

    private func aerobicMetric(_ progress: WidgetProgressSnapshot) -> some View {
        metric(
            title: "Aerobic",
            value: progress.aerobicMinutes,
            target: progress.aerobicTargetMinutes,
            targetLabel: Text("/ \(displayedMinutes(progress.aerobicTargetMinutes)) min"),
            metLabel: "Aerobic met"
        )
    }

    private func metric(
        title: LocalizedStringKey,
        value: Double,
        target: Double,
        targetLabel: Text,
        metLabel: LocalizedStringKey
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(displayedMinutes(value), format: .number)
                    .font(.system(size: 34, weight: .bold))
                    .fontWidth(.condensed)
                    .monospacedDigit()
                targetLabel
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            if value >= target {
                Label(metLabel, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(green)
                    .font(.caption)
            } else {
                ProgressView(value: max(0, value), total: target)
                    .tint(blue)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func targetsMet(_ progress: WidgetProgressSnapshot) -> Bool {
        progress.aerobicMinutes >= progress.aerobicTargetMinutes
            && progress.strengthDays >= progress.strengthTargetDays
    }

    private func displayedMinutes(_ minutes: Double) -> Int {
        Int(minutes.rounded())
    }

    private func strengthDaysLabel(_ days: Int) -> Text {
        days == 1 ? Text("1 day") : Text("\(days) days")
    }

    private func remainingLabel(_ progress: WidgetProgressSnapshot) -> Text {
        let minutes = Int(max(0, progress.aerobicTargetMinutes - progress.aerobicMinutes).rounded(.up))
        let days = max(0, progress.strengthTargetDays - progress.strengthDays)

        if minutes == 0 {
            return days == 1 ? Text("1 strength day to go") : Text("\(days) strength days to go")
        }

        if days == 0 {
            return Text("\(minutes) min to go")
        }

        return days == 1
            ? Text("\(minutes) min · 1 strength day to go")
            : Text("\(minutes) min · \(days) strength days to go")
    }
}
