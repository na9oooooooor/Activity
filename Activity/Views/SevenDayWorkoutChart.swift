import SwiftUI
import HealthKit

struct SevenDayWorkoutChart: View {
    let days: [ActivityStripDay]
    let timeZoneIdentifier: String

    @Environment(\.locale) private var locale
    @State private var selectedDay: Date?

    private let plotHeight: CGFloat = 108
    private let labelSpace: CGFloat = 20

    private var gridInterval: Double {
        let peak = days.map(\.moderateEquivalentMinutes).max() ?? 0
        let minimumInterval = max(15, peak) / 3
        let magnitude = pow(10, floor(log10(minimumInterval)))
        let steps = [1.0, 2.0, 2.5, 5.0, 10.0]

        return (steps.first { $0 * magnitude >= minimumInterval } ?? 10) * magnitude
    }

    private var maximumMinutes: Double { gridInterval * 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            chartPlot

            if let day = days.first(where: { $0.id == selectedDay }), day.hasData {
                dayDetails(day)
            }

            LazyVGrid(columns: [
                GridItem(.flexible(), alignment: .leading),
                GridItem(.flexible(), alignment: .leading)
            ], alignment: .leading, spacing: 8) {
                legend("Moderate", color: ActivityTheme.accent)
                legend("Vigorous counts ×2", color: ActivityTheme.caution)
                legend("Strength", color: ActivityTheme.accent, icon: "dumbbell.fill")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var chartPlot: some View {
        let interval = gridInterval
        let ticks = [interval * 2, interval]
        let rowHeight = plotHeight / 3

        return VStack(alignment: .leading, spacing: 4) {
            Text("Aerobic min")
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .trailing, spacing: 0) {
                    ForEach(ticks, id: \.self) { tick in
                        Text(minutes(tick))
                            .lineLimit(1)
                            .frame(height: rowHeight)
                    }
                }
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.top, labelSpace + rowHeight / 2)
                .accessibilityHidden(true)

                HStack(alignment: .top, spacing: 5) {
                    ForEach(days) { day in
                        dayButton(day)
                    }
                }
                .background(alignment: .top) {
                    Canvas { context, size in
                        let lines = Path { path in
                            for row in 1...2 {
                                let y = labelSpace + CGFloat(row) * rowHeight
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addLine(to: CGPoint(x: size.width, y: y))
                            }
                        }
                        context.stroke(lines, with: .color(ActivityTheme.divider.opacity(0.65)), lineWidth: 1)
                    }
                    .frame(height: plotHeight + labelSpace)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                }
            }
        }
    }

    private func dayButton(_ day: ActivityStripDay) -> some View {
        let selected = selectedDay == day.id

        return Button {
            selectedDay = selected ? nil : day.id
        } label: {
            VStack(spacing: 7) {
                VStack(spacing: 3) {
                    if day.moderateEquivalentMinutes > 0 {
                        Text(minutes(day.moderateEquivalentMinutes))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 3)
                            .background(ActivityTheme.surface, in: Capsule())
                    }

                    bar(day)
                        .frame(maxWidth: 34)
                }
                .frame(height: plotHeight + labelSpace, alignment: .bottom)

                workoutMarkers(day)
                    .frame(height: 22)

                Text(weekday(day, full: false))
                    .font(.caption.weight(.semibold))
                    .frame(width: 26, height: 23)
                    .background(
                        day.isToday ? ActivityTheme.accent.opacity(0.14) : Color.clear,
                        in: Capsule()
                    )
                    .overlay {
                        Capsule().strokeBorder(
                            selected ? Color.primary : Color.clear,
                            lineWidth: 1.5
                        )
                    }
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!day.hasData)
        .opacity(selectedDay == nil || selected ? 1 : 0.55)
        .accessibilityLabel(
            "\(weekday(day, full: true)), \(minutes(day.moderateEquivalentMinutes)) minutes counted, \(day.strengthWorkoutCount) strength workouts"
        )
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint("Shows workouts for this day")
    }

    @ViewBuilder
    private func bar(_ day: ActivityStripDay) -> some View {
        if !day.hasData {
            Capsule()
                .strokeBorder(ActivityTheme.divider, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                .frame(height: 8)
        } else if day.moderateEquivalentMinutes > 0 {
            let vigorousHeight = height(for: day.vigorousMinutes)

            VStack(spacing: 0) {
                if vigorousHeight > 0 {
                    ActivityTheme.caution.frame(height: vigorousHeight)
                    ActivityTheme.caution.frame(height: vigorousHeight)
                        .overlay(alignment: .top) {
                            ActivityTheme.surface.frame(height: min(1, vigorousHeight))
                        }
                }

                if day.moderateMinutes > 0 {
                    ActivityTheme.accent.frame(height: height(for: day.moderateMinutes))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
        } else {
            Capsule().fill(ActivityTheme.divider).frame(height: 2)
        }
    }



    private func workoutMarkers(_ day: ActivityStripDay) -> some View {
        let limit = 2 - min(2, day.strengthWorkoutCount)
        let aerobic = day.workouts.filter { $0.role.includesAerobic }

        return HStack(spacing: 2) {
            ForEach(aerobic.prefix(limit)) { workout in
                Image(systemName: symbol(for: workout))
                    .foregroundStyle(.secondary)
                    .frame(width: 15, height: 15)
                    .background(ActivityTheme.elevatedSurface, in: Circle())
            }

            if day.isStrengthDay {
                Image(systemName: "dumbbell.fill")
                    .foregroundStyle(.white)
                    .frame(width: 15, height: 15)
                    .background(ActivityTheme.accent, in: Circle())

                if day.strengthWorkoutCount > 1 {
                    Text("×\(day.strengthWorkoutCount)")
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
        }
        .font(.system(size: 9, weight: .semibold))
        .accessibilityHidden(true)
    }

    private func dayDetails(_ day: ActivityStripDay) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(weekday(day, full: true)).font(.headline)
                Spacer()
                Text("\(minutes(day.moderateEquivalentMinutes)) min counted")
                    .font(.subheadline.weight(.semibold))
            }

            if day.workouts.isEmpty {
                Text("No workouts recorded.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ForEach(day.workouts) { workout in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Label(definition(for: workout)?.title ?? AppLanguage.text("Workout"),
                          systemImage: symbol(for: workout))
                    Spacer(minLength: 4)
                    Text(workoutSummary(workout))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(14)
        .background(ActivityTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 12))
    }



    private func legend(_ title: LocalizedStringKey, color: Color, icon: String = "square.fill") -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: icon).foregroundStyle(color)
        }
    }

    private func height(for minutes: Double) -> CGFloat {
        plotHeight * CGFloat(minutes / maximumMinutes)
    }

    private func minutes(_ value: Double) -> String {
        if value > 0, value < 1 { return "<1" }
        return value.formatted(.number.precision(.fractionLength(0)).locale(locale))
    }

    private func weekday(_ day: ActivityStripDay, full: Bool) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        formatter.setLocalizedDateFormatFromTemplate(full ? "EEEE" : "EEEEE")
        return formatter.string(from: day.dayStart)
    }

    private func definition(for workout: ActivityStripWorkout) -> WorkoutTypeDefinition? {
        WorkoutTypeCatalog.definition(forRawValue: workout.activityTypeRawValue)
    }

    private func symbol(for workout: ActivityStripWorkout) -> String {
        if workout.role == .strength { return "dumbbell.fill" }

        switch definition(for: workout)?.activityType {
        case .running: return "figure.run"
        case .walking: return "figure.walk"
        case .cycling: return "bicycle"
        case .swimming: return "figure.pool.swim"
        default: return "figure.mixed.cardio"
        }
    }

    private func workoutSummary(_ workout: ActivityStripWorkout) -> String {
        let aerobic = AppLanguage.localized(
            "\(minutes(workout.moderateMinutes)) mod + \(minutes(workout.vigorousMinutes)) vig ×2"
        )
        let duration = AppLanguage.localized("\(minutes(workout.durationMinutes)) min")

        switch workout.role {
        case .aerobic: return aerobic
        case .both: return AppLanguage.localized("\(aerobic) · strength day")
        case .strength: return AppLanguage.localized("\(duration) · strength day")
        case .neither, .unknown: return AppLanguage.localized("\(duration) · not counted")
        }
    }
}
