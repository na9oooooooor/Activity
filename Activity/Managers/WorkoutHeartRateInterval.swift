import Foundation
import HealthKit

nonisolated struct WorkoutHeartRateInterval: Sendable {
    let time: DateInterval
    let band: RelativeIntensityBand

    static func make(
        for workout: HKWorkout,
        profile: HeartRateReserveProfile?,
        samples: [WorkoutHeartRateSample]
    ) -> [WorkoutHeartRateInterval] {
        guard let profile, workout.startDate < workout.endDate else {
            return []
        }

        let periods = activePeriods(for: workout)
        let ordered = samples.sorted { $0.startDate < $1.startDate }

        return zip(ordered, ordered.dropFirst()).compactMap { first, second in
            let start = first.startDate
            let end = second.startDate
            let seconds = end.timeIntervalSince(start)

            guard seconds > 0, seconds <= 20,
                  periods.contains(where: { $0.start <= start && end <= $0.end }),
                  let firstEstimate = profile.estimate(for: first.beatsPerMinute),
                  let secondEstimate = profile.estimate(for: second.beatsPerMinute),
                  !firstEstimate.exceedsMaximum,
                  !secondEstimate.exceedsMaximum,
                  firstEstimate.band == secondEstimate.band
            else {
                return nil
            }

            return WorkoutHeartRateInterval(
                time: DateInterval(start: start, end: end),
                band: firstEstimate.band
            )
        }
    }

     static func activePeriods(for workout: HKWorkout) -> [DateInterval] {
        var periods: [DateInterval] = []
        var activeStart: Date? = workout.startDate

        let events = (workout.workoutEvents ?? []).sorted {
            $0.dateInterval.start < $1.dateInterval.start
        }

        for event in events {
            let date = event.dateInterval.start
            guard workout.startDate <= date, date <= workout.endDate else {
                continue
            }

            switch event.type {
            case .pause, .motionPaused:
                if let start = activeStart, start < date {
                    periods.append(DateInterval(start: start, end: date))
                }
                activeStart = nil

            case .resume, .motionResumed:
                if activeStart == nil {
                    activeStart = date
                }

            default:
                break
            }
        }

        if let start = activeStart, start < workout.endDate {
            periods.append(DateInterval(start: start, end: workout.endDate))
        }

        return periods
    }
}
