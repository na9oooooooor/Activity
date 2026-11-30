import SwiftUI

extension WorkoutIntensityPreferences {
    static let maximumHeartRateKey = "workoutMaximumHeartRate"
    static let maximumHeartRateRange = 60...260

    static var measuredMaximumHeartRate: Double? {
        let bpm = UserDefaults.standard.integer(forKey: maximumHeartRateKey)
        return maximumHeartRateRange.contains(bpm) ? Double(bpm) : nil
    }
}



