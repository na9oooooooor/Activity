import Foundation
import HealthKit

nonisolated struct WorkoutHeartRateInterval: Sendable {
    let time: DateInterval
    let band: RelativeIntensityBand

    static func make(
        for workout: HKWorkout,
        profile: HeartRateReserveProfile?,
        samples: [WorkoutHeartRateSample],
        customThresholds: WorkoutHeartRateThresholds? = nil
    ) -> [WorkoutHeartRateInterval] {
        let thresholds = customThresholds ?? profile.flatMap {
            WorkoutHeartRateThresholds(
                moderateStart: $0.moderateThreshold,
                vigorousStart: $0.vigorousThreshold
            )
        }

        guard let thresholds,
              workout.startDate < workout.endDate
        else {
            return []
        }

        let maximum = customThresholds == nil
            ? profile?.maximumHeartRate
            : nil

        let periods = activePeriods(for: workout)
        let ordered = samples.sorted { $0.startDate < $1.startDate }

        return zip(ordered, ordered.dropFirst()).compactMap { first, second in
            let start = first.startDate
            let end = second.startDate
            let seconds = end.timeIntervalSince(start)

            guard seconds > 0, seconds <= 20,
                  periods.contains(where: {
                      $0.start <= start && end <= $0.end
                  }),
                  let firstBand = thresholds.band(for: first.beatsPerMinute),
                  let secondBand = thresholds.band(for: second.beatsPerMinute),
                  firstBand == secondBand
            else {
                return nil
            }

            if let maximum,
               first.beatsPerMinute > maximum
                || second.beatsPerMinute > maximum {
                return nil
            }

            return WorkoutHeartRateInterval(
                time: DateInterval(start: start, end: end),
                band: firstBand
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
