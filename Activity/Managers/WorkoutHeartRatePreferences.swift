import Foundation

nonisolated enum WorkoutHeartRateMode: String, CaseIterable, Identifiable {
    case automatic
    case customHeartRates
    case customThresholds

    var id: String { rawValue }
}

extension WorkoutIntensityPreferences {
    static let heartRateModeKey = "workoutHeartRateMode"
    static let restingHeartRateKey = "workoutRestingHeartRate"
    static let moderateStartKey = "workoutModerateHeartRateStart"
    static let vigorousStartKey = "workoutVigorousHeartRateStart"

    static var heartRateMode: WorkoutHeartRateMode {
        if let rawValue = UserDefaults.standard.string(
            forKey: heartRateModeKey
        ),
        let mode = WorkoutHeartRateMode(rawValue: rawValue) {
            return mode
        }

        // Preserve maximum HR values saved before this update.
        return measuredMaximumHeartRate == nil
            ? .automatic
            : .customHeartRates
    }

    static var customRestingHeartRate: Double? {
        let bpm = UserDefaults.standard.double(
            forKey: restingHeartRateKey
        )

        guard bpm.isFinite, bpm > 0, bpm < 260 else {
            return nil
        }

        return bpm
    }

    static var customHeartRateThresholds: WorkoutHeartRateThresholds? {
        let moderate = UserDefaults.standard.double(
            forKey: moderateStartKey
        )
        let vigorous = UserDefaults.standard.double(
            forKey: vigorousStartKey
        )

        guard vigorous <= 260 else {
            return nil
        }

        return WorkoutHeartRateThresholds(
            moderateStart: moderate,
            vigorousStart: vigorous
        )
    }
}
