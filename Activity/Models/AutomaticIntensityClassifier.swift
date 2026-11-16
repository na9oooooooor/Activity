import Foundation

nonisolated struct WorkoutIntensitySegment: Codable, Sendable {
    let startOffset: TimeInterval
    var endOffset: TimeInterval
    let band: RelativeIntensityBand
}

struct AutomaticIntensityResult: Sendable {
    let moderateMinutes: Double?
    let vigorousMinutes: Double?
    let sourceRawValue: String
    var timelineData: Data? = nil
    var heartRateContextData: Data? = nil
    
    static let unavailable =
        AutomaticIntensityResult(
            moderateMinutes: nil,
            vigorousMinutes: nil,
            sourceRawValue: "unknown"
        )
}

enum AutomaticIntensityClassifier {
    static func classify(
        _ workout: HealthKitWorkoutValue
    ) -> AutomaticIntensityResult {
        let activeMinutes = workout.activePeriods.reduce(0.0) {
            $0 + $1.duration
        } / 60

        guard workout.recordedDurationMinutes.isFinite,
              workout.recordedDurationMinutes > 0,
              activeMinutes > 0
        else {
            return .unavailable
        }

        let duration = min(workout.recordedDurationMinutes, activeMinutes)
        let effort = workout.physicalEffortSamples.filter {
            $0.metabolicEquivalent.isFinite
                && $0.metabolicEquivalent >= 0
                && $0.startDate < $0.endDate
        }.sorted { $0.startDate < $1.startDate }
        let heartRate = workout.heartRateIntervals

        var dates = workout.activePeriods.flatMap { [$0.start, $0.end] }
        dates += effort.flatMap { [$0.startDate, $0.endDate] }
        dates += heartRate.flatMap { [$0.time.start, $0.time.end] }
        let boundaries = Set(dates).sorted()

        var effortIndex = 0
        var heartRateIndex = 0
        var moderateSeconds = 0.0
        var vigorousSeconds = 0.0
        var hasTimedEffort = false
        var usedHeartRate = false
        var timeline: [WorkoutIntensitySegment] = []

        for (start, end) in zip(boundaries, boundaries.dropFirst()) {
            guard workout.activePeriods.contains(where: {
                $0.start <= start && end <= $0.end
            }) else {
                continue
            }

            while effortIndex < effort.count,
                  effort[effortIndex].endDate <= start {
                effortIndex += 1
            }

            guard effortIndex < effort.count,
                  effort[effortIndex].startDate <= start
            else {
                continue
            }

            hasTimedEffort = true
            let met = effort[effortIndex].metabolicEquivalent
            let seconds = end.timeIntervalSince(start)

            while heartRateIndex < heartRate.count,
                  heartRate[heartRateIndex].time.end <= start {
                heartRateIndex += 1
            }
            

            let band: RelativeIntensityBand

            if met >= 2, heartRateIndex < heartRate.count,
               heartRate[heartRateIndex].time.start <= start {
                usedHeartRate = true
                let heartRateBand = heartRate[heartRateIndex].band

                if met >= 3 && heartRateBand == .belowModerate {
                    band = .moderate
                } else {
                    band = heartRateBand
                }
            } else if met >= 6 {
                band = .vigorous
            } else if met >= 3 {
                band = .moderate
            } else {
                band = .belowModerate
            }

            switch band {
            case .vigorous: vigorousSeconds += seconds
            case .moderate: moderateSeconds += seconds
            case .belowModerate: break
            }

            let startOffset = start.timeIntervalSince(workout.startDate)
            let endOffset = end.timeIntervalSince(workout.startDate)

            if let last = timeline.last,
               last.band == band, last.endOffset == startOffset {
                timeline[timeline.count - 1].endOffset = endOffset
            } else {
                timeline.append(WorkoutIntensitySegment(
                    startOffset: startOffset,
                    endOffset: endOffset,
                    band: band
                ))
            }
        }

        if hasTimedEffort {
            let scale = duration / activeMinutes

            return AutomaticIntensityResult(
                moderateMinutes: moderateSeconds * scale / 60,
                vigorousMinutes: vigorousSeconds * scale / 60,
                sourceRawValue: usedHeartRate ? "heartRateReserve" : "physicalEffort",
                timelineData: try? JSONEncoder().encode(timeline),
                heartRateContextData: usedHeartRate
                    ? workout.heartRateContext.flatMap {
                        try? JSONEncoder().encode($0)
                    }
                    : nil
            )
        }

        let average = classifyAverageMETs(
            workout.averageMETs,
            durationMinutes: duration
        )
        if average.moderateMinutes != nil || average.vigorousMinutes != nil {
            return average
        }

        return AutomaticIntensityResult(
            moderateMinutes: duration,
            vigorousMinutes: 0,
            sourceRawValue: "workoutDurationConservative"
        )
    }

    private static func classifyAverageMETs(
        _ averageMETs: Double?,
        durationMinutes: Double
    ) -> AutomaticIntensityResult {
        guard let averageMETs,
              averageMETs.isFinite,
              averageMETs >= 0,
              durationMinutes > 0
        else {
            return .unavailable
        }

        if averageMETs >= 6 {
            return AutomaticIntensityResult(
                moderateMinutes: 0,
                vigorousMinutes: durationMinutes,
                sourceRawValue: "averageMETs"
            )
        }

        if averageMETs >= 3 {
            return AutomaticIntensityResult(
                moderateMinutes: durationMinutes,
                vigorousMinutes: 0,
                sourceRawValue: "averageMETs"
            )
        }

        return AutomaticIntensityResult(
            moderateMinutes: 0,
            vigorousMinutes: 0,
            sourceRawValue: "averageMETs"
        )
    }
}
