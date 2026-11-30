import UIKit
import HealthKit
import SwiftData
import OSLog

@MainActor
final class WorkoutBackgroundDelegate: NSObject, UIApplicationDelegate {
    static let healthKit = HealthKitService()
    static let dashboard = DashboardController()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        Self.startIfReady()
        return true
    }

    static func startIfReady() {
        guard !AppRuntime.isScreenshotMode,
              HKHealthStore.isHealthDataAvailable()
        else { return }

        let context = ActivityHealthApp.modelContainer.mainContext
        guard let settings = try? context.fetch(FetchDescriptor<AppSettings>()),
              settings.contains(where: {
                  $0.settingsID == "primary" && $0.hasCompletedOnboarding
              })
        else { return }

        healthKit.startObservingWorkoutChanges {
            await Self.processWorkoutChange()
        }
    }

    private static func processWorkoutChange() async {
        if healthKit.accessState == .checking {
            await healthKit.refreshAccessState()
        }
        guard healthKit.accessState == .requestFinished else { return }

        let now = Date.now
        let context = ActivityHealthApp.modelContainer.mainContext
        let repository = ActivityRepository(modelContext: context)
        let before = try? repository.loadDashboardInput(now: now)

        do {
            let result = try await healthKit.importHealthData(
                using: repository,
                now: now,
                includeDailyMovement: false,
                scope: .recentWorkouts
            )

            let after = try? repository.loadDashboardInput(now: now)
            let newlyMetTargets = meetsTargets(before) == false && meetsTargets(after) == true
            if newlyMetTargets {
                CompletionCelebration.reset()
            }
            if let after {
                dashboard.applyObservedInput(after)
            }

            async let workoutNotification: Void = WorkoutNotificationService().notifyAboutNewWorkouts(
                count: result.insertedCount,
                strengthLogged: result.insertedStrengthCount > 0,
                newlyMetTargets: newlyMetTargets
            )
            async let smartReminder: Void = updateSmartReminder()
            _ = await (workoutNotification, smartReminder)
        } catch {
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "Enough", category: "HealthKit")
                .error("Background workout import failed. Error code: \((error as NSError).code, privacy: .public)")
        }
    }

    private static func meetsTargets(_ input: DashboardInput?) -> Bool? {
        input.map {
            $0.snapshot.moderateEquivalentMinutes >= $0.targets.aerobicMinimumMinutes
                && $0.snapshot.strengthDays >= $0.targets.strengthMinimumDays
        }
    }

    static func updateSmartReminder() async {
        let defaults = UserDefaults.standard
        let reminders = ReminderService()

        guard defaults.bool(forKey: ReminderService.enabledKey) else {
            reminders.cancelScheduledReminder()
            return
        }

        _ = await reminders.updateSmartReminder(
            enabled: true,
            preferredHour: defaults.object(forKey: ReminderService.hourKey) as? Int ?? 18,
            preferredMinute: defaults.object(forKey: ReminderService.minuteKey) as? Int ?? 0,
            snapshot: dashboard.input?.snapshot,
            assessment: dashboard.assessment
        )
    }
}
