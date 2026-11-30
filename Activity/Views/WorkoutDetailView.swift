import SwiftUI
import SwiftData

struct WorkoutDetailView: View {
    @Environment(\.dismiss)
    private var dismiss

    @Environment(\.modelContext)
    private var modelContext

    let workout: StoredWorkout
    let healthKit: HealthKitService
    let onDeleted: () -> Void

    @State private var showingDeleteConfirmation = false
    @State private var showingIntensityEditor = false
    @State private var isRestoringIntensity = false
    @State private var isDeleting = false

    @State private var errorMessage = ""
    @State private var showingError = false

    private var title: String {
        WorkoutTypeCatalog.definition(
            forRawValue: workout.activityTypeRawValue
        )?.title ?? AppLanguage.text("Workout")
    }

    private var wasCreatedByThisApp: Bool {
        let bundleIdentifier = Bundle.main.bundleIdentifier
        return workout.sourceBundleIdentifier == bundleIdentifier || workout.sourceBundleIdentifier == "activity.manual"
    }

    private var currentIntensity: WorkoutIntensityChoice {
        let moderate = workout.moderateMinutes ?? 0
        let vigorous = workout.vigorousMinutes ?? 0

        if moderate > 0 && vigorous > 0 { return .mixed }
        if vigorous > 0 { return .vigorous }
        if moderate > 0 { return .moderate }
        return .light
    }

    private var intensitySourceText: String {
        switch workout.intensitySourceRawValue {
        case "userReviewed":
            return AppLanguage.localized("Adjusted by you.")
        case "heartRateReserve":
            return AppLanguage.localized("Estimated from heart-rate thresholds.")
        case "physicalEffort":
            return AppLanguage.localized("Detected from Apple Watch effort.")
        case "averageMETs":
            return AppLanguage.localized("Detected from workout intensity.")
        case "workoutDurationConservative":
            return AppLanguage.localized("Moderate fallback.")
        case "manualEntry":
            return AppLanguage.localized("Selected when added.")
        default:
            return AppLanguage.localized("Estimated automatically.")
        }
    }

    private var moderateEquivalentMinutes: Double {
        (workout.moderateMinutes ?? 0) + (2 * (workout.vigorousMinutes ?? 0))
    }
    
    private var notCountedMinutes:
        Double {

        let qualifyingMinutes =
            (workout.moderateMinutes ?? 0)
            + (workout.vigorousMinutes ?? 0)

        return max(
            0,
            workout.durationMinutes
                - qualifyingMinutes
        )
    }

    private var workoutHeader: some View {
        HStack(spacing: 14) {
            Image(systemName: workout.workoutRole.includesAerobic
                  ? "figure.run" : "dumbbell")
                .font(.title2.weight(.semibold))
                .foregroundStyle(ActivityTheme.accent)
                .frame(width: 52, height: 52)
                .background(
                    ActivityTheme.accent.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 16)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.largeTitle.bold())
                    .fontWidth(.condensed)

                Text("\(workout.startDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.currentLocale))) · \(workout.startDate.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppLanguage.currentLocale))) · \(formatted(workout.durationMinutes)) min")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var aerobicCreditCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                ActivitySectionLabel(title: AppLanguage.localized("Counts toward aerobic"))
                Spacer()
                Text("of \(formatted(workout.durationMinutes)) min")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(formatted(moderateEquivalentMinutes))
                    .font(ActivityTheme.heroFont)
                    .fontWidth(.condensed)
                    .monospacedDigit()

                Text("moderate-equivalent min")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            aerobicDurationBar

            VStack(spacing: 10) {
                creditRow("Vigorous", minutes: workout.vigorousMinutes ?? 0,
                          color: ActivityTheme.caution, multiplier: "×2")
                ActivityDivider()
                creditRow("Moderate", minutes: workout.moderateMinutes ?? 0,
                          color: ActivityTheme.accent)
                ActivityDivider()
                creditRow("Not counted", minutes: notCountedMinutes,
                          color: ActivityTheme.divider)
            }

            Button {
                showingIntensityEditor = true
            } label: {
                HStack {
                    Text("Adjust Intensity")
                    Spacer()
                    Text(currentIntensity.title)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(14)
                .background(
                    ActivityTheme.elevatedSurface,
                    in: RoundedRectangle(cornerRadius: 12)
                )
            }
            .buttonStyle(.plain)
            .disabled(isRestoringIntensity)

            if workout.intensitySourceRawValue == "userReviewed",
               workout.workoutRoleSource != .manualEntry {
                Button(isRestoringIntensity ? "Restoring…" : "Use Automatic Detection") {
                    Task { await restoreAutomaticIntensity() }
                }
                .font(.subheadline.weight(.semibold))
                .disabled(isRestoringIntensity)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(intensitySourceText)
                    .fontWeight(.semibold)

                Text("Light, resting, or unavailable periods don’t count. Vigorous minutes count twice.")
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)
        }
        .activityCard()
    }

    private var aerobicDurationBar: some View {
        let vigorous = workout.vigorousMinutes ?? 0
        let moderate = workout.moderateMinutes ?? 0
        let total = max(1, vigorous + moderate + notCountedMinutes)

        return GeometryReader { geometry in
            HStack(spacing: 0) {
                ActivityTheme.caution
                    .frame(width: geometry.size.width * CGFloat(vigorous / total))
                ActivityTheme.accent
                    .frame(width: geometry.size.width * CGFloat(moderate / total))
            }
        }
        .frame(height: 10)
        .background(ActivityTheme.elevatedSurface)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private func creditRow(
        _ title: LocalizedStringKey,
        minutes: Double,
        color: Color,
        multiplier: String? = nil
    ) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)

            Text(title)
            Spacer()

            if let multiplier {
                Text(multiplier)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Text("\(formatted(minutes)) min")
                .fontWeight(.semibold)
                .monospacedDigit()
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                workoutHeader

                if workout.workoutRole.includesAerobic {
                    aerobicCreditCard
                }

                VStack(spacing: 14) {
                    LabeledContent("Classification", value: workout.workoutRole.title)
                    ActivityDivider()
                    LabeledContent("Strength day") {
                        Text(workout.countsTowardStrength ? "Yes" : "No")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(ActivityTheme.elevatedSurface, in: Capsule())
                    }
                }
                .activityCard()

                if workout.workoutRole.includesAerobic,
                   let data = workout.intensityTimelineData,
                   let segments = try? JSONDecoder().decode(
                       [WorkoutIntensitySegment].self, from: data
                   ),
                   !segments.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        ActivitySectionLabel(title: AppLanguage.localized("Detected intensity"))

                        WorkoutIntensityTimelineView(
                            segments: segments,
                            elapsedMinutes: workout.endDate.timeIntervalSince(workout.startDate) / 60
                        )

                        Text("Gaps show pauses or periods without enough data.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        if workout.intensitySourceRawValue == "userReviewed" {
                            Text("Your adjustment sets the credited minutes above.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .activityCard()
                }
                if workout.workoutRole.includesAerobic,
                   let data = workout.heartRateContextData,
                   let context = try? JSONDecoder().decode(
                       WorkoutHeartRateContext.self,
                       from: data
                   ) {
                    WorkoutHeartRateContextView(
                        context: context,
                        isAdjusted: workout.intensitySourceRawValue == "userReviewed"
                    )
                }
                LabeledContent(
                    "Recorded by",
                    value: wasCreatedByThisApp ? "Enough" : workout.sourceName
                )
                .activityCard()

                Text(wasCreatedByThisApp
                     ? "This workout was added through Enough and is also stored in Apple Health."
                     : "This workout is managed by \(workout.sourceName). You can remove it from that app or from Apple Health.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, ActivityTheme.cardPadding)

                Button(
                    wasCreatedByThisApp ? "Delete Workout" : "Remove from Enough",
                    role: .destructive
                ) {
                    showingDeleteConfirmation = true
                }
                .disabled(isDeleting || isRestoringIntensity)
            }
            .padding(ActivityTheme.pagePadding)
        }
        .background(ActivityTheme.background.ignoresSafeArea())
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingIntensityEditor) {
            WorkoutIntensityEditor(
                durationMinutes: workout.durationMinutes,
                initialIntensity: currentIntensity,
                initialVigorousMinutes: workout.vigorousMinutes ?? workout.durationMinutes / 2
            ) { intensity, vigorousMinutes in
                saveIntensity(intensity, vigorousMinutes: vigorousMinutes)
            }
        }
        .confirmationDialog(
            wasCreatedByThisApp ? "Delete this workout?" : "Remove from Enough?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                wasCreatedByThisApp ? "Delete from Enough and Health" : "Remove from Enough",
                role: .destructive
            ) {
                Task { await deleteWorkout() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(wasCreatedByThisApp
                 ? "This removes the workout from Enough and Apple Health."
                 : "This removes the workout from Enough’s history and totals. It stays in Apple Health.")
        }
        .alert(
            "Couldn’t Update Workout",
            isPresented: $showingError
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    @MainActor
    private func deleteWorkout() async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }

        do {
            let repository = ActivityRepository(modelContext: modelContext)

            if wasCreatedByThisApp {
                try await healthKit.deleteManualWorkout(
                    healthKitUUID: workout.healthKitUUID
                )
                try repository.deleteStoredWorkout(workout)
            } else {
                try repository.hideWorkoutFromEnough(workout)
            }

            onDeleted()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }

    private func restoreAutomaticIntensity() async {
        guard !isRestoringIntensity else { return }
        isRestoringIntensity = true
        defer { isRestoringIntensity = false }

        do {
            guard let incoming = try await healthKit.fetchWorkout(
                healthKitUUID: workout.healthKitUUID
            ) else {
                errorMessage = AppLanguage.localized("This workout couldn’t be read from Apple Health.")
                showingError = true
                return
            }

            let repository = ActivityRepository(modelContext: modelContext)
            guard try repository.restoreAutomaticIntensity(
                for: workout,
                using: incoming
            ) else {
                errorMessage = AppLanguage.localized("Automatic intensity is unavailable for this workout.")
                showingError = true
                return
            }

            onDeleted()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }
    
    private func saveIntensity(
        _ intensity: WorkoutIntensityChoice,
        vigorousMinutes: Double
    ) {
        do {
            let repository = ActivityRepository(modelContext: modelContext)
            try repository.setWorkoutIntensityOverride(
                workout,
                intensity: intensity,
                mixedVigorousMinutes: vigorousMinutes
            )
            onDeleted()
        } catch {
            errorMessage = error.localizedDescription
            showingError = true
        }
    }

    private func formatted(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }

    private struct WorkoutIntensityEditor: View {
        @Environment(\.dismiss) private var dismiss

        let durationMinutes: Double
        let onSave: (WorkoutIntensityChoice, Double) -> Void

        @State private var intensity: WorkoutIntensityChoice
        @State private var vigorousMinutes: Double

        init(
            durationMinutes: Double,
            initialIntensity: WorkoutIntensityChoice,
            initialVigorousMinutes: Double,
            onSave: @escaping (WorkoutIntensityChoice, Double) -> Void
        ) {
            self.durationMinutes = max(0, durationMinutes)
            self.onSave = onSave
            _intensity = State(initialValue: initialIntensity)
            _vigorousMinutes = State(initialValue: min(max(0, initialVigorousMinutes), max(0, durationMinutes)))
        }

        var body: some View {
            NavigationStack {
                Form {
                    Section {
                        ForEach(WorkoutIntensityChoice.allCases) { choice in
                            let isSelected = intensity == choice

                            Button {
                                intensity = choice
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(choice.title)
                                            .font(.body.weight(.medium))

                                        Text(choice.guidance)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer(minLength: 0)

                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected ? ActivityTheme.accent : Color.secondary)
                                        .accessibilityHidden(true)
                                }
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    } header: {
                        Text("How hard did it feel?")
                    }


                    if intensity == .mixed {
                        Section("Mixed workout") {
                            Slider(
                                value: $vigorousMinutes,
                                in: 0...max(1, durationMinutes),
                                step: 1
                            )

                            LabeledContent(
                                "Vigorous",
                                value: AppLanguage.localized("\(formatted(vigorousMinutes)) min")
                            )

                            // Use a single-line string to avoid multiline interpolation issues
                            let moderate = max(0, durationMinutes - vigorousMinutes)
                            LabeledContent(
                                "Moderate",
                                value: AppLanguage.localized("\(formatted(moderate)) min")
                            )
                        }
                    }

                    Section {
                        Text(
                            """
                            Vigorous minutes count twice toward your aerobic target. This adjustment affects only this workout.
                            """
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("Adjust Intensity")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            onSave(intensity, vigorousMinutes)
                            dismiss()
                        }
                    }
                }
            }
            .presentationDetents([.large])
        }

        private func formatted(_ value: Double) -> String {
            value.formatted(.number.precision(.fractionLength(0)))
        }
    }
}
