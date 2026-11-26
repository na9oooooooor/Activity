import SwiftUI
import SwiftData
import TelemetryDeck

@main
struct ActivityHealthApp: App {
    init() {
        TelemetryDeck.initialize(config: .init(appID: "D11E1653-7DE6-4BD2-A095-7FFA3D8435A1"))
    }
    @AppStorage(AppLanguage.storageKey)
    private var language: AppLanguage = .system

    @AppStorage(
        AppAppearance.storageKey
    )
    private var appearanceRawValue =
        AppAppearance.system.rawValue
    @UIApplicationDelegateAdaptor(WorkoutBackgroundDelegate.self)
    private var workoutDelegate

    static let modelContainer: ModelContainer = {
        let schema = Schema([
            StoredWorkout.self,
            WorkoutRolePreference.self,
            DailyActivityRecord.self,
            StoredDailyCheckIn.self,
            AppSettings.self
        ])

        let configuration = ModelConfiguration(
            "ActivityLocal",
            schema: schema,
            isStoredInMemoryOnly: AppRuntime.isScreenshotMode,
            cloudKitDatabase: .none
        )

        do {
            let container = try ModelContainer(
                for: schema,
                configurations: [configuration]
            )

            if AppRuntime.isScreenshotMode {
                try ScreenshotDataSeeder.seed(modelContext: container.mainContext)
            }

            return container
        } catch {
            fatalError("Could not create the local activity database: \(error.localizedDescription)")
        }
    }()
    
    private var resolvedColorScheme:
        ColorScheme? {

        if AppRuntime.isScreenshotMode {
            return AppRuntime
                .screenshotUsesDarkMode
                ? .dark
                : .light
        }

        return AppAppearance(
            rawValue: appearanceRawValue
        )?.colorScheme
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .transformEnvironment(\.locale) { locale in
                    if let override = language.localeOverride {
                        locale = override
                    }
                }
                .preferredColorScheme(
                    resolvedColorScheme
                )
        }
        .modelContainer(Self.modelContainer)
    }
}
