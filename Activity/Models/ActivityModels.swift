import Foundation

enum DataCoverage: String, Codable, Sendable {
    case confirmed
    case partial
    case unavailable
}

enum RecordState: String, Codable, Sendable {
    case current
    case importing
    case stale
    case unavailable
}

enum WorkoutRole:
    String,
    Codable,
    Sendable,
    Hashable
{
    case unknown
    case aerobic
    case strength
    case both
    case neither

    static let userChoices: [WorkoutRole] = [
        .aerobic,
        .strength,
        .both,
        .neither
    ]

    var title: String {
        switch self {
        case .unknown: return AppLanguage.localized("Needs review")
        case .aerobic: return AppLanguage.localized("Aerobic")
        case .strength: return AppLanguage.localized("Strength")
        case .both: return AppLanguage.localized("Aerobic and strength")
        case .neither: return AppLanguage.localized("Don’t count")
        }
    }

    var includesAerobic: Bool {
        self == .aerobic || self == .both
    }

    var includesStrength: Bool {
        self == .strength || self == .both
    }
}

enum WorkoutRoleSource: String, Codable, Sendable {
    case unclassified
    case automatic
    case settingsOverride
    case userReview
    case manualEntry
}


struct ActivitySnapshot: Equatable, Sendable {
    var moderateMinutes: Double
    var vigorousMinutes: Double
    var supplementalAppleExerciseMinutes: Double
    var unknownIntensityMinutes: Double

    var strengthDays: Int

    var aerobicCoverage: DataCoverage
    var strengthCoverage: DataCoverage
    var recordState: RecordState

    var isInsideGuidedScope: Bool
    var strengthRecordedTodayOrYesterday: Bool
    var aerobicMinutesCompletedToday: Double

    var recordedStepsToday: Int?
    var recentAverageSteps: Double?
    var usualAverageSteps: Double?
    var aerobicMinutesExpiringSoon: Double
    var strengthDaysExpiringSoon: Int
    var daysSinceLastTargetActivity: Int?

    init(
        moderateMinutes: Double = 0,
        vigorousMinutes: Double = 0,
        supplementalAppleExerciseMinutes: Double = 0,
        unknownIntensityMinutes: Double = 0,
        strengthDays: Int = 0,
        aerobicCoverage: DataCoverage = .partial,
        strengthCoverage: DataCoverage = .partial,
        recordState: RecordState = .current,
        isInsideGuidedScope: Bool = true,
        strengthRecordedTodayOrYesterday: Bool = false,
        aerobicMinutesCompletedToday: Double = 0,
        recordedStepsToday: Int? = nil,
        recentAverageSteps: Double? = nil,
        usualAverageSteps: Double? = nil,
        aerobicMinutesExpiringSoon: Double = 0,
        strengthDaysExpiringSoon: Int = 0,
        daysSinceLastTargetActivity: Int? = nil
    ) {
        self.moderateMinutes = max(0, moderateMinutes)
        self.vigorousMinutes = max(0, vigorousMinutes)
        self.supplementalAppleExerciseMinutes =
            max(
                0,
                supplementalAppleExerciseMinutes
            )
        self.unknownIntensityMinutes =
            max(0, unknownIntensityMinutes)

        self.strengthDays = min(7, max(0, strengthDays))

        self.aerobicCoverage = aerobicCoverage
        self.strengthCoverage = strengthCoverage
        self.recordState = recordState

        self.isInsideGuidedScope = isInsideGuidedScope
        self.strengthRecordedTodayOrYesterday =
            strengthRecordedTodayOrYesterday

        self.aerobicMinutesCompletedToday =
            max(0, aerobicMinutesCompletedToday)

        self.recordedStepsToday =
            recordedStepsToday.map { max(0, $0) }
        self.recentAverageSteps =
            recentAverageSteps.map {
                max(0, $0)
            }

        self.usualAverageSteps =
            usualAverageSteps.map {
                max(0, $0)
            }
        self.aerobicMinutesExpiringSoon =
            max(
                0,
                aerobicMinutesExpiringSoon
            )

        self.strengthDaysExpiringSoon =
            max(
                0,
                strengthDaysExpiringSoon
            )
        self.daysSinceLastTargetActivity =
            daysSinceLastTargetActivity.map {
                max(0, $0)
            }
    }

    var moderateEquivalentMinutes: Double {
        moderateMinutes
            + (2 * vigorousMinutes)
    }
}

struct TodayCheckIn: Equatable, Sendable {
    var wantsRecovery: Bool
    var reportsLowMovement: Bool

    init(
        wantsRecovery: Bool = false,
        reportsLowMovement: Bool = false
    ) {
        self.wantsRecovery = wantsRecovery
        self.reportsLowMovement = reportsLowMovement
    }
}

enum ActivityHealthStatus:
    String,
    Sendable {

    case meetingTargets =
        "Meeting the core activity targets"

    case belowTargets =
        "Room to build your activity"

    case updating =
        "Updating activity"

    case unavailable =
        "No accessible activity data"
}

enum TodayOutcome: String, Sendable {
    case workoutRecommended = "Workout recommended"
    case activityRecommended = "Activity recommended"
    case workoutOptional = "Workout optional"
    case recovery = "Recovery / light movement"
}

enum DecisionReason: String, Sendable {
    case targetsMet
    case aerobicCoverageExpiringSoon
    case strengthCoverageExpiringSoon
    case bothTargetsExpiringSoon
    case aerobicGap
    case strengthGap
    case smallRemainingGap
    case recentStrengthSession
    case aerobicSessionAlreadyCompleted
    case lowMovement
    case recoveryChoice
    case unavailableRecords
    case staleRecords
    case importing
    case outsideGuidedScope
    case movementBelowUsual
}

enum WorkoutIntensityChoice:
    String,
    CaseIterable,
    Identifiable,
    Hashable,
    Sendable
{
    case light
    case moderate
    case vigorous
    case mixed

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .light:
            return AppLanguage.localized(LocalizedStringResource("workout.intensity.light", defaultValue: "Light"))
        case .moderate:
            return AppLanguage.localized("Moderate")
        case .vigorous:
            return AppLanguage.localized("Vigorous")
        case .mixed:
            return AppLanguage.localized("Mixed")
        }
    }

    var guidance: String {
        switch self {
        case .light:
            return AppLanguage.localized("Comfortable breathing. Does not add aerobic target minutes.")
        case .moderate:
            return AppLanguage.localized("You can talk, but singing would be difficult.")
        case .vigorous:
            return AppLanguage.localized("You can only say a few words before pausing.")
        case .mixed:
            return AppLanguage.localized("The session contained both moderate and vigorous periods.")
        }
    }
}

struct TodayRecommendation: Equatable, Sendable {
    let outcome: TodayOutcome?
    let reason: DecisionReason
}

struct ActivityAssessment: Equatable, Sendable {
    let status: ActivityHealthStatus
    let recommendation: TodayRecommendation
    let aerobicTargetMet: Bool
    let strengthTargetMet: Bool
    let aboveAerobicReferenceRange: Bool
}

struct PhysicalEffortValue: Sendable {
    let startDate: Date
    let endDate: Date
    let metabolicEquivalent: Double
}

nonisolated struct WorkoutHeartRateSample: Sendable {
    let startDate: Date
    let endDate: Date
    let beatsPerMinute: Double
}

struct HealthKitWorkoutValue: Sendable {
    let healthKitUUID: String

    let startDate: Date
    let endDate: Date
    let recordedDurationMinutes: Double

    let activityTypeRawValue: Int

    let sourceName: String
    let sourceBundleIdentifier: String

    let physicalEffortSamples:
        [PhysicalEffortValue]

    let averageMETs: Double?
    let heartRateIntervals: [WorkoutHeartRateInterval]
    let activePeriods: [DateInterval]
    var heartRateContext: WorkoutHeartRateContext? = nil
    let manualRole: WorkoutRole?
    let manualModerateMinutes: Double?
    let manualVigorousMinutes: Double?
}

struct WorkoutImportResult:
    Equatable,
    Sendable {

    let insertedCount: Int
    let updatedCount: Int
    let insertedStrengthCount: Int
    
    var totalImportedCount: Int {
        insertedCount + updatedCount
    }
}
