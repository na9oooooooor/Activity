import Foundation

nonisolated enum RelativeIntensityBand: String, Codable, Sendable {
    case belowModerate
    case moderate
    case vigorous
}

nonisolated struct HeartRateReserveEstimate: Equatable, Sendable {
    let reserveFraction: Double
    let band: RelativeIntensityBand
    let exceedsMaximum: Bool
}

nonisolated struct HeartRateReserveProfile: Sendable {
    let restingHeartRate: Double
    let maximumHeartRate: Double
    let maximumIsEstimated: Bool

    var heartRateReserve: Double {
        maximumHeartRate - restingHeartRate
    }

    var moderateThreshold: Double {
        restingHeartRate + 0.40 * heartRateReserve
    }

    var vigorousThreshold: Double {
        restingHeartRate + 0.60 * heartRateReserve
    }

    init?(
        ageAtWorkout: Int?,
        restingHeartRate: Double,
        measuredMaximumHeartRate: Double? = nil
    ) {
        guard restingHeartRate.isFinite,
              restingHeartRate > 0
        else {
            return nil
        }

        let maximum: Double

        if let measuredMaximumHeartRate {
            maximum = measuredMaximumHeartRate
        } else {
            guard let ageAtWorkout,
                  (18...120).contains(ageAtWorkout)
            else {
                return nil
            }

            maximum = 208 - 0.7 * Double(ageAtWorkout)
        }

        guard maximum.isFinite,
              maximum > restingHeartRate
        else {
            return nil
        }

        self.restingHeartRate = restingHeartRate
        self.maximumHeartRate = maximum
        self.maximumIsEstimated = measuredMaximumHeartRate == nil
    }

    func estimate(
        for heartRate: Double
    ) -> HeartRateReserveEstimate? {
        guard heartRate.isFinite, heartRate > 0 else {
            return nil
        }

        let fraction =
            (heartRate - restingHeartRate) / heartRateReserve

        guard fraction.isFinite else {
            return nil
        }

        guard let thresholds = WorkoutHeartRateThresholds(
            moderateStart: moderateThreshold,
            vigorousStart: vigorousThreshold
        ),
        let band = thresholds.band(for: heartRate)
        else {
            return nil
        }

        return HeartRateReserveEstimate(
            reserveFraction: fraction,
            band: band,
            exceedsMaximum: heartRate > maximumHeartRate
        )
    }
}
