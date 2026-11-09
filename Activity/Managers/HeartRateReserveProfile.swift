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
        ageAtWorkout: Int,
        restingHeartRate: Double,
        measuredMaximumHeartRate: Double? = nil
    ) {
        guard (18...120).contains(ageAtWorkout),
              restingHeartRate.isFinite,
              restingHeartRate > 0
        else {
            return nil
        }

        let maximum = measuredMaximumHeartRate
            ?? (208 - 0.7 * Double(ageAtWorkout))

        guard maximum.isFinite,
              maximum > restingHeartRate
        else {
            return nil
        }

        self.restingHeartRate = restingHeartRate
        self.maximumHeartRate = maximum
        self.maximumIsEstimated =
            measuredMaximumHeartRate == nil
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

        let band: RelativeIntensityBand

        if heartRate >= vigorousThreshold {
            band = .vigorous
        } else if heartRate >= moderateThreshold {
            band = .moderate
        } else {
            band = .belowModerate
        }

        return HeartRateReserveEstimate(
            reserveFraction: fraction,
            band: band,
            exceedsMaximum: heartRate > maximumHeartRate
        )
    }
}
