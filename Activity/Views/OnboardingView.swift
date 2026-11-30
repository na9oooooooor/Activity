import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Environment(\.modelContext)
    private var modelContext

    @Bindable var healthKit:
        HealthKitService

    let onCompleted: () -> Void

    @State private var page = 0
    @State private var isWorking = false
    @State private var wantsSmartReminders = false
    @State private var wantsWorkoutUpdates = false
    private let lastPage = 3
    @State private var errorMessage:
        String?

    var body: some View {
        ZStack {
            ActivityTheme.background
                .ignoresSafeArea()

            VStack(spacing: 0) {
                pageIndicator
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                if page == 0 {
                    AppLanguagePicker()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.top, 12)
                }
                GeometryReader { geometry in
                    ScrollView(.vertical) {
                        Group {
                            switch page {
                            case 0:
                                introductionPage

                            case 1:
                                appleHealthPage
                                

                            case 2:
                                rollingWeekPage

                            default:
                                notificationsPage
                            }
                        }
                        .frame(
                            width:
                                max(
                                    0,
                                    geometry.size.width - 48
                                ),
                            alignment: .leading
                        )
                        .padding(.horizontal, 24)
                        .padding(.vertical, 20)
                    }
                    .id(page)
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(
                        .basedOnSize,
                        axes: .vertical
                    )
                    .clipped()
                }
                bottomNavigation
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .padding(.bottom, 18)
            }
        }
        .animation(
            .easeInOut(duration: 0.22),
            value: page
        )
        .interactiveDismissDisabled()
    }

    private var pageIndicator:
        some View {

        HStack(spacing: 8) {
            ForEach(0...lastPage, id: \.self) {
                index in

                Capsule()
                    .fill(
                        index == page
                            ? ActivityTheme.accent
                            : Color.secondary
                                .opacity(0.18)
                    )
                    .frame(
                        width:
                            index == page
                                ? 28
                                : 8,
                        height: 8
                    )
            }

            Spacer()
        }
        .animation(
            .easeInOut(duration: 0.2),
            value: page
        )
    }

    private var introductionPage:
        some View {

        VStack(
            alignment: .leading,
            spacing: 22
        ) {
            Spacer()
            
            Image("pebble_enough")
                .resizable()
                .scaledToFit()
                .frame(
                    maxWidth: .infinity,
                    maxHeight: 170
                )
                .accessibilityHidden(true)

            Text("Enough")
                .font(
                    .system(
                        size: 56,
                        weight: .bold,
                        design: .rounded
                    )
                )

            Text(
                """
                Do enough for your health. \
                Then rest.
                """
            )
            .font(.title2.weight(.medium))

            Text(
                """
                Pebble keeps the goal simple: understand what \
                counts, do what is useful, and stop when you \
                have done enough.
                """
            )
            .font(.body)
            .foregroundStyle(.secondary)
            .fixedSize(
                horizontal: false,
                vertical: true
            )

            Spacer()
        }
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
    }
    
    private var rollingWeekPage:
        some View {

        VStack(
            alignment: .leading,
            spacing: 20
        ) {
            Spacer()

            Image("pebble_movement")
                .resizable()
                .scaledToFit()
                .frame(
                    maxWidth: .infinity,
                    maxHeight: 150
                )
                .accessibilityHidden(true)

            Text("Your week moves with you")
                .font(.largeTitle.bold())

            Text(
                """
                Enough always looks at your latest seven \
                activity days. There is no weekly reset and \
                no streak to protect.
                """
            )
            .foregroundStyle(.secondary)

            rollingWeekIllustration
            guidanceSourceCard
            Text(
                """
                Older activity leaves naturally as a new day \
                begins. Pebble may suggest a small replacement \
                before your totals fall below their targets.
                """
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)

            Spacer()
        }
    }
    
    private var rollingWeekIllustration:
        some View {

        VStack(spacing: 12) {
            HStack(
                alignment: .bottom,
                spacing: 8
            ) {
                ForEach(0..<7, id: \.self) {
                    index in

                    RoundedRectangle(
                        cornerRadius: 7,
                        style: .continuous
                    )
                    .fill(
                        index < 2
                            ? Color.secondary
                                .opacity(0.14)
                            : ActivityTheme.accent
                                .opacity(0.32)
                    )
                    .frame(
                        maxWidth: .infinity,
                        minHeight:
                            index == 6
                                ? 48
                                : 34,
                        maxHeight:
                            index == 6
                                ? 48
                                : 34
                    )
                    .overlay {
                        if index == 6 {
                            RoundedRectangle(
                                cornerRadius: 7,
                                style: .continuous
                            )
                            .stroke(
                                ActivityTheme.accent,
                                lineWidth: 2
                            )
                        }
                    }
                }
            }

            HStack {
                Text("Leaves first")

                Spacer()

                Text("Today")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(
            ActivityTheme.surface,
            in: RoundedRectangle(
                cornerRadius: 20,
                style: .continuous
            )
        )
    }

    private var guidanceSourceCard: some View {
        VStack(
            alignment: .leading,
            spacing: 12
        ) {
            Label(
                "Your starting targets",
                systemImage: "checkmark.seal.fill"
            )
            .font(.headline)
            .foregroundStyle(ActivityTheme.accent)

            HStack(spacing: 24) {
                targetReference(
                    value: "150",
                    description: "aerobic minutes"
                )

                targetReference(
                    value: "2",
                    description: "strength days"
                )
            }

            Text(
                """
                These starting targets follow World Health Organization \
                guidance for adults. Enough measures them across your \
                latest seven days.
                """
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(
                horizontal: false,
                vertical: true
            )

            Text(
                """
                Both targets are adjustable later, so you can choose \
                what is appropriate for you.
                """
            )
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize(
                horizontal: false,
                vertical: true
            )

            Link(
                "Read the WHO guidance",
                destination: URL(
                    string: "https://www.who.int/publications-detail-redirect/9789240015128"
                )!
            )
            .font(.footnote.weight(.semibold))
        }
        .padding(16)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .background(
            ActivityTheme.surface,
            in: RoundedRectangle(
                cornerRadius: 18,
                style: .continuous
            )
        )
    }
    private func targetReference(
        value: String,
        description: LocalizedStringKey
    ) -> some View {
        VStack(
            alignment: .leading,
            spacing: 2
        ) {
            Text(value)
                .font(.title.bold())

            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
    }


    private var appleHealthPage: some View {
        VStack(
            alignment: .leading,
            spacing: 22
        ) {
            ZStack(alignment: .bottomTrailing) {
                Image("pebble_updating")
                    .resizable()
                    .scaledToFit()
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: 150
                    )
                    .accessibilityHidden(true)

                Image(
                    systemName:
                        "heart.text.square.fill"
                )
                .font(.title2)
                .foregroundStyle(.white)
                .padding(11)
                .background(
                    ActivityTheme.accent,
                    in: Circle()
                )
                .accessibilityHidden(true)
            }

            Text("Connect Apple Health")
                .font(.largeTitle.bold())

            Text(
                """
                Apple Health gives Enough the information it needs \
                to understand what already counts toward your week.
                """
            )
            .foregroundStyle(.secondary)
            .fixedSize(
                horizontal: false,
                vertical: true
            )

            VStack(
                alignment: .leading,
                spacing: 18
            ) {
                permissionRow(
                    icon: "figure.run",
                    text: "Workouts and exercise minutes"
                )

                permissionRow(
                    icon: "shoeprints.fill",
                    text:
                        "Steps for everyday movement context"
                )

                permissionRow(
                    icon: "hand.raised.fill",
                    text:
                        "You control access in Apple Health"
                )
            }
            .padding(18)
            .frame(
                maxWidth: .infinity,
                alignment: .leading
            )
            .background(
                ActivityTheme.surface,
                in: RoundedRectangle(
                    cornerRadius: 20,
                    style: .continuous
                )
            )

            Label {
                Text(
                    """
                    Enough keeps imported health information on this \
                    device and does not store it in iCloud.
                    """
                )
            } icon: {
                Image(systemName: "lock.fill")
                    .foregroundStyle(
                        ActivityTheme.accent
                    )
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            WorkoutBirthYearPicker()
            if healthKit.accessState == .unavailable {
                Text("Apple Health is unavailable on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func permissionRow(
        icon: String,
        text: LocalizedStringKey
    ) -> some View {

        Label(text, systemImage: icon)
            .font(.body.weight(.medium))
    }
        private var notificationsPage: some View {
            VStack(alignment: .leading, spacing: 20) {
                Text("Notifications")
                    .font(.largeTitle.bold())

                Text("Smart reminders suggest useful activity. Workout updates confirm when a newly detected workout joins your rolling week.")
                    .foregroundStyle(.secondary)

                VStack(spacing: 16) {
                    Toggle(isOn: $wantsSmartReminders) {
                        Label("Smart reminders", systemImage: "bell.badge.fill")
                    }

                    Divider()

                    Toggle(isOn: $wantsWorkoutUpdates) {
                        Label("New workout updates", systemImage: "figure.run.circle.fill")
                    }
                }
                .activityCard()
                .disabled(isWorking)
            }
        }

    
    private var showsHealthConnect: Bool {
        page == 1
            && healthKit.accessState != .requestFinished
            && healthKit.accessState != .unavailable
    }

    private var primaryActionTitle: LocalizedStringKey {
        if showsHealthConnect { return "Connect Apple Health" }
        if page == lastPage { return "Start" }
        return "Continue"
    }

    private var bottomNavigation: some View {
        VStack(spacing: 10) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }

            HStack(spacing: 12) {
                if page > 0 {
                    Button {
                        errorMessage = nil
                        page -= 1
                    } label: {
                        Label("Back", systemImage: "chevron.left")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }

                Button {
                    Task { await advance() }
                } label: {
                    Group {
                        if isWorking {
                            ProgressView()
                        } else {
                            Text(primaryActionTitle)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            if showsHealthConnect {
                Button("Skip for now") {
                    errorMessage = nil
                    page = 2
                }
                .buttonStyle(.plain)
                .foregroundStyle(ActivityTheme.accent)
                .padding(.vertical, 8)
            }
        }
        .disabled(isWorking)
    }
        
        private func requestNotificationPermissionIfNeeded() async -> Bool {
            guard wantsSmartReminders || wantsWorkoutUpdates else { return false }

            let reminders = ReminderService()
            await reminders.refreshPermission()

            if reminders.permissionState == .notRequested {
                return await reminders.requestPermission()
            }

            return reminders.permissionState == .allowed
        }


    private func advance() async {
        guard !isWorking else { return }

        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        if showsHealthConnect {
            await healthKit.requestReadAccess()

            guard healthKit.accessState == .requestFinished else {
                errorMessage = healthKit.accessState.message
                return
            }
        }

        if page < lastPage {
            page += 1
            return
        }

        let notificationsAllowed = await requestNotificationPermissionIfNeeded()

        do {
            let repository = ActivityRepository(modelContext: modelContext)
            try repository.completeOnboarding(ageBand: .adult18To64)

            let defaults = UserDefaults.standard
            defaults.set(notificationsAllowed && wantsSmartReminders, forKey: ReminderService.enabledKey)
            defaults.set(notificationsAllowed && wantsWorkoutUpdates, forKey: WorkoutNotificationService.enabledKey)

            onCompleted()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
