import Foundation

nonisolated struct WorkoutHeartRateThresholds: Codable, Equatable, Sendable {
    let moderateStart: Double
    let vigorousStart: Double

    init?(
        moderateStart: Double,
        vigorousStart: Double
    ) {
        guard moderateStart.isFinite,
              vigorousStart.isFinite,
              moderateStart > 0,
              vigorousStart > moderateStart
        else {
            return nil
        }

        self.moderateStart = moderateStart
        self.vigorousStart = vigorousStart
    }

    func band(
        for heartRate: Double
    ) -> RelativeIntensityBand? {
        guard heartRate.isFinite, heartRate > 0 else {
            return nil
        }

        if heartRate >= vigorousStart {
            return .vigorous
        }

        if heartRate >= moderateStart {
            return .moderate
        }

        return .belowModerate
    }
}
