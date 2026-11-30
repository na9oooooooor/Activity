import Foundation
import HealthKit
import Observation
import TelemetryDeck
import OSLog

private enum ManualWorkoutMetadataKey {
    static let role =
        "com.nas.Activity.manualWorkout.role"

    static let intensity =
        "com.nas.Activity.manualWorkout.intensity"

    static let moderateMinutes =
        "com.nas.Activity.manualWorkout.moderateMinutes"

    static let vigorousMinutes =
        "com.nas.Activity.manualWorkout.vigorousMinutes"
}

enum HealthKitWriteError: LocalizedError {
    case invalidActivityType
    case workoutWriteDenied
    case workoutUnavailableAfterSaving
    case workoutDeleteFailed

    var errorDescription: String? {
        switch self {
        case .invalidActivityType:
            return AppLanguage.localized("This workout type cannot be saved.")

        case .workoutWriteDenied:
            return AppLanguage.localized("""
            Activity Health does not have permission to save \
            workouts to Apple Health. You can change this in \
            the Health app.
            """)

        case .workoutUnavailableAfterSaving:
            return AppLanguage.localized("""
            Apple Health saved the workout, but it could not \
            return the saved record.
            """)
            
        case .workoutDeleteFailed:
            return AppLanguage.localized("""
            The workout could not be deleted from Apple Health.
            """)
        }
    }
}

enum HealthKitImportScope: Hashable {
    case recentWorkouts
    case fullHistory
}

enum HealthKitAccessState: Equatable {
    case unavailable
    case checking
    case readyToRequest
    case requesting
    case requestFinished
    case failed(String)

    var message: String {
        switch self {
        case .unavailable:
            return AppLanguage.localized("Apple Health is unavailable on this device.")

        case .checking:
            return AppLanguage.localized("Checking Apple Health access.")

        case .readyToRequest:
            return AppLanguage.localized("Connect Apple Health to import your activity.")

        case .requesting:
            return AppLanguage.localized("Waiting for the Apple Health permission sheet.")

        case .requestFinished:
            return AppLanguage.localized("Apple Health is connected.")

        case .failed(let message):
            return AppLanguage.localized("Apple Health request failed: \(message)")
        }
    }

    var isRequesting: Bool {
        self == .requesting
    }

    var canRequest: Bool {
        switch self {
        case .readyToRequest, .failed:
            return true

        case .unavailable,
             .checking,
             .requesting,
             .requestFinished:
            return false
        }
    }
}

@MainActor
@Observable
final class HealthKitService {
    private static let restingHeartRateLookbackDays = 30
    private let healthStore: HKHealthStore
    @ObservationIgnored
    private var activeImport: Task<WorkoutImportResult, Error>?

    private let workoutDeletionAnchorKey = "workoutDeletionAnchorV1"
    private let workoutChangesAnchorKey = "workoutChangesAnchorV2"
    @ObservationIgnored
    private var workoutObserverQuery:
        HKObserverQuery?
    private(set) var accessState: HealthKitAccessState

    init(
        healthStore: HKHealthStore = HKHealthStore()
    ) {
        self.healthStore = healthStore

        if HKHealthStore.isHealthDataAvailable() {
            self.accessState = .checking
        } else {
            self.accessState = .unavailable
        }
    }
    
    private static let workoutCheckDateKey = "lastSuccessfulWorkoutCheck"

    private(set) var lastSuccessfulWorkoutCheck =
        UserDefaults.standard.object(forKey: HealthKitService.workoutCheckDateKey) as? Date
    
    func startObservingWorkoutChanges(
        onChange:
            @escaping
            @MainActor
            @Sendable
            () async -> Void
    ) {
        guard workoutObserverQuery == nil,
              !AppRuntime.isScreenshotMode
        else {
            return
        }

        let workoutType =
            HKObjectType.workoutType()

        let query =
            HKObserverQuery(
                sampleType: workoutType,
                predicate: nil
            ) {
                _,
                completionHandler,
                error in

                guard error == nil else {
                    completionHandler()
                    return
                }

                Task { @MainActor in
                    await onChange()
                    completionHandler()
                }
            }

        workoutObserverQuery = query
        healthStore.execute(query)

        healthStore.enableBackgroundDelivery(
            for: workoutType,
            frequency: .immediate
        ) {
            _,
            _ in
        }
    }
    
    func refreshAccessState() async {
        guard HKHealthStore.isHealthDataAvailable()
        else {
            accessState = .unavailable
            return
        }

        accessState = .checking

        do {
            let requestStatus =
                try await authorizationRequestStatus()

            switch requestStatus {
            case .shouldRequest:
                accessState = .readyToRequest

            case .unnecessary:
                accessState = .requestFinished

            case .unknown:
                accessState = .failed(
                    """
                    Apple Health access status could not be \
                    determined.
                    """
                )

            @unknown default:
                accessState = .failed(
                    """
                    Apple Health returned an unsupported \
                    authorization state.
                    """
                )
            }
        } catch {
            accessState = .failed(
                error.localizedDescription
            )
        }
    }
    
    func requestReadAccess() async {
        guard HKHealthStore.isHealthDataAvailable()
        else {
            accessState = .unavailable
            return
        }

        do {
            let requestStatus =
                try await authorizationRequestStatus()

            switch requestStatus {
            case .shouldRequest:
                accessState = .requesting

                try await healthStore.requestAuthorization(
                    toShare: shareTypes,
                    read: readTypes
                )

                accessState = .requestFinished

            case .unnecessary:
         
                accessState = .requestFinished

            case .unknown:
                accessState = .failed(
                    """
                    The app could not determine whether Apple \
                    Health access is needed.
                    """
                )

            @unknown default:
                accessState = .failed(
                    """
                    Apple Health returned an unsupported \
                    authorization state.
                    """
                )
            }
        } catch {
            accessState = .failed(
                error.localizedDescription
            )
        }
    }
    

    
    private func fetchDailyMovement(
        using plan: HealthKitImportPlan
    ) async throws -> [HealthKitDailyMovementValue] {
        /*
         Optional movement metrics must fail independently.
         A missing stand-hours or distance permission should
         not prevent workouts and other readable activity
         from importing.
         */

        let steps: [Date: Double] =
            (
                try? await fetchDailyCumulativeTotals(
                    for: .stepCount,
                    unit: .count(),
                    using: plan
                )
            ) ?? [:]

        let exerciseMinutes: [Date: Double] =
            (
                try? await fetchDailyCumulativeTotals(
                    for: .appleExerciseTime,
                    unit: .minute(),
                    using: plan
                )
            ) ?? [:]

        let activeEnergy: [Date: Double] =
            (
                try? await fetchDailyCumulativeTotals(
                    for: .activeEnergyBurned,
                    unit: .kilocalorie(),
                    using: plan
                )
            ) ?? [:]

        let walkingRunningDistance:
            [Date: Double] =
            (
                try? await fetchDailyCumulativeTotals(
                    for: .distanceWalkingRunning,
                    unit: .meter(),
                    using: plan
                )
            ) ?? [:]

        let cyclingDistance: [Date: Double] =
            (
                try? await fetchDailyCumulativeTotals(
                    for: .distanceCycling,
                    unit: .meter(),
                    using: plan
                )
            ) ?? [:]

        let standHours: [Date: Int] =
            (
                try? await fetchDailyStandHours(
                    using: plan
                )
            ) ?? [:]

        var calendar =
            Calendar(identifier: .gregorian)

        calendar.timeZone =
            TimeZone(
                identifier:
                    plan.timeZoneIdentifier
            ) ?? .current

        var results:
            [HealthKitDailyMovementValue] = []

        var dayStart = plan.startDate

        while dayStart < plan.endDate {
            let recordedSteps =
                steps[dayStart].map {
                    max(
                        0,
                        Int($0.rounded())
                    )
                }

            results.append(
                HealthKitDailyMovementValue(
                    dayStart: dayStart,
                    steps: recordedSteps,
                    appleExerciseMinutes:
                        exerciseMinutes[dayStart],
                    standHours:
                        standHours[dayStart],
                    activeEnergyKilocalories:
                        activeEnergy[dayStart],
                    walkingRunningDistanceMeters:
                        walkingRunningDistance[
                            dayStart
                        ],
                    cyclingDistanceMeters:
                        cyclingDistance[dayStart]
                )
            )

            guard
                let nextDay = calendar.date(
                    byAdding: .day,
                    value: 1,
                    to: dayStart
                ),
                nextDay > dayStart
            else {
                break
            }

            dayStart = nextDay
        }

        return results
    }

    private func fetchDailyCumulativeTotals(
        for identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        using plan: HealthKitImportPlan
    ) async throws -> [Date: Double] {
        guard let quantityType =
            HKObjectType.quantityType(
                forIdentifier: identifier
            )
        else {
            return [:]
        }

        var calendar =
            Calendar(identifier: .gregorian)

        calendar.timeZone =
            TimeZone(
                identifier:
                    plan.timeZoneIdentifier
            ) ?? .current

        let predicate =
            HKQuery.predicateForSamples(
                withStart: plan.startDate,
                end: plan.endDate,
                options: []
            )

        var interval = DateComponents()
        interval.calendar = calendar
        interval.timeZone = calendar.timeZone
        interval.day = 1

        return try await withCheckedThrowingContinuation {
            (
                continuation:
                    CheckedContinuation<
                        [Date: Double],
                        Error
                    >
            ) in

            let query =
                HKStatisticsCollectionQuery(
                    quantityType: quantityType,
                    quantitySamplePredicate:
                        predicate,
                    options: .cumulativeSum,
                    anchorDate: plan.startDate,
                    intervalComponents: interval
                )

            query.initialResultsHandler = {
                _,
                collection,
                error in

                if let error {
                    continuation.resume(
                        throwing: error
                    )

                    return
                }

                guard let collection else {
                    continuation.resume(
                        returning: [:]
                    )

                    return
                }

                var dailyTotals:
                    [Date: Double] = [:]

                collection.enumerateStatistics(
                    from: plan.startDate,
                    to: plan.endDate
                ) { statistics, _ in
                    guard let quantity =
                        statistics.sumQuantity()
                    else {
                        return
                    }

                    let value =
                        quantity.doubleValue(
                            for: unit
                        )

                    guard value.isFinite else {
                        return
                    }

                    dailyTotals[
                        statistics.startDate
                    ] = max(0, value)
                }

                continuation.resume(
                    returning: dailyTotals
                )
            }

            healthStore.execute(query)
        }
    }
    
    private func fetchDailyStandHours(
        using plan: HealthKitImportPlan
    ) async throws -> [Date: Int] {
        let standType =
            HKCategoryType(.appleStandHour)

        let datePredicate =
            HKQuery.predicateForSamples(
                withStart: plan.startDate,
                end: plan.endDate,
                options: []
            )

        let query =
            HKSampleQueryDescriptor<
                HKCategorySample
            >(
                predicates: [
                    .categorySample(
                        type: standType,
                        predicate: datePredicate
                    )
                ],
                sortDescriptors: [
                    SortDescriptor(
                        \HKCategorySample.startDate,
                        order: .forward
                    )
                ]
            )

        let samples = try await query.result(
            for: healthStore
        )

        var calendar =
            Calendar(identifier: .gregorian)

        calendar.timeZone =
            TimeZone(
                identifier:
                    plan.timeZoneIdentifier
            ) ?? .current

        /*
         A set prevents duplicate samples from counting the
         same standing hour more than once.
         */
        var recordedDays = Set<Date>()

        var stoodHourStartsByDay:
            [Date: Set<Date>] = [:]

        for sample in samples {
            let dayStart =
                movementDayStart(
                    containing: sample.startDate,
                    calendar: calendar,
                    startHour:
                        plan.activityDayStartHour
                )

            recordedDays.insert(dayStart)

            guard sample.value ==
                HKCategoryValueAppleStandHour
                    .stood
                    .rawValue
            else {
                /*
                 Idle samples show that stand-hour data exists
                 for this day, but they do not add a stood hour.
                 */
                continue
            }

            let hourStart =
                calendar.dateInterval(
                    of: .hour,
                    for: sample.startDate
                )?.start ?? sample.startDate

            stoodHourStartsByDay[
                dayStart,
                default: []
            ].insert(hourStart)
        }

        var totals: [Date: Int] = [:]

        for dayStart in recordedDays {
            totals[dayStart] =
                stoodHourStartsByDay[
                    dayStart
                ]?.count ?? 0
        }

        return totals
    }

    private func movementDayStart(
        containing date: Date,
        calendar: Calendar,
        startHour: Int
    ) -> Date {
        let safeStartHour = min(
            8,
            max(0, startHour)
        )

        let calendarMidnight =
            calendar.startOfDay(for: date)

        let currentBoundary =
            calendar.date(
                byAdding: .hour,
                value: safeStartHour,
                to: calendarMidnight
            ) ?? calendarMidnight

        if date >= currentBoundary {
            return currentBoundary
        }

        let previousMidnight =
            calendar.date(
                byAdding: .day,
                value: -1,
                to: calendarMidnight
            ) ?? calendarMidnight

        return calendar.date(
            byAdding: .hour,
            value: safeStartHour,
            to: previousMidnight
        ) ?? previousMidnight
    }
    
    private func authorizationRequestStatus()
        async throws -> HKAuthorizationRequestStatus {

        try await withCheckedThrowingContinuation {
            continuation in

            healthStore.getRequestStatusForAuthorization(
                toShare: shareTypes,
                read: readTypes
            ) { status, error in
                if let error {
                    continuation.resume(
                        throwing: error
                    )

                    return
                }

                continuation.resume(
                    returning: status
                )
            }
        }
    }
    
    func saveManualWorkout(
        activityTypeRawValue: Int,
        startDate: Date,
        durationMinutes: Double,
        role: WorkoutRole,
        intensity: WorkoutIntensityChoice?,
        moderateMinutes: Double,
        vigorousMinutes: Double
    ) async throws -> HKWorkout {
        guard
            let rawValue = UInt(
                exactly: activityTypeRawValue
            ),
            let activityType =
                HKWorkoutActivityType(
                    rawValue: rawValue
                )
        else {
            throw HealthKitWriteError
                .invalidActivityType
        }

        try await ensureWorkoutWriteAccess()

        let endDate =
            startDate.addingTimeInterval(
                durationMinutes * 60
            )

        let configuration =
            HKWorkoutConfiguration()

        configuration.activityType =
            activityType

        configuration.locationType =
            .unknown

        let builder =
            HKWorkoutBuilder(
                healthStore: healthStore,
                configuration: configuration,
                device: .local()
            )

        try await builder.beginCollection(
            at: startDate
        )

        var metadata: [String: Any] = [
            HKMetadataKeyWasUserEntered: true,
            HKMetadataKeyTimeZone:
                TimeZone.current.identifier,
            HKMetadataKeyExternalUUID:
                UUID().uuidString,
            ManualWorkoutMetadataKey.role:
                role.rawValue,
            ManualWorkoutMetadataKey
                .moderateMinutes:
                moderateMinutes,
            ManualWorkoutMetadataKey
                .vigorousMinutes:
                vigorousMinutes
        ]

        if let intensity {
            metadata[
                ManualWorkoutMetadataKey.intensity
            ] = intensity.rawValue
        }

        try await builder.addMetadata(metadata)

        try await builder.endCollection(
            at: endDate
        )

        guard let workout =
            try await builder.finishWorkout()
        else {
            throw HealthKitWriteError
                .workoutUnavailableAfterSaving
        }

        return workout
    }

    private func ensureWorkoutWriteAccess()
        async throws {

        let workoutType =
            HKObjectType.workoutType()

        switch healthStore.authorizationStatus(
            for: workoutType
        ) {
        case .sharingAuthorized:
            return

        case .notDetermined:
            try await healthStore
                .requestAuthorization(
                    toShare: shareTypes,
                    read: readTypes
                )

            guard healthStore.authorizationStatus(
                for: workoutType
            ) == .sharingAuthorized
            else {
                throw HealthKitWriteError
                    .workoutWriteDenied
            }

        case .sharingDenied:
            throw HealthKitWriteError
                .workoutWriteDenied

        @unknown default:
            throw HealthKitWriteError
                .workoutWriteDenied
        }
    }
    
    func importHealthData(
        using repository: ActivityRepository,
        now: Date = .now,
        includeDailyMovement: Bool = true,
        scope: HealthKitImportScope = .fullHistory
    ) async throws -> WorkoutImportResult {
        while let running = activeImport {
            _ = await running.result
        }

        try Task.checkCancellation()

        let task = Task {
            defer { self.activeImport = nil }
            

            
            return try await self.performHealthImport(
                using: repository,
                now: now,
                includeDailyMovement: includeDailyMovement,
                scope: scope
            )
        }

        activeImport = task
        return try await task.value
    }

    private func performHealthImport(
            using repository: ActivityRepository,
            now: Date,
            includeDailyMovement: Bool,
            scope: HealthKitImportScope
        ) async throws -> WorkoutImportResult {
            let plan: HealthKitImportPlan
            switch scope {
            case .recentWorkouts:
                plan = try repository.healthKitImportPlan(completedHistoryDays: 6, now: now)
            case .fullHistory:
                plan = try repository.healthKitImportPlan(now: now)
            }

            let changes = try? await fetchWorkoutChanges()
            let rangeStart = scope == .recentWorkouts && changes?.needsHistoryBackfill == true
                ? try repository.workoutImportRange(now: now).start
                : plan.startDate
            let predicate = HKQuery.predicateForSamples(
                withStart: rangeStart,
                end: plan.endDate,
                options: [.strictStartDate]
            )
            let rangeSamples = try await fetchWorkoutSamples(matching: predicate)

            let reconciliationSamples: [HKWorkout]
            if scope == .recentWorkouts, changes != nil {
                let state = try repository.workoutSyncState()
                let recentCutoff = now.addingTimeInterval(-24 * 60 * 60)
                reconciliationSamples = rangeSamples.filter { workout in
                    let id = workout.uuid.uuidString
                    if workout.startDate < plan.startDate {
                        return !state.storedIDs.contains(id)
                    }
                    return workout.endDate >= recentCutoff || !state.settledIDs.contains(id)
                }
            } else {
                reconciliationSamples = rangeSamples
            }

            let deletedIDs = changes?.deletedIDs ?? []
            let addedSamples = changes?.addedSamples.filter { $0.startDate <= plan.endDate } ?? []

            let uniqueSamples = Dictionary(
                (reconciliationSamples + addedSamples).lazy
                    .filter { !deletedIDs.contains($0.uuid.uuidString) }
                    .map { ($0.uuid, $0) },
                uniquingKeysWith: { _, latest in latest }
            )
            let samples = uniqueSamples.values.sorted { $0.startDate < $1.startDate }
            let workouts = await makeWorkoutValues(for: samples)

            let result = workouts.isEmpty
                ? WorkoutImportResult(insertedCount: 0, updatedCount: 0, insertedStrengthCount: 0)
                : try repository.importWorkouts(workouts, importedAt: now)

            try repository.applyHealthKitWorkoutDeletions(deletedIDs, calculatedAt: now)

            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: plan.timeZoneIdentifier) ?? .current
            let olderDays = Set(workouts.lazy.filter { $0.startDate < plan.startDate }.map { workout in
                repository.activityDayStart(
                    containing: workout.startDate,
                    calendar: calendar,
                    startHour: plan.activityDayStartHour
                )
            })
            for day in olderDays.sorted() {
                try repository.rebuildDailyActivityRecords(from: day, through: day, calculatedAt: now)
            }
            try repository.rebuildDailyActivityRecords(from: plan.startDate, through: now, calculatedAt: now)

            if let changes {
                UserDefaults.standard.set(changes.anchorData, forKey: workoutChangesAnchorKey)
            }

            if includeDailyMovement {
                let movement = try await fetchDailyMovement(using: plan)
                try repository.applyDailyMovement(movement, calculatedAt: now)
            }
            let completedAt = Date.now
            lastSuccessfulWorkoutCheck = completedAt
            UserDefaults.standard.set(completedAt, forKey: Self.workoutCheckDateKey)

            TelemetryDeck.signal("WorkoutSync.Completed")
            return result
        }

        private struct WorkoutChanges {
            let addedSamples: [HKWorkout]
            let deletedIDs: Set<String>
            let anchorData: Data
            let needsHistoryBackfill: Bool
        }

        private func fetchWorkoutChanges() async throws -> WorkoutChanges {
            let defaults = UserDefaults.standard
            func readAnchor(forKey key: String) -> HKQueryAnchor? {
                guard let data = defaults.data(forKey: key) else { return nil }
                return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
            }

            let changesAnchor = readAnchor(forKey: workoutChangesAnchorKey)
            let anchor = changesAnchor ?? readAnchor(forKey: workoutDeletionAnchorKey)
            let query = HKAnchoredObjectQueryDescriptor<HKWorkout>(
                predicates: [.workout()],
                anchor: anchor
            )
            let changes = try await query.result(for: healthStore)
            let anchorData = try NSKeyedArchiver.archivedData(
                withRootObject: changes.newAnchor,
                requiringSecureCoding: true
            )

            return WorkoutChanges(
                addedSamples: anchor == nil ? [] : changes.addedSamples,
                deletedIDs: Set(changes.deletedObjects.map { $0.uuid.uuidString }),
                anchorData: anchorData,
                needsHistoryBackfill: changesAnchor == nil
            )
        }
    
    func deleteManualWorkout(
        healthKitUUID: String
    ) async throws {

        guard let uuid =
            UUID(uuidString: healthKitUUID)
        else {
            return
        }

        try await ensureWorkoutWriteAccess()

        let predicate =
            HKQuery.predicateForObject(
                with: uuid
            )

        try await withCheckedThrowingContinuation {
            (
                continuation:
                    CheckedContinuation<Void, Error>
            ) in

            healthStore.deleteObjects(
                of: HKObjectType.workoutType(),
                predicate: predicate
            ) {
                success,
                _,
                error in

                if let error {
                    continuation.resume(
                        throwing: error
                    )

                    return
                }

                guard success else {
                    continuation.resume(
                        throwing:
                            HealthKitWriteError
                                .workoutDeleteFailed
                    )

                    return
                }

                continuation.resume()
            }
        }
    }
    func fetchWorkout(healthKitUUID: String) async throws -> HealthKitWorkoutValue? {
        guard let uuid = UUID(uuidString: healthKitUUID) else { return nil }

        let workouts = try await fetchWorkouts(
            matching: HKQuery.predicateForObject(with: uuid)
        )
        return workouts.first
    }
    
    func fetchWorkouts(
        matching predicate: NSPredicate
    ) async throws -> [HealthKitWorkoutValue] {
        let workouts = try await fetchWorkoutSamples(matching: predicate)
        return await makeWorkoutValues(for: workouts)
    }

    private func fetchWorkoutSamples(matching predicate: NSPredicate) async throws -> [HKWorkout] {
        let query = HKSampleQueryDescriptor<HKWorkout>(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\HKWorkout.startDate, order: .forward)]
        )
        return try await query.result(for: healthStore)
    }

    private func makeWorkoutValues(for workouts: [HKWorkout]) async -> [HealthKitWorkoutValue] {
        guard !workouts.isEmpty else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current

        let birthYear = UserDefaults.standard.integer(
            forKey: WorkoutIntensityPreferences.birthYearKey
        )
        let fallbackBirthDate = birthYear > 0
            ? calendar.date(from: DateComponents(year: birthYear, month: 12, day: 31))
            : nil

        let birthDate = readBirthDate(calendar: calendar) ?? fallbackBirthDate
        let heartRateMode = WorkoutIntensityPreferences.heartRateMode

        let measuredMaximumHeartRate = heartRateMode == .customHeartRates
            ? WorkoutIntensityPreferences.measuredMaximumHeartRate
            : nil

        let customThresholds = heartRateMode == .customThresholds
            ? WorkoutIntensityPreferences.customHeartRateThresholds
            : nil
        let customRestingHeartRate = heartRateMode == .customHeartRates
            ? WorkoutIntensityPreferences.customRestingHeartRate
            : nil

        let restingHeartRateByDay = customRestingHeartRate != nil
            || heartRateMode == .customThresholds
            ? [:]
            : await fetchRestingHeartRateByDay(
                for: workouts,
                calendar: calendar
            )
        var values: [HealthKitWorkoutValue] = []
        values.reserveCapacity(workouts.count)

        for workout in workouts {
            let recordedManualRole = manualRole(from: workout)
            let averageMETs = averageMETs(for: workout)
            let heartRateProfile = recordedManualRole == nil
                ? makeHeartRateProfile(
                    for: workout.startDate,
                    birthDate: birthDate,
                    measuredMaximumHeartRate: measuredMaximumHeartRate,
                    customRestingHeartRate: customRestingHeartRate,
                    restingHeartRateByDay: restingHeartRateByDay,
                    calendar: calendar
                )
                : nil

            let heartRateIntervals: [WorkoutHeartRateInterval]
            if recordedManualRole == nil, heartRateProfile != nil || customThresholds != nil {
                let samples = await fetchWorkoutHeartRate(for: workout)
                heartRateIntervals = WorkoutHeartRateInterval.make(
                    for: workout,
                    profile: heartRateProfile,
                    samples: samples,
                    customThresholds: customThresholds
                )
            } else {
                heartRateIntervals = []
            }

            let effortSamples = recordedManualRole == nil && heartRateIntervals.isEmpty
                ? await fetchPhysicalEffort(for: workout)
                : []
            values.append(
                HealthKitWorkoutValue(
                    healthKitUUID:
                        workout.uuid.uuidString,
                    startDate:
                        workout.startDate,
                    endDate:
                        workout.endDate,
                    recordedDurationMinutes:
                        max(
                            0,
                            workout.duration / 60
                        ),
                    activityTypeRawValue:
                        Int(
                            workout
                                .workoutActivityType
                                .rawValue
                        ),
                    sourceName:
                        workout
                            .sourceRevision
                            .source
                            .name,
                    sourceBundleIdentifier:
                        workout
                            .sourceRevision
                            .source
                            .bundleIdentifier,
                    physicalEffortSamples:
                        effortSamples,
                    averageMETs:
                        averageMETs,
                    heartRateIntervals: heartRateIntervals,
                    activePeriods: WorkoutHeartRateInterval.activePeriods(for: workout),
                    heartRateContext: WorkoutHeartRateContext(
                        profile: heartRateProfile,
                        customThresholds: customThresholds,
                        restingHeartRateIsCustom: customRestingHeartRate != nil
                    ),
                    manualRole: recordedManualRole,
                    manualModerateMinutes:
                        manualMinutes(
                            ManualWorkoutMetadataKey
                                .moderateMinutes,
                            from: workout
                        ),
                    manualVigorousMinutes:
                        manualMinutes(
                            ManualWorkoutMetadataKey
                                .vigorousMinutes,
                            from: workout
                        )
                )
            )
        }


        return values
    }
    
    private var readTypes: Set<HKObjectType> {
        [
            HKObjectType.workoutType(),
            HKCharacteristicType(.dateOfBirth),
            HKQuantityType(.restingHeartRate),
            HKQuantityType(.heartRate),
            HKQuantityType(.physicalEffort),
            HKQuantityType(.stepCount),
            HKQuantityType(.appleExerciseTime),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.distanceCycling),

            HKCategoryType(.appleStandHour)
        ]
    }
    
    private var shareTypes: Set<HKSampleType> {
        [
            HKObjectType.workoutType()
        ]
    }
    
    func automaticHeartRateProfile(
        now: Date = .now
    ) async -> HeartRateReserveProfile? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current

        let birthYear = UserDefaults.standard.integer(
            forKey: WorkoutIntensityPreferences.birthYearKey
        )

        let fallbackBirthDate = birthYear > 0
            ? calendar.date(
                from: DateComponents(
                    year: birthYear,
                    month: 12,
                    day: 31
                )
            )
            : nil

        let birthDate = readBirthDate(calendar: calendar)
            ?? fallbackBirthDate

        let restingRates = await fetchRestingHeartRateByDay(
            for: [],
            calendar: calendar,
            referenceDate: now
        )

        return makeHeartRateProfile(
            for: now,
            birthDate: birthDate,
            measuredMaximumHeartRate: nil,
            customRestingHeartRate: nil,
            restingHeartRateByDay: restingRates,
            calendar: calendar
        )
    }
    
    private func readBirthDate(calendar: Calendar) -> Date? {
        guard let components = try? healthStore.dateOfBirthComponents(),
              let year = components.year,
              let month = components.month,
              let day = components.day
        else {
            return nil
        }

        let date = DateComponents(year: year, month: month, day: day)
        guard date.isValidDate(in: calendar) else { return nil }
        return calendar.date(from: date)
    }

    private func fetchRestingHeartRateByDay(
        for workouts: [HKWorkout],
        calendar: Calendar,
        referenceDate: Date? = nil
    ) async -> [Date: Double] {
        guard let firstDate = referenceDate ?? workouts.first?.startDate,
              let lastDate = referenceDate ?? workouts.last?.startDate,
              let start = calendar.date(
                byAdding: .day,
                value: -Self.restingHeartRateLookbackDays,
                to: calendar.startOfDay(for: firstDate)
              )
        else {
            return [:]
        }

        let end = calendar.startOfDay(for: lastDate)
        let predicate = HKQuery.predicateForSamples(
            withStart: start,
            end: end,
            options: [.strictStartDate, .strictEndDate]
        )
        let query = HKSampleQueryDescriptor<HKQuantitySample>(
            predicates: [
                .quantitySample(
                    type: HKQuantityType(.restingHeartRate),
                    predicate: predicate
                )
            ],
            sortDescriptors: []
        )

        guard let samples = try? await query.result(for: healthStore) else {
            return [:]
        }

        let bpmUnit = HKUnit.count().unitDivided(by: .minute())
        var readingsByDay: [Date: [Double]] = [:]

        for sample in samples {
            let bpm = sample.quantity.doubleValue(for: bpmUnit)
            guard bpm.isFinite, bpm > 0 else { continue }

            let day = calendar.startOfDay(for: sample.endDate)
            readingsByDay[day, default: []].append(bpm)
        }

        return readingsByDay.compactMapValues { median($0) }
    }

    private func makeHeartRateProfile(
        for workoutDate: Date,
        birthDate: Date?,
        measuredMaximumHeartRate: Double?,
        customRestingHeartRate: Double?,
        restingHeartRateByDay: [Date: Double],
        calendar: Calendar
    ) -> HeartRateReserveProfile? {
        let workoutDay = calendar.startOfDay(for: workoutDate)

        let age = birthDate.flatMap { date -> Int? in
            guard date <= workoutDay else {
                return nil
            }

            return calendar.dateComponents(
                [.year],
                from: date,
                to: workoutDay
            ).year
        }

        let restingHeartRate: Double

        if let customRestingHeartRate {
            restingHeartRate = customRestingHeartRate
        } else {
            guard let start = calendar.date(
                byAdding: .day,
                value: -Self.restingHeartRateLookbackDays,
                to: workoutDay
            ) else {
                return nil
            }

            let priorDays = restingHeartRateByDay.filter { day, _ in
                day >= start && day < workoutDay
            }

            guard priorDays.count >= 3 else {
                return nil
            }

            restingHeartRate = priorDays.values.reduce(0, +) / Double(priorDays.count)
        }

        return HeartRateReserveProfile(
            ageAtWorkout: age,
            restingHeartRate: restingHeartRate,
            measuredMaximumHeartRate: measuredMaximumHeartRate
        )
    }

    private func fetchWorkoutHeartRate(
        for workout: HKWorkout
    ) async -> [WorkoutHeartRateSample] {
        let query = HKSampleQueryDescriptor<HKQuantitySample>(
            predicates: [
                .quantitySample(
                    type: HKQuantityType(.heartRate),
                    predicate: HKQuery.predicateForObjects(from: workout)
                )
            ],
            sortDescriptors: [
                SortDescriptor(\HKQuantitySample.startDate)
            ]
        )

        guard let samples = try? await query.result(for: healthStore) else {
            return []
        }

        let bpmUnit = HKUnit.count().unitDivided(by: .minute())

        return samples.compactMap { sample in
            let bpm = sample.quantity.doubleValue(for: bpmUnit)
            guard bpm.isFinite, bpm > 0 else { return nil }

            return WorkoutHeartRateSample(
                startDate: sample.startDate,
                endDate: sample.endDate,
                beatsPerMinute: bpm
            )
        }
    }

    private func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2

        if sorted.count.isMultiple(of: 2) {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }

        return sorted[middle]
    }
    
    private func fetchPhysicalEffort(
        for workout: HKWorkout
    ) async -> [PhysicalEffortValue] {
 
        let associatedPredicate =
            HKQuery.predicateForObjects(
                from: workout
            )

        if let associated =
            try? await queryPhysicalEffort(
                matching: associatedPredicate
            ),
           !associated.isEmpty {
            return associated
        }


        let timePredicate =
            HKQuery.predicateForSamples(
                withStart: workout.startDate,
                end: workout.endDate,
                options: [
                    .strictStartDate,
                    .strictEndDate
                ]
            )

        return (
            try? await queryPhysicalEffort(
                matching: timePredicate
            )
        ) ?? []
    }

    private func queryPhysicalEffort(
        matching predicate: NSPredicate
    ) async throws -> [PhysicalEffortValue] {
        let effortType =
            HKQuantityType(.physicalEffort)

        let query =
            HKSampleQueryDescriptor<
                HKQuantitySample
            >(
                predicates: [
                    .quantitySample(
                        type: effortType,
                        predicate: predicate
                    )
                ],
                sortDescriptors: [
                    SortDescriptor(
                        \HKQuantitySample.startDate,
                        order: .forward
                    )
                ]
            )

        let samples = try await query.result(
            for: healthStore
        )

        let metUnit = HKUnit(
            from: "kcal/(kg*hr)"
        )

        return samples.map { sample in
            PhysicalEffortValue(
                startDate: sample.startDate,
                endDate: sample.endDate,
                metabolicEquivalent:
                    sample.quantity.doubleValue(
                        for: metUnit
                    )
            )
        }
    }
    
    private func manualRole(
        from workout: HKWorkout
    ) -> WorkoutRole? {
        guard
            let rawValue =
                workout.metadata?[
                    ManualWorkoutMetadataKey.role
                ] as? String,
            let role =
                WorkoutRole(rawValue: rawValue),
            role != .unknown
        else {
            return nil
        }

        return role
    }

    private func manualMinutes(
        _ key: String,
        from workout: HKWorkout
    ) -> Double? {
        guard
            let number =
                workout.metadata?[key]
                    as? NSNumber
        else {
            return nil
        }

        let value = number.doubleValue

        guard value.isFinite else {
            return nil
        }

        return max(0, value)
    }

    private func averageMETs(
        for workout: HKWorkout
    ) -> Double? {
        guard let quantity =
            workout.metadata?[
                HKMetadataKeyAverageMETs
            ] as? HKQuantity
        else {
            return nil
        }

        let metUnit = HKUnit(
            from: "kcal/(kg*hr)"
        )

        let value = quantity.doubleValue(
            for: metUnit
        )

        return value.isFinite
            ? max(0, value)
            : nil
    }
    
}

