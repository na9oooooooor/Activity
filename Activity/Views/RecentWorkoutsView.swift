import SwiftUI
import SwiftData

struct RecentWorkoutsView: View {
    @Query(
        sort: \StoredWorkout.startDate,
        order: .reverse
    )
    private var allWorkouts:
        [StoredWorkout]
    
    private var workouts: [StoredWorkout] {
        allWorkouts.filter { $0.hiddenFromEnough != true }
    }
    
    let healthKit: HealthKitService
    let onWorkoutsChanged: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Query private var savedSettings: [AppSettings]
    @Query(sort: \DailyActivityRecord.dayStart, order: .reverse)
    private var dailyRecords: [DailyActivityRecord]
    @State private var showsCalendar = false
    @State private var selectedDay: Date?

    var body: some View {
        Group {
            if showsCalendar {
                calendarList
            } else if workouts.isEmpty {
                ContentUnavailableView(
                    "No Workouts",
                    systemImage:
                        "figure.walk",
                    description: Text(
                        """
                        Workouts imported from Apple Health \
                        and workouts you add will appear here.
                        """
                    )
                )
            } else {
                List {
                    workoutLinks(workouts)
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Workouts")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsCalendar.toggle()
                } label: {
                    Image(systemName: showsCalendar ? "list.bullet" : "calendar")
                }
                .accessibilityLabel(showsCalendar ? Text("Workout list") : Text("Workout calendar"))
            }

            ToolbarItem(
                placement: .topBarTrailing
            ) {
                NavigationLink {
                    ManualWorkoutEntryView(
                        healthKit: healthKit
                    ) {
                        onWorkoutsChanged()
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(
                    "Add workout"
                )
            }
        }
    }

    private var calendarList: some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = savedSettings.first
            .flatMap { TimeZone(identifier: $0.analysisTimeZoneIdentifier) } ?? .current

        let repository = ActivityRepository(modelContext: modelContext)
        let startHour = savedSettings.first?.activityDayStartHour ?? 0
        func activityDate(_ date: Date) -> Date {
            calendar.startOfDay(for: repository.activityDayStart(
                containing: date,
                calendar: calendar,
                startHour: startHour
            ))
        }

        let today = activityDate(AppRuntime.now)
        let day = min(selectedDay.map { calendar.startOfDay(for: $0) } ?? today, today)
        let workoutsByDay = Dictionary(grouping: workouts) { activityDate($0.startDate) }
        let dayWorkouts = workoutsByDay[day] ?? []
        let dateStyle = Date.FormatStyle(
            date: .complete, time: .omitted, locale: locale,
            calendar: calendar, timeZone: calendar.timeZone
        )

        return List {
            calendarMonth(day: day, today: today, calendar: calendar, workoutsByDay: workoutsByDay)
            monthlyTargetSummary(for: day, through: today, calendar: calendar)

            Section {
                if dayWorkouts.isEmpty {
                    Text("No workouts recorded.")
                        .foregroundStyle(.secondary)
                } else {
                    workoutLinks(dayWorkouts)
                }
            } header: {
                Text(day, format: dateStyle)
            }
        }
        .listStyle(.plain)
    }

    private func monthlyTargetSummary(
        for day: Date,
        through today: Date,
        calendar: Calendar
    ) -> some View {
        let count = monthlyTargetCount(for: day, through: today, calendar: calendar)

        return VStack(alignment: .leading, spacing: 6) {
            if let count {
                LabeledContent {
                    Text(count, format: .number)
                        .font(.headline.monospacedDigit())
                } label: {
                    Text("Times both targets reached")
                        .font(.headline)
                }
            } else {
                Text("Times both targets reached")
                    .font(.headline)
                Text("Not enough history")
                    .foregroundStyle(.secondary)
            }

            Text("Counts each new time your rolling 7-day totals meet both targets, based on your current targets and recorded activity.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    private func monthlyTargetCount(
        for day: Date,
        through today: Date,
        calendar: Calendar
    ) -> Int? {
        guard let month = calendar.dateInterval(of: .month, for: day),
              let lookback = calendar.date(byAdding: .day, value: -7, to: month.start),
              let dayRange = calendar.range(of: .day, in: .month, for: day)
        else { return nil }

        let recordsByDay = Dictionary(
            dailyRecords.lazy
                .filter { $0.dayStart >= lookback && $0.dayStart < month.end }
                .map { (calendar.startOfDay(for: $0.dayStart), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let targets = savedSettings.first?.activityTargets ?? .generalAdultGuidance

        func meetsTargets(_ records: ArraySlice<DailyActivityRecord>) -> Bool {
            let aerobicMinutes = records.reduce(0) { $0 + $1.guidelineModerateEquivalentMinutes }
            let strengthDays = records.filter(\.isStrengthDay).count
            return aerobicMinutes >= targets.aerobicMinimumMinutes
                && strengthDays >= targets.strengthMinimumDays
        }

        var count = 0
        var comparedAtLeastOneDay = false

        for offset in 0..<dayRange.count {
            guard let date = calendar.date(byAdding: .day, value: offset, to: month.start) else { continue }
            let activityDate = calendar.startOfDay(for: date)
            guard activityDate <= today else { break }

            let window = (-7...0).compactMap { offset -> DailyActivityRecord? in
                guard let date = calendar.date(byAdding: .day, value: offset, to: activityDate) else { return nil }
                return recordsByDay[calendar.startOfDay(for: date)]
            }
            guard window.count == 8 else { continue }

            comparedAtLeastOneDay = true
            if !meetsTargets(window.dropLast()), meetsTargets(window.dropFirst()) {
                count += 1
            }
        }

        return comparedAtLeastOneDay ? count : nil
    }


    
    private func calendarMonth(
        day: Date,
        today: Date,
        calendar: Calendar,
        workoutsByDay: [Date: [StoredWorkout]]
    ) -> some View {
        let month = calendar.dateInterval(of: .month, for: day)?.start ?? day
        let earliestDay = workoutsByDay.keys.min() ?? today
        let firstMonth = calendar.dateInterval(of: .month, for: earliestDay)?.start ?? earliestDay
        let offset = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let dayCount = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        let dates = (0..<dayCount).compactMap {
            calendar.date(byAdding: .day, value: $0, to: month).map { calendar.startOfDay(for: $0) }
        }
        let headings = calendar.shortStandaloneWeekdaySymbols
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        let dateStyle = Date.FormatStyle(
            date: .complete, time: .omitted, locale: locale,
            calendar: calendar, timeZone: calendar.timeZone
        )

        let monthStyle = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .month(.wide).year()

        return VStack(spacing: 12) {
            HStack {
                Button {
                    selectedDay = calendar.date(byAdding: .month, value: -1, to: month)
                } label: {
                    Image(systemName: "chevron.backward")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(month <= firstMonth)
                .accessibilityLabel("Previous month")

                Spacer()

                Text(month, format: monthStyle)
                    .font(.headline)
                    .multilineTextAlignment(.center)

                Spacer()

                Button {
                    selectedDay = calendar.date(byAdding: .month, value: 1, to: month)
                } label: {
                    Image(systemName: "chevron.forward")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(calendar.isDate(month, equalTo: today, toGranularity: .month))
                .accessibilityLabel("Next month")
            }

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(0..<7, id: \.self) { index in
                    Text(headings[(calendar.firstWeekday - 1 + index) % 7])
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }

                ForEach(0..<offset, id: \.self) { _ in
                    Color.clear.frame(height: 44)
                        .accessibilityHidden(true)
                }

                ForEach(dates, id: \.self) { date in
                    let hasWorkouts = workoutsByDay[date] != nil

                    Button {
                        selectedDay = date
                    } label: {
                        VStack(spacing: 3) {
                            Text(calendar.component(.day, from: date), format: .number)
                                .font(.subheadline.weight(date == day ? .bold : .regular))

                            Circle()
                                .fill(hasWorkouts ? ActivityTheme.accent : Color.clear)
                                .frame(width: 5, height: 5)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            date == day ? ActivityTheme.accent.opacity(0.16) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(date > today)
                    .accessibilityLabel(Text(date, format: dateStyle))
                    .accessibilityValue(hasWorkouts ? Text("Workouts") : Text("No workouts"))
                    .accessibilityAddTraits(date == day ? .isSelected : [])
                }
            }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 8)
    }

    private func workoutLinks(_ items: [StoredWorkout]) -> some View {
        ForEach(items, id: \.healthKitUUID) { workout in
            NavigationLink {
                WorkoutDetailView(
                    workout: workout,
                    healthKit: healthKit,
                    onDeleted: onWorkoutsChanged
                )
            } label: {
                workoutRow(workout)
                    .foregroundStyle(.primary)
            }
        }
    }



    private func workoutRow(
        _ workout: StoredWorkout
    ) -> some View {
        VStack(
            alignment: .leading,
            spacing: 8
        ) {
            HStack {
                Text(workoutTitle(workout))
                    .font(.headline)

                Spacer()

                Text(
                    "\(formattedDuration(workout)) min"
                )
                .font(.headline)
                .fontWidth(.condensed)
            }

            Text(
                workout.startDate.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(AppLanguage.currentLocale))
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Text(workout.workoutRole.title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .padding(
                        .horizontal,
                        9
                    )
                    .padding(
                        .vertical,
                        5
                    )
                    .background(
                        roleTint(
                            workout.workoutRole
                        )
                        .opacity(0.12),
                        in: Capsule()
                    )
                    .foregroundStyle(
                        roleTint(
                            workout.workoutRole
                        )
                    )

                Spacer()

                Text(sourceText(workout))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(
            children: .combine
        )
    }

    private func workoutTitle(
        _ workout: StoredWorkout
    ) -> String {
        WorkoutTypeCatalog.definition(
            forRawValue:
                workout.activityTypeRawValue
        )?.title
        ?? AppLanguage.text("Workout")
    }

    private func formattedDuration(
        _ workout: StoredWorkout
    ) -> Int {
        max(
            0,
            Int(
                workout.durationMinutes
                    .rounded()
            )
        )
    }

    private func sourceText(
        _ workout: StoredWorkout
    ) -> String {
        if isCreatedByThisApp(workout) {
            return AppLanguage.localized("Added here")
        }

        return workout.sourceName
    }

    private func isCreatedByThisApp(
        _ workout: StoredWorkout
    ) -> Bool {
        let appBundleIdentifier =
            Bundle.main.bundleIdentifier

        return workout
            .sourceBundleIdentifier
            == appBundleIdentifier
            || workout
                .sourceBundleIdentifier
                == "activity.manual"
    }

    private func roleTint(
        _ role: WorkoutRole
    ) -> Color {
        switch role {
        case .aerobic:
            return .blue

        case .strength:
            return .orange

        case .both:
            return .green

        case .neither:
            return .secondary

        case .unknown:
            return .secondary
        }
    }
}
