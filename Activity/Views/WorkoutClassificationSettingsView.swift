import SwiftUI
import SwiftData

struct WorkoutClassificationSettingsView: View {
    @Environment(\.modelContext)
    
    private var modelContext

    @Query(
        sort:
            \WorkoutRolePreference
                .activityTypeRawValue
    )
    private var preferences:
        [WorkoutRolePreference]

    @Query
    private var storedWorkouts:
        [StoredWorkout]
    
    let onChange: () -> Void

    init(
        onChange:
            @escaping () -> Void = {}
    ) {
        self.onChange = onChange
    }

    @State private var searchText = ""
    @State private var errorMessage: String?
    @State private var isShowingError = false
    @State private var
        isShowingResetConfirmation = false

    private var recordedTypeValues: Set<Int> {
        Set(
            storedWorkouts.map(
                \.activityTypeRawValue
            )
        )
    }

    private var matchingDefinitions:
        [WorkoutTypeDefinition] {
        guard !searchText.isEmpty else {
            return WorkoutTypeCatalog.all
        }

        return WorkoutTypeCatalog.all.filter {
            definition in

            definition.title
                .localizedCaseInsensitiveContains(
                    searchText
                )
        }
    }

    private var recordedDefinitions:
        [WorkoutTypeDefinition] {
        matchingDefinitions.filter {
            recordedTypeValues.contains(
                $0.activityTypeRawValue
            )
        }
    }

    private var remainingDefinitions:
        [WorkoutTypeDefinition] {
        matchingDefinitions.filter {
            !recordedTypeValues.contains(
                $0.activityTypeRawValue
            )
        }
    }

    var body: some View {
        List {
            if !unrecognizedRecordedTypeValues.isEmpty {
                Section("New or Unrecognized Types") {
                    ForEach(
                        unrecognizedRecordedTypeValues,
                        id: \.self
                    ) { rawValue in
                        unrecognizedClassificationRow(
                            rawValue: rawValue
                        )
                    }
                }
            }
            if !recordedDefinitions.isEmpty {
                Section("In Your History") {
                    ForEach(recordedDefinitions) {
                        definition in

                        classificationRow(
                            for: definition
                        )
                    }
                }
            }
            Section {
                Text(
                    """
                    Every workout type is customizable. Tap a workout to choose \
                    whether it contributes aerobic activity, strength, both, \
                    or neither.
                    """
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            
            Section("All Workout Types") {
                ForEach(remainingDefinitions) {
                    definition in

                    classificationRow(
                        for: definition
                    )
                }
            }
            
            Section {
                Button(
                    "Reset All to App Defaults",
                    role: .destructive
                ) {
                    isShowingResetConfirmation =
                        true
                }
                .disabled(preferences.isEmpty)
            } footer: {
                Text(
                    """
                    Removes all workout-type overrides and restores \
                    the classifications supplied by the app.
                    """
                )
            }

            Section {
                Text(
                    """
                    Choose whether each workout type can count toward aerobic minutes, strength days, or both. “Don’t count” keeps those workouts in your history and excludes them from both targets.
                    """
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Workout Types")
        .searchable(
            text: $searchText,
            prompt: "Search workouts"
        )
        
        .confirmationDialog(
            "Reset all workout types?",
            isPresented:
                $isShowingResetConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                "Reset All",
                role: .destructive
            ) {
                resetAllPreferences()
            }

            Button(
                "Cancel",
                role: .cancel
            ) {}
        } message: {
            Text(
                """
                Every workout type will return to the \
                classification supplied by the app.
                """
            )
        }
        
        .alert(
            "Couldn’t Save",
            isPresented: $isShowingError
        ) {
            Button("OK") {
                errorMessage = nil
            }
        } message: {
            Text(
                errorMessage
                    ?? "An unknown error occurred."
            )
        }
    }

    @ViewBuilder
    private func classificationRow(
        for definition: WorkoutTypeDefinition
    ) -> some View {
        let preference = preference(
            for: definition.activityTypeRawValue
        )

        let effectiveRole =
            preference?.workoutRole
            ?? definition.defaultRole

        Menu {
            Button {
                updatePreference(
                    for: definition,
                    role: nil
                )
            } label: {
                menuLabel(
                    title:
                        AppLanguage.localized("Use Default (\(definition.defaultRole.title))"),
                    selected: preference == nil
                )
            }

            Divider()

            ForEach(
                WorkoutRole.userChoices,
                id: \.self
            ) { role in
                Button {
                    updatePreference(
                        for: definition,
                        role: role
                    )
                } label: {
                    menuLabel(
                        title: role.title,
                        selected:
                            preference?.workoutRole
                                == role
                    )
                }
            }
        } label: {
            VStack(
                alignment: .leading,
                spacing: 7
            ) {
                HStack(
                    alignment: .firstTextBaseline,
                    spacing: 12
                ) {
                    Text(definition.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 12)

                    Image(
                        systemName:
                            "chevron.up.chevron.down"
                    )
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                }

                HStack(spacing: 7) {
                    Text(effectiveRole.title)
                        .font(
                            .subheadline.weight(
                                .semibold
                            )
                        )
                        .foregroundStyle(
                            ActivityTheme.accent
                        )

                    Text("•")
                        .foregroundStyle(.tertiary)

                    Text(
                        preference == nil
                            ? "App default"
                            : "Customized"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 5)
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel(definition.title)
        .accessibilityValue(
            "\(effectiveRole.title), \(preference == nil ? "app default" : "customized")"
        )
    }
    @ViewBuilder
    private func unrecognizedClassificationRow(
        rawValue: Int
    ) -> some View {
        let preference = preference(
            for: rawValue
        )

        let effectiveRole =
            preference?.workoutRole ?? .neither

        Menu {
            Button {
                updatePreference(
                    activityTypeRawValue: rawValue,
                    role: nil
                )
            } label: {
                menuLabel(
                    title: "Use Default (Not counted)",
                    selected: preference == nil
                )
            }

            Divider()

            ForEach(
                WorkoutRole.userChoices,
                id: \.self
            ) { role in
                Button {
                    updatePreference(
                        activityTypeRawValue:
                            rawValue,
                        role: role
                    )
                } label: {
                    menuLabel(
                        title: role.title,
                        selected:
                            preference?.workoutRole
                                == role
                    )
                }
            }
        } label: {
            HStack(spacing: 12) {
                VStack(
                    alignment: .leading,
                    spacing: 3
                ) {
                    Text("New Workout Type")

                    Text("HealthKit code \(rawValue)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(effectiveRole.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Image(
                    systemName:
                        "chevron.up.chevron.down"
                )
                .font(.caption)
                .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
    }
    
    @ViewBuilder
    private func menuLabel(
        title: String,
        selected: Bool
    ) -> some View {
        if selected {
            Label(
                LocalizedStringKey(title),
                systemImage: "checkmark"
            )
        } else {
            Text(LocalizedStringKey(title))
        }
    }

    private func preference(
        for activityTypeRawValue: Int
    ) -> WorkoutRolePreference? {
        preferences.first {
            $0.activityTypeRawValue
                == activityTypeRawValue
        }
    }

    private func updatePreference(
        for definition: WorkoutTypeDefinition,
        role: WorkoutRole?
    ) {
        updatePreference(
            activityTypeRawValue:
                definition.activityTypeRawValue,
            role: role
        )
    }

    private func updatePreference(
        activityTypeRawValue: Int,
        role: WorkoutRole?
    ) {
        do {
            let repository =
                ActivityRepository(
                    modelContext: modelContext
                )

            try repository
                .setWorkoutRolePreference(
                    activityTypeRawValue:
                        activityTypeRawValue,
                    role: role
                )

            onChange()
        } catch {
            errorMessage =
                error.localizedDescription

            isShowingError = true
        }
    }
    
    private func resetAllPreferences() {
        do {
            let repository =
                ActivityRepository(
                    modelContext: modelContext
                )

            try repository
                .resetAllWorkoutRolePreferences()

            onChange()
        } catch {
            errorMessage =
                error.localizedDescription

            isShowingError = true
        }
    }
    
    private var unrecognizedRecordedTypeValues:
        [Int] {
        recordedTypeValues
            .subtracting(
                WorkoutTypeCatalog.knownRawValues
            )
            .sorted()
    }
}

#Preview {
    NavigationStack {
        WorkoutClassificationSettingsView()
    }
    .modelContainer(
        for: [
            StoredWorkout.self,
            WorkoutRolePreference.self,
            DailyActivityRecord.self,
            StoredDailyCheckIn.self,
            AppSettings.self
        ],
        inMemory: true
    )
}
