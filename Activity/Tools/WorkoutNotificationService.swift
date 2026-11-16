import Foundation
import UIKit
import UserNotifications
import OSLog

@MainActor
struct WorkoutNotificationService {
    static let enabledKey =
        "enough.workout-notifications.enabled"

    private let center =
        UNUserNotificationCenter.current()

    private static var schedulingTask: Task<Void, Never>?
    
    func notifyAboutNewWorkouts(
        count: Int,
        strengthLogged: Bool,
        newlyMetTargets: Bool
    ) async {
        guard count > 0,
              UserDefaults.standard.bool(
                forKey: Self.enabledKey
              ),
              UIApplication.shared
                .applicationState != .active
        else {
            return
        }

        let settings =
            await center.notificationSettings()

        switch settings.authorizationStatus {
        case .authorized,
             .provisional,
             .ephemeral:
            break

        case .notDetermined,
             .denied:
            return

        @unknown default:
            return
        }

        let content =
            UNMutableNotificationContent()

        let soundName: String

        if newlyMetTargets {
            content.title = AppLanguage.localized("Targets met")
            content.body = AppLanguage.localized("You’ve covered your goals. Pebble’s in the hammock.")
            soundName = "targets_met"
        } else if strengthLogged {
            content.title = AppLanguage.localized("Strength logged")
            content.body = AppLanguage.localized("Nice work. Your strength workout is in.")
            soundName = "strength_logged"
        } else {
            content.title = AppLanguage.localized("Workout added")
            content.body = AppLanguage.localized("Nice work. Your workout is now part of your rolling 7 days.")
            soundName = "workout_added"
        }

        let bundledSound = [soundName, "workout_added"].first { name in
            Bundle.main.url(forResource: name, withExtension: "wav") != nil
        }

        content.sound = bundledSound.map { name in
            UNNotificationSound(named: UNNotificationSoundName(rawValue: "\(name).wav"))
        } ?? .default

        content.threadIdentifier =
            "enough.workout-updates"

        let priority = newlyMetTargets ? 2 : (strengthLogged ? 1 : 0)
        let previous = Self.schedulingTask

        let task = Task { @MainActor in
            await previous?.value

            let requests = await center.pendingNotificationRequests()
            let pending = requests.first {
                $0.content.threadIdentifier == content.threadIdentifier
            }

            if let pendingPriority = pending?.content.userInfo["workoutPriority"] as? Int,
               pendingPriority >= priority {
                return
            }

            content.userInfo["workoutPriority"] = priority
            guard UIApplication.shared.applicationState != .active else { return }

            let reservedCompletionSound = newlyMetTargets
                && settings.soundSetting == .enabled
                && !CompletionCelebration.soundHandled

            if reservedCompletionSound {
                CompletionCelebration.soundHandled = true
            } else if newlyMetTargets {
                content.sound = nil
            }
            let request = UNNotificationRequest(
                identifier: pending?.identifier ?? "enough.workout-update.\(UUID().uuidString)",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            )

            do {
                try await center.add(request)
            } catch {
                if reservedCompletionSound {
                    CompletionCelebration.soundHandled = false
                }
                Logger(
                    subsystem: Bundle.main.bundleIdentifier ?? "Enough",
                    category: "Notifications"
                ).error("Workout alert scheduling failed. Error code: \((error as NSError).code, privacy: .public)")
            }
        }

        Self.schedulingTask = task
        await task.value
    }
}

@MainActor
enum CompletionCelebration {
    static var revealPlayed: Bool {
        get { UserDefaults.standard.bool(forKey: "enough.completionRevealPlayed") }
        set { UserDefaults.standard.set(newValue, forKey: "enough.completionRevealPlayed") }
    }

    static var soundHandled: Bool {
        get { UserDefaults.standard.bool(forKey: "enough.completionSoundHandled") }
        set { UserDefaults.standard.set(newValue, forKey: "enough.completionSoundHandled") }
    }

    static func reset() {
        revealPlayed = false
        soundHandled = false
    }
}
