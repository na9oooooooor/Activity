import Foundation

nonisolated struct WorkoutHeartRateContext: Codable, Sendable {
    let thresholds: WorkoutHeartRateThresholds
    let maximumHeartRate: Double?
    let restingHeartRate: Double?
    let maximumIsEstimated: Bool
    let restingHeartRateIsCustom: Bool

    init?(
        profile: HeartRateReserveProfile?,
        customThresholds: WorkoutHeartRateThresholds?,
        restingHeartRateIsCustom: Bool
    ) {
        guard let thresholds = customThresholds ?? profile.flatMap({
            WorkoutHeartRateThresholds(
                moderateStart: $0.moderateThreshold,
                vigorousStart: $0.vigorousThreshold
            )
        }) else {
            return nil
        }

        self.thresholds = thresholds

        if customThresholds != nil {
            maximumHeartRate = nil
            restingHeartRate = nil
            maximumIsEstimated = false
            self.restingHeartRateIsCustom = false
        } else {
            maximumHeartRate = profile?.maximumHeartRate
            restingHeartRate = profile?.restingHeartRate
            maximumIsEstimated = profile?.maximumIsEstimated ?? false
            self.restingHeartRateIsCustom = restingHeartRateIsCustom
        }
    }
}
