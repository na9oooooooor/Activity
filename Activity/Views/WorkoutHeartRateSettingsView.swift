import SwiftUI

@MainActor
struct WorkoutHeartRateSettingsView: View {
    let healthKit: HealthKitService
    let onSaved: () async -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var mode = WorkoutHeartRateMode.automatic
    @State private var maximum = ""
    @State private var resting = ""
    @State private var moderate = ""
    @State private var vigorous = ""
    @State private var automaticProfile: HeartRateReserveProfile?
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var hasLoaded = false
    @State private var initialValues: [String] = []
    
    private func enteredBPM(_ text: String) -> Double? {
        guard let value = Int(
            text.trimmingCharacters(in: .whitespacesAndNewlines)
        ),
        (1...260).contains(value)
        else {
            return nil
        }

        return Double(value)
    }

    private var customProfile: HeartRateReserveProfile? {
        guard let maximum = enteredBPM(maximum),
              maximum >= 60,
              let resting = enteredBPM(resting)
        else {
            return nil
        }

        return HeartRateReserveProfile(
            ageAtWorkout: nil,
            restingHeartRate: resting,
            measuredMaximumHeartRate: maximum
        )
    }

    private var previewProfile: HeartRateReserveProfile? {
        switch mode {
        case .automatic:
            return automaticProfile
        case .customHeartRates:
            return customProfile
        case .customThresholds:
            return nil
        }
    }

    private var thresholds: WorkoutHeartRateThresholds? {
        if mode == .customThresholds {
            guard let moderate = enteredBPM(moderate),
                  let vigorous = enteredBPM(vigorous)
            else {
                return nil
            }

            return WorkoutHeartRateThresholds(
                moderateStart: moderate,
                vigorousStart: vigorous
            )
        }

        guard let profile = previewProfile else {
            return nil
        }

        return WorkoutHeartRateThresholds(
            moderateStart: profile.moderateThreshold,
            vigorousStart: profile.vigorousThreshold
        )
    }

    private var draftValues: [String] {
        switch mode {
        case .automatic:
            return [mode.rawValue]
        case .customHeartRates:
            return [mode.rawValue, maximum, resting]
        case .customThresholds:
            return [mode.rawValue, moderate, vigorous]
        }
    }

    private var canSave: Bool {
        !isLoading
            && draftValues != initialValues
            && (mode == .automatic || thresholds != nil)
    }

    private var validationMessage: LocalizedStringResource? {
        guard !isLoading else { return nil }

        if mode == .customHeartRates && customProfile == nil {
            return "Enter both values. Maximum HR must be 60–260 bpm and higher than resting HR."
        }

        if mode == .customThresholds && thresholds == nil {
            return "Vigorous must start above moderate. Values must be between 1 and 260 bpm."
        }

        return nil
    }

    var body: some View {
        Form {
            Section {
                Picker("Calculation", selection: $mode) {
                    Text("Automatic HRR")
                        .tag(WorkoutHeartRateMode.automatic)
                    Text("Manual HRR")
                        .tag(WorkoutHeartRateMode.customHeartRates)
                    Text("Custom bpm")
                        .tag(WorkoutHeartRateMode.customThresholds)
                }
                .pickerStyle(.menu)

                if !isLoading,
                   mode == .automatic,
                   automaticProfile == nil {
                    Text("Automatic thresholds need your age and resting HR readings from at least three days in the previous 30 days.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if mode != .automatic {
                Section {
                    if mode == .customHeartRates {
                        bpmField(
                            "Maximum HR (bpm)",
                            placeholder: "190",
                            text: $maximum
                        )

                        bpmField(
                            "Resting HR (bpm)",
                            placeholder: "60",
                            text: $resting
                        )
                    } else {
                        bpmField(
                            "Moderate starts at (bpm)",
                            placeholder: "110",
                            text: $moderate
                        )

                        bpmField(
                            "Vigorous starts at (bpm)",
                            placeholder: "140",
                            text: $vigorous
                        )
                    }

                    if let message = validationMessage {
                        Text(AppLanguage.localized(message))
                            .font(.footnote)
                            .foregroundStyle(ActivityTheme.caution)
                    }
                }
            }

            if isLoading {
                Section("Preview") {
                    ProgressView("Reading Apple Health…")
                }
            } else if let thresholds {
                Section("Preview") {
                    HeartRateThresholdPreview(
                        thresholds: thresholds
                    )
                }
            }

            if let profile = previewProfile {
                Section {
                    DisclosureGroup("Heart-rate reserve (HRR)") {
                        LabeledContent(
                            mode == .automatic
                                ? AppLanguage.localized("Maximum HR (estimated)")
                                : AppLanguage.localized("Maximum HR (custom)")
                        ) {
                            bpmText(profile.maximumHeartRate)
                        }

                        LabeledContent(
                            mode == .automatic
                                ? AppLanguage.localized("Resting HR (Apple Health)")
                                : AppLanguage.localized("Resting HR (custom)")
                        ) {
                            bpmText(profile.restingHeartRate)
                        }

                        Text("Moderate starts at resting HR plus 40% of heart-rate reserve. Vigorous starts at resting HR plus 60%.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                     
                        Text("Enough estimates intensity from heart rate. A lab exercise test can measure oxygen use directly.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        
                        if mode == .automatic {
                            Text("Maximum HR uses 208 − 0.7 × age. Resting HR uses the average of daily readings from the previous 30 days.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                if mode != .automatic {
                    Button("Reset to automatic") {
                        mode = .automatic
                    }
                }
            } footer: {
                Text("Applies when workouts refresh. Per-workout adjustments take priority.")
            }
        }
        .disabled(isSaving || isLoading)
        .navigationTitle("Heart-rate thresholds")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    Task { await save() }
                }
                .disabled(!canSave || isSaving)
            }
        }
        .task {
            guard !hasLoaded else { return }
            await loadValues()
        }
    }

    private func bpmField(
        _ title: LocalizedStringKey,
        placeholder: String,
        text: Binding<String>
    ) -> some View {
        LabeledContent(title) {
            TextField(
                "",
                text: text,
                prompt: Text(verbatim: placeholder)
            )
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(width: 80)
            .accessibilityLabel(Text(title))
        }
    }

    private func bpmText(_ value: Double) -> some View {
        Text("\(value, format: .number.precision(.fractionLength(0...1))) bpm")
    }
    
    private func loadValues() async {
        mode = WorkoutIntensityPreferences.heartRateMode
        maximum = savedText(WorkoutIntensityPreferences.maximumHeartRateKey)
        resting = savedText(WorkoutIntensityPreferences.restingHeartRateKey)
        moderate = savedText(WorkoutIntensityPreferences.moderateStartKey)
        vigorous = savedText(WorkoutIntensityPreferences.vigorousStartKey)

        let profile = await healthKit.automaticHeartRateProfile()
        guard !Task.isCancelled else { return }

        automaticProfile = profile

        if let profile {
            if maximum.isEmpty {
                maximum = String(Int(profile.maximumHeartRate.rounded()))
            }

            if resting.isEmpty {
                resting = String(Int(profile.restingHeartRate.rounded()))
            }
        }

        let startingProfile = mode == .customHeartRates
            ? customProfile ?? automaticProfile
            : automaticProfile

        if let startingProfile {
            if moderate.isEmpty {
                moderate = String(
                    Int(startingProfile.moderateThreshold.rounded(.up))
                )
            }

            if vigorous.isEmpty {
                vigorous = String(
                    Int(startingProfile.vigorousThreshold.rounded(.up))
                )
            }
        }

        initialValues = draftValues
        hasLoaded = true
        isLoading = false
    }

    private func savedText(_ key: String) -> String {
        let value = UserDefaults.standard.integer(forKey: key)
        return value > 0 ? String(value) : ""
    }

    private func save() async {
        guard canSave, !isSaving else { return }
        isSaving = true

        let defaults = UserDefaults.standard

        switch mode {
        case .automatic:
            defaults.removeObject(forKey: WorkoutIntensityPreferences.maximumHeartRateKey)
            defaults.removeObject(forKey: WorkoutIntensityPreferences.restingHeartRateKey)
            defaults.removeObject(forKey: WorkoutIntensityPreferences.moderateStartKey)
            defaults.removeObject(forKey: WorkoutIntensityPreferences.vigorousStartKey)

        case .customHeartRates:
            defaults.set(Int(enteredBPM(maximum)!), forKey: WorkoutIntensityPreferences.maximumHeartRateKey)
            defaults.set(Int(enteredBPM(resting)!), forKey: WorkoutIntensityPreferences.restingHeartRateKey)

        case .customThresholds:
            defaults.set(Int(enteredBPM(moderate)!), forKey: WorkoutIntensityPreferences.moderateStartKey)
            defaults.set(Int(enteredBPM(vigorous)!), forKey: WorkoutIntensityPreferences.vigorousStartKey)
        }

        defaults.set(
            mode.rawValue,
            forKey: WorkoutIntensityPreferences.heartRateModeKey
        )

        dismiss()
        await onSaved()
        isSaving = false
    }
}
