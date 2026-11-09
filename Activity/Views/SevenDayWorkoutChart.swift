import SwiftUI
import HealthKit

struct SevenDayWorkoutChart: View {
    let days: [ActivityStripDay]
    let aerobicTargetMinutes: Double
    let timeZoneIdentifier: String

    @Environment(\.locale) private var locale
    @State private var selectedDay: Date?

    private let plotHeight: CGFloat = 108
    private let labelSpace: CGFloat = 20

    private var dailyPace: Double { aerobicTargetMinutes / 7 }

    private var maximumMinutes: Double {
        max(1, dailyPace * 1.25, days.map(\.moderateEquivalentMinutes).max() ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 5) {
                ForEach(days) { day in
                    dayButton(day)
                }
            }
            .overlay(alignment: .top) {
                if days.contains(where: \.hasData), dailyPace > 0 {
                    paceLine
                        .offset(y: plotHeight + labelSpace - height(for: dailyPace))
                }
            }

            if let day = days.first(where: { $0.id == selectedDay }), day.hasData {
                dayDetails(day)
            }

            LazyVGrid(columns: [
                GridItem(.flexible(), alignment: .leading),
                GridItem(.flexible(), alignment: .leading)
            ], alignment: .leading, spacing: 8) {
                legend("Moderate", color: ActivityTheme.accent)
                legend("Vigorous counts ×2", color: ActivityTheme.caution)
                legend("Daily pace (goal ÷ 7)", color: ActivityTheme.accent, icon: "minus")
                legend("Strength", color: ActivityTheme.accent, icon: "dumbbell.fill")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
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
            .opacity(day.isToday ? 0.6 : 1)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay {
                if day.isToday {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(ActivityTheme.accent, lineWidth: 1)
                }
            }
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

    private var paceLine: some View {
        let tint = ActivityTheme.accent.opacity(0.55)

        return Canvas { context, size in
            let line = Path { path in
                path.move(to: CGPoint(x: 0, y: 1))
                path.addLine(to: CGPoint(x: size.width, y: 1))
            }
            context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .frame(height: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
