import SwiftUI
import SwiftData
import StoreKit
import UIKit

private enum AppTab: Hashable {
    case today
    case trends
}


struct ContentView: View {
    @State private var healthKit = WorkoutBackgroundDelegate.healthKit
    @State private var dashboard = WorkoutBackgroundDelegate.dashboard
    @State private var showingExplanation = false
    @State private var selectedTab: AppTab = .today
    @State private var showingSettings = false
    @State private var dashboardRefreshTask: Task<Void, Never>?
    @State private var pendingDashboardRefreshes: Set<HealthKitImportScope> = []
    @State private var showingWidgetIntroduction = false
    @AppStorage("enough.hasSeenWidgetIntroduction.1_8")
    private var hasSeenWidgetIntroduction = false
    private let supportEmail = "alali.nasx@gmail.com"
    @State private var showingSettingsPaywall = false
    @State private var purchases = PurchaseManager()
    @State private var showingTodayPaywall = false
    @State private var hasObservedInitialAssessment = false
    @State private var reviewRequestPending = false
    @State private var showingOfferCodeRedemption = false
    @Query private var savedSettings: [AppSettings]
    @AppStorage(
        AppAppearance.storageKey
    )
    private var appearanceRawValue =
        AppAppearance.system.rawValue
    @Environment(\.requestReview) private var requestReview
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    private var onboardingPresented: Binding<Bool> {

        Binding(
            get: {
                savedSettings.first?
                    .hasCompletedOnboarding
                    != true
            },
            set: { _ in }
        )
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            todayTab
                .tabItem {
                    Label(
                        AppLanguage.localized("Today", locale: locale),
                        systemImage: "circle"
                    )
                }
                .tag(AppTab.today)
            
            NavigationStack {
                TrendsView(
                    purchases: purchases,
                    healthKit: healthKit,
                    dashboardInput: dashboard.input,
                    onWorkoutsChanged: {
                        dashboard.loadStoredData(
                            modelContext:
                                modelContext
                        )
                    },
                    onShowSettings: {
                        showingSettings = true
                    }
                )
            }
            .toolbar(
                .hidden,
                for: .navigationBar
            )
            .tabItem {
                Label(
                    AppLanguage.localized("Trends", locale: locale),
                    systemImage:
                        "chart.bar.xaxis"
                )
            }
            .tag(AppTab.trends)
        }
        .tint(ActivityTheme.accent)
        .stableTabBar()
        .onOpenURL { url in
            guard url.scheme == "enough", url.host == "today" else { return }
            selectedTab = .today
        }
        .onChange(
            of: dashboard.assessment
        ) { oldAssessment, newAssessment in
            guard let newAssessment else {
                return
            }

            guard hasObservedInitialAssessment
            else {
                hasObservedInitialAssessment = true
                return
            }

            let wasSafelyCovered =
                oldAssessment?
                    .recommendation
                    .reason == .targetsMet

            let isNowSafelyCovered =
                newAssessment.status
                    == .meetingTargets
                && newAssessment
                    .recommendation
                    .reason == .targetsMet

            guard !wasSafelyCovered,
                  isNowSafelyCovered
            else {
                return
            }

            Task {
                await considerReviewPrompt()
            }
        }
        .task {
            if savedSettings.first?.hasCompletedOnboarding == true {
                presentWidgetIntroductionIfNeeded()
            }

            if AppRuntime.isScreenshotMode || onboardingPresented.wrappedValue {
                await prepareDashboard()
                await updateSmartReminder()
            }

            if AppRuntime.isScreenshotMode,
               AppRuntime.screenshotScenario == .paywall {
                showingTodayPaywall = true
            }
        }
        .task {
            await purchases.prepare()

            PlusAppIconManager.synchronize(
                isPlusActive:
                    purchases.hasPlusAccess
            )
        }
        .onChange(
            of: purchases.hasPlusAccess
        ) { _, hasPlusAccess in
            PlusAppIconManager.synchronize(
                isPlusActive: hasPlusAccess
            )
        }        .onChange(
            of: smartReminderFingerprint
        ) { _, _ in
            Task {
                await updateSmartReminder()
            }
        }
        .onChange(of: scenePhase, initial: true) { oldPhase, newPhase in
            guard !AppRuntime.isScreenshotMode,
                  newPhase == .active,
                  savedSettings.first?.hasCompletedOnboarding == true
            else { return }

            ReviewPromptManager.recordUseDay()

            Task {
                await prepareDashboard()
                await updateSmartReminder()
            }

            if oldPhase != newPhase {
                Task {
                    await purchases.refreshEntitlements()
                }
            }
        }
        .sheet(
            isPresented:
                $showingExplanation
        ) {
            if let input = dashboard.input,
               let assessment =
                dashboard.assessment {
                
                ActivityExplanationView(
                    input: input,
                    assessment: assessment,
                    recommendationReason:
                        reasonText(
                            for: assessment
                        )
                )
                .presentationDetents([
                    .medium,
                    .large
                ])
            }
        }
        .fullScreenCover(
            isPresented: onboardingPresented,
            onDismiss: presentWidgetIntroductionIfNeeded
        ) {
            OnboardingView(
                healthKit: healthKit
            ) {
                Task {
                    await prepareDashboard(scope: .fullHistory)
                    startWorkoutObservation()
                    await updateSmartReminder()
                }
            }
        }
        .sheet(isPresented: $showingWidgetIntroduction, onDismiss: {
            hasSeenWidgetIntroduction = true
        }) {
            WidgetIntroductionView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(
            isPresented:
                $showingTodayPaywall
        ) {
            EnoughPlusView(
                purchases: purchases
            )
            .presentationDetents([
                .large
            ])
            .presentationDragIndicator(
                .visible
            )
        }
        .sheet(
            isPresented:
                $showingSettings
        ) {
            let selectedScheme = AppAppearance(
                rawValue: appearanceRawValue
            )?.colorScheme

            let screenshotScheme: ColorScheme =
                AppRuntime.screenshotUsesDarkMode ? .dark : .light

            settingsSheet
                .preferredColorScheme(
                    AppRuntime.isScreenshotMode ? screenshotScheme : selectedScheme
                )
        }
    }

    // MARK: - Apple Health

    @ViewBuilder
    private var appleHealthSection:
        some View {

        Section("Apple Health") {
            switch healthKit.accessState {
            case .checking:
                ProgressView(
                    "Checking Apple Health…"
                )

            case .unavailable:
                Label(
                    healthKit.accessState.message,
                    systemImage:
                        "heart.slash"
                )
                .foregroundStyle(.secondary)

            case .readyToRequest,
                 .failed(_):
                Text(
                    healthKit.accessState.message
                )
                .foregroundStyle(.secondary)

                Button {
                    Task {
                        await requestAccess()
                    }
                } label: {
                    Text(
                        "Connect Apple Health"
                    )
                }
                .disabled(
                    !healthKit
                        .accessState
                        .canRequest
                )

            case .requesting:
                HStack {
                    ProgressView()

                    Text(
                        "Waiting for permission…"
                    )
                }

            case .requestFinished:
                Label(
                    "Apple Health request completed",
                    systemImage:
                        "checkmark.circle"
                )
                .foregroundStyle(.secondary)

                Button {
                    Task {
                        await refreshDashboard()
                    }
                } label: {
                    Label(
                        "Refresh Activity",
                        systemImage:
                            "arrow.clockwise"
                    )
                }
                .disabled(
                    dashboard.state.isLoading
                )
            }
        }
    }

    // MARK: - Loading and errors

    @ViewBuilder
    private var dashboardStateSection:
        some View {

        if dashboard.state.isLoading {
            Section {
                HStack {
                    ProgressView()

                    Text(
                        "Updating activity…"
                    )
                }
            }
        }

        if let error =
            dashboard.state.errorMessage {

            Section {
                Text(error)
                    .foregroundStyle(.red)

                Button("Try Again") {
                    Task {
                        await refreshDashboard()
                    }
                }
            }
        }
    }

    // MARK: - Activity Health

    private func activityHealthSection(
        input: DashboardInput,
        assessment: ActivityAssessment
    ) -> some View {
        Section{
            Text(LocalizedStringKey(assessment.status.rawValue))
                .font(.title2)
                .fontWeight(.semibold)

            Text(
                reasonText(
                    for: assessment
                )
            )
            .foregroundStyle(.secondary)
            
            if input.usesCustomActivityTargets {
                Label(
                    "Personal targets active",
                    systemImage: "slider.horizontal.3"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            LabeledContent(
                "Aerobic",
                value:
                    """
                    \(Int(
                        input.snapshot
                            .moderateEquivalentMinutes
                            .rounded()
                    )) / \(Int(
                        input.targets
                            .aerobicMinimumMinutes
                            .rounded()
                    )) min
                    """
            )

            LabeledContent(
                "Strength",
                value:
                    """
                    \(input.snapshot.strengthDays) / \
                    \(input.targets.strengthMinimumDays) days
                    """
            )
        } header: {
            HStack {
                Text(
                    input.usesCustomActivityTargets
                        ? "Your Activity Targets"
                        : "Activity Health"
                )
                Spacer()

                Button {
                    showingExplanation = true
                } label: {
                    Image(
                        systemName: "info.circle"
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "How Activity Health is calculated"
                )
            }
        }
    }

    // MARK: - Today

    
    @MainActor
    private func considerReviewPrompt()
        async {

        guard ReviewPromptManager.isEligible,
              !reviewRequestPending,
              scenePhase == .active,
              selectedTab == .today,
              dashboard.state == .ready,
              dashboard.assessment?
                .recommendation
                .reason == .targetsMet,
              savedSettings.first?
                .hasCompletedOnboarding
                == true,
              !showingSettings,
              !showingSettingsPaywall,
              !showingTodayPaywall,
              !showingWidgetIntroduction,
              !showingExplanation
        else {
            return
        }

        reviewRequestPending = true

        /*
         Let the completed dashboard settle before showing
         any system interface.
         */
        try? await Task.sleep(
            for: .seconds(2)
        )

        guard scenePhase == .active,
              selectedTab == .today,
              dashboard.assessment?
                .recommendation
                .reason == .targetsMet,
              !showingSettings,
              !showingSettingsPaywall,
              !showingTodayPaywall,
              !showingWidgetIntroduction,
              !showingExplanation
        else {
            reviewRequestPending = false
            return
        }

        ReviewPromptManager
            .markPromptRequested()

        requestReview()

        reviewRequestPending = false
    }

    // MARK: - Personal baseline

    private func personalBaselineSection(
        comparison:
            PersonalBaselineComparison
    ) -> some View {
        Section("Compared with you") {
            comparisonRow(
                title: "Aerobic",
                comparison:
                    comparison.aerobic,
                unit: "min/week",
                decimalPlaces: 0
            )

            comparisonRow(
                title: "Steps",
                comparison:
                    comparison.steps,
                unit: "steps/day",
                decimalPlaces: 0
            )

            comparisonRow(
                title: "Stand hours",
                comparison:
                    comparison.standHours,
                unit: "hours/day",
                decimalPlaces: 1
            )

            Text(
                """
                Last 7 completed days compared with your \
                preceding 90 days.
                """
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func comparisonRow(
        title: String,
        comparison:
            PersonalMetricComparison?,
        unit: String,
        decimalPlaces: Int
    ) -> some View {
        if let comparison {
            VStack(
                alignment: .leading,
                spacing: 4
            ) {
                HStack {
                    Text(LocalizedStringKey(title))

                    Spacer()

                    Text(
                        changeText(
                            comparison
                                .percentChange
                        )
                    )
                    .fontWeight(.semibold)
                }

                Text(
                    """
                    \(formatValue(
                        comparison.currentValue,
                        decimalPlaces:
                            decimalPlaces
                    )) vs usual \(formatValue(
                        comparison.usualValue,
                        decimalPlaces:
                            decimalPlaces
                    )) \(AppLanguage.text(unit))
                    """
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        } else {
            LabeledContent(
                title,
                value:
                    "Not enough history"
            )
        }
    }

    // MARK: - Movement

    private func movementSection(
        input: DashboardInput
    ) -> some View {
        Section("Movement today") {
            if let steps =
                input.snapshot.recordedStepsToday {

                LabeledContent(
                    "Steps",
                    value:
                        steps.formatted()
                )
            } else {
                LabeledContent(
                    "Steps",
                    value: "No accessible data"
                )
            }
        }
    }

    // MARK: - Navigation
    
    
    
    private var settingsButton:
        some View {

        Button {
            showingSettings = true
        } label: {
            Image(
                systemName:
                    "gearshape"
            )
            .font(.subheadline.bold())
            .foregroundStyle(
                ActivityTheme.accent
            )
            .frame(
                width: 44,
                height: 44
            )
            .background(
                ActivityTheme.surface,
                in: Circle()
            )
            .overlay {
                Circle()
                    .stroke(
                        ActivityTheme.divider,
                        lineWidth: 0.75
                    )
            }
        }
        .accessibilityLabel("Settings")
    }
    
    
        
    private var todayTab:
        some View {

        NavigationStack {
            Group {
                if let input = dashboard.input,
                   let assessment =
                    dashboard.assessment {

                    TodayDashboardView(
                        input: input,
                        assessment: assessment,
                        canCelebrate: selectedTab == .today
                            && !showingSettings
                            && !showingExplanation
                            && !showingTodayPaywall
                            && !showingWidgetIntroduction
                            && !onboardingPresented.wrappedValue,
                        hasPlusAccess:
                            purchases.hasPlusAccess,
                        recommendationReason:
                            reasonText(
                                for: assessment
                            ),
                        onShowExplanation: {
                            showingExplanation = true
                        },
                        onShowSettings: {
                            showingSettings = true
                        },
                        onShowPaywall: {
                            showingTodayPaywall = true
                        },
                        lastSuccessfulWorkoutCheck: AppRuntime.isScreenshotMode
                            ? input.windowEnd
                            : healthKit.lastSuccessfulWorkoutCheck,
                        onRefresh: {
                            await refreshDashboard(scope: .recentWorkouts)
                        }
                        
        
                    )
                } else if let errorMessage =
                            dashboard.state.errorMessage {

                    initialLoadFailureView(
                        message: errorMessage
                    )
                } else {
                    ZStack {
                        ActivityTheme.background
                            .ignoresSafeArea()

                        ProgressView()
                            .controlSize(.large)
                            .tint(
                                ActivityTheme.accent
                            )
                            .accessibilityLabel(
                                "Updating activity"
                            )
                    }
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(
                .inline
            )
            .toolbar(
                .hidden,
                for: .navigationBar
            )
        }
    }
    private var activePlusPlanTitle: String {
        if purchases.purchasedProductIDs.contains(
            EnoughProductID.lifetime.rawValue
        ) {
            return AppLanguage.localized("Lifetime", locale: locale)
        }

        if purchases.purchasedProductIDs.contains(
            EnoughProductID.yearly.rawValue
        ) {
            return AppLanguage.localized("Yearly", locale: locale)
        }

        if purchases.purchasedProductIDs.contains(
            EnoughProductID.monthly.rawValue
        ) {
            return AppLanguage.localized("Monthly", locale: locale)
        }

        return AppLanguage.localized("Active", locale: locale)
    }

    private var hasRenewingPlusSubscription:
        Bool {

        purchases.purchasedProductIDs.contains(
            EnoughProductID.yearly.rawValue
        )
        || purchases.purchasedProductIDs.contains(
            EnoughProductID.monthly.rawValue
        )
    }
    private func startWorkoutObservation() {
        guard healthKit.accessState == .requestFinished else { return }
        WorkoutBackgroundDelegate.startIfReady()
    }
    
    private func initialLoadFailureView(
        message: String
    ) -> some View {

        VStack(spacing: 20) {
            Spacer()

            Image("pebble_no_data")
                .resizable()
                .scaledToFit()
                .frame(
                    width: 160,
                    height: 160
                )
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text(
                    "We couldn’t update your week"
                )
                .font(.title2.bold())
                .multilineTextAlignment(
                    .center
                )

                Text(message)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(
                        .center
                    )
            }

            Button {
                Task {
                    await refreshDashboard()
                }
            } label: {
                Label(
                    "Try Again",
                    systemImage:
                        "arrow.clockwise"
                )
                .frame(
                    maxWidth: .infinity
                )
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button {
                showingSettings = true
            } label: {
                Text("Open Settings")
            }

            Spacer()
            Spacer()
        }
        .padding(32)
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity
        )
        .background(
            ActivityTheme.background
                .ignoresSafeArea()
        )
    }
    
    private func lockedSettingsRow(
        title: String,
        systemImage: String
    ) -> some View {
        HStack(spacing: 12) {
            Label(
                title,
                systemImage: systemImage
            )

            Spacer()

            Text("PLUS")
                .font(
                    .caption2.weight(.bold)
                )
                .foregroundStyle(
                    ActivityTheme.accent
                )
                .padding(
                    .horizontal,
                    7
                )
                .padding(
                    .vertical,
                    3
                )
                .background(
                    ActivityTheme.accent
                        .opacity(0.12),
                    in: Capsule()
                )

            Image(systemName: "lock.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(.primary)
        .contentShape(Rectangle())
    }
        private var settingsSheet:
            some View {

        NavigationStack {
            Form {
                Section {
                    if purchases.hasPlusAccess {
                        Label {
                            VStack(
                                alignment: .leading,
                                spacing: 3
                            ) {
                                Text("Enough Plus active")
                                    .foregroundStyle(
                                        .primary
                                    )

                                Text(activePlusPlanTitle)
                                    .font(.footnote)
                                    .foregroundStyle(
                                        .secondary
                                    )
                            }
                        } icon: {
                            Image(
                                systemName:
                                    "checkmark.seal.fill"
                            )
                            .foregroundStyle(
                                ActivityTheme.success
                            )
                        }

                        if hasRenewingPlusSubscription {
                            Link(
                                destination: URL(
                                    string:
                                        "https://apps.apple.com/account/subscriptions"
                                )!
                            ) {
                                Label(
                                    "Manage Subscription",
                                    systemImage:
                                        "person.crop.circle"
                                )
                            }
                        }
                    } else {
                        Button {
                            showingSettingsPaywall = true
                        } label: {
                            HStack {
                                Label(
                                    "Explore Enough Plus",
                                    systemImage:
                                        "sparkles"
                                )

                                Spacer()

                                Text("See plans")
                                    .font(.subheadline)
                                    .foregroundStyle(
                                        .secondary
                                    )
                            }
                        }
                    }
                    Button {
                        showingOfferCodeRedemption = true
                    } label: {
                        Label(
                            "Redeem Offer Code",
                            systemImage: "ticket"
                        )
                    }
                    Button {
                        Task {
                            await purchases
                                .restorePurchases()
                        }
                    } label: {
                        Label(
                            "Restore Purchases",
                            systemImage:
                                "arrow.clockwise"
                        )
                    }

                    if let error =
                        purchases.errorMessage {

                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(
                                ActivityTheme.caution
                            )
                    }
                } header: {
                    Text("Enough Plus")
                } footer: {
                    Text(
                        """
                        Today, your 7-day progress, workout classifications, \
                        reminders, and appearance options remain free.
                        """
                    )
                }
                
                appleHealthSection
                
                Section("Reminders") {
                    NavigationLink {
                        ReminderSettingsView(
                            snapshot:
                                dashboard.input?.snapshot,
                            assessment:
                                dashboard.assessment
                        )
                    } label: {
                        Label(
                            "Reminders",
                            systemImage: "bell"
                        )
                    }
                }

                Section("Activity") {
                    NavigationLink {
                        GuidanceSettingsView()
                    } label: {
                        Label(
                            "Guidance",
                            systemImage:
                                "person.text.rectangle"
                        )
                    }

                    if purchases.hasPlusAccess {
                        NavigationLink {
                            ActivityTargetSettingsView {
                                dashboard.loadStoredData(
                                    modelContext:
                                        modelContext
                                )
                            }
                        } label: {
                            Label(
                                "Activity Targets",
                                systemImage: "target"
                            )
                        }
                    } else {
                        Button {
                            showingSettingsPaywall = true
                        } label: {
                            lockedSettingsRow(
                                title: "Activity Targets",
                                systemImage: "target"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if purchases.hasPlusAccess {
                        NavigationLink {
                            ActivityDaySettingsView(
                                healthKit: healthKit,
                                dashboard: dashboard
                            )
                        } label: {
                            Label(
                                "Activity Day",
                                systemImage: "clock"
                            )
                        }
                    } else {
                        Button {
                            showingSettingsPaywall = true
                        } label: {
                            lockedSettingsRow(
                                title: "Activity Day",
                                systemImage: "clock"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                Section("Workout Intensity") {
                    WorkoutBirthYearPicker()
                    NavigationLink {
                        WorkoutHeartRateSettingsView(
                            healthKit: healthKit,
                            onSaved: {
                                await refreshDashboard()
                            }
                        )
                    } label: {
                        Text("Heart-rate thresholds")
                    }
                }
                
                Section("Workouts") {
                    NavigationLink {
                        WorkoutClassificationSettingsView {
                            dashboard.loadStoredData(
                                modelContext: modelContext
                            )
                        }
                    } label: {
                        Label(
                            "Workout Classifications",
                            systemImage:
                                "list.bullet.rectangle"
                        )
                    }

                }
                
                Section {
                    Picker(
                        "Appearance",
                        selection:
                            $appearanceRawValue
                    ) {
                        ForEach(
                            AppAppearance.allCases
                        ) { appearance in
                            Text(appearance.title)
                                .tag(appearance.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Appearance")
                } footer: {
                    Text(
                        """
                        System follows your device appearance. \
                        Light and Dark remain selected until you change them.
                        """
                    )
                }
                Section("Language") {
                    AppLanguagePicker()
                }
                Section("Support") {
                    if let url = URL(
                        string: "mailto:\(supportEmail)?subject=Enough%20Support"
                    ) {
                        Link(destination: url) {
                            Label("Email Us", systemImage: "envelope")
                        }
                    }
                }
                Section("About") {
                    NavigationLink {
                        WidgetIntroductionView()
                    } label: {
                        Label("Add the Enough widget", systemImage: "square.grid.2x2")
                    }
                    NavigationLink {
                        HowEnoughWorksView()
                    } label: {
                        Label(
                            "How Enough Works",
                            systemImage: "info.circle"
                        )
                    }

                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(
                    placement:
                        .cancellationAction
                ) {
                    Button("Done") {
                        showingSettings = false
                    }
                }
            }
            .sheet(
                isPresented:
                    $showingSettingsPaywall
            ) {
                EnoughPlusView(
                    purchases: purchases
                )
                .presentationDetents([
                    .large
                ])
                .presentationDragIndicator(
                    .visible
                )
            }
        }.offerCodeRedemption(
            isPresented:
                $showingOfferCodeRedemption
        ) { _ in
            Task {
                await purchases
                    .refreshEntitlements()
            }
        }
    }
    // MARK: - Smart reminders

    private var smartReminderFingerprint:
        String {

        guard let input = dashboard.input,
              let assessment =
                dashboard.assessment
        else {
            return "unavailable"
        }

        let snapshot = input.snapshot

        return [
            assessment
                .recommendation
                .reason
                .rawValue,
            snapshot.recordState.rawValue,
            String(
                snapshot
                    .daysSinceLastTargetActivity
                    ?? -1
            ),
            String(
                snapshot
                    .aerobicMinutesExpiringSoon
            ),
            String(
                snapshot
                    .strengthDaysExpiringSoon
            ),
        
        ]
        .joined(separator: "|")
    }

    private func updateSmartReminder() async {
        await WorkoutBackgroundDelegate.updateSmartReminder()
    }


    // MARK: - Actions
    private func presentWidgetIntroductionIfNeeded() {
        guard !AppRuntime.isScreenshotMode,
              !hasSeenWidgetIntroduction,
              savedSettings.first?.hasCompletedOnboarding == true
        else { return }

        showingWidgetIntroduction = true
    }

    private func prepareDashboard(scope: HealthKitImportScope = .recentWorkouts) async {
        if AppRuntime.isScreenshotMode {
            dashboard.loadStoredData(
                modelContext: modelContext,
                now: AppRuntime.now
            )
            return
        }

        await healthKit.refreshAccessState()
        startWorkoutObservation()

        if dashboard.input == nil {
            dashboard.loadStoredData(modelContext: modelContext)
        }

        if scenePhase == .active,
           healthKit.accessState == .requestFinished {
            await refreshDashboard(scope: scope)
        } else {
            dashboard.loadStoredData(modelContext: modelContext)
        }
    }

    private func requestAccess() async {
        await healthKit.requestReadAccess()

        guard healthKit.accessState
            == .requestFinished
        else {
            return
        }

        await refreshDashboard()
        startWorkoutObservation()
    }

    private func refreshDashboard(scope: HealthKitImportScope = .fullHistory) async {
        if AppRuntime.isScreenshotMode {
            dashboard.loadStoredData(modelContext: modelContext, now: AppRuntime.now)
            return
        }

        pendingDashboardRefreshes.insert(scope)

        if let running = dashboardRefreshTask {
            await running.value
            return
        }

        let task = Task { @MainActor in
            defer {
                pendingDashboardRefreshes.removeAll()
                dashboardRefreshTask = nil
            }

            while !pendingDashboardRefreshes.isEmpty {
                let nextScope: HealthKitImportScope =
                    pendingDashboardRefreshes.contains(.recentWorkouts)
                    ? .recentWorkouts
                    : .fullHistory
                pendingDashboardRefreshes.remove(nextScope)

                if healthKit.accessState != .requestFinished {
                    await healthKit.refreshAccessState()
                }

                guard healthKit.accessState == .requestFinished else {
                    if dashboard.input == nil {
                        dashboard.loadStoredData(modelContext: modelContext)
                    }
                    return
                }

                await dashboard.refresh(
                    healthKit: healthKit,
                    modelContext: modelContext,
                    scope: nextScope
                )
            }
        }

        dashboardRefreshTask = task
        await task.value
    }

    // MARK: - Formatting

    private func changeText(
        _ percentage: Double?
    ) -> String {
        guard let percentage else {
            return "No usual value"
        }

        if abs(percentage) < 0.5 {
            return "About usual"
        }

        let arrow =
            percentage > 0 ? "↑" : "↓"

        let value =
            abs(percentage).formatted(
                .number.precision(
                    .fractionLength(0)
                )
            )

        return "\(arrow) \(value)%"
    }

    private func formatValue(
        _ value: Double,
        decimalPlaces: Int
    ) -> String {
        value.formatted(
            .number.precision(
                .fractionLength(
                    decimalPlaces
                )
            )
        )
    }

    private func reasonText(
        for assessment: ActivityAssessment
    ) -> String {
        switch assessment
            .recommendation
            .reason {

        case .targetsMet:
            if dashboard.input?.targets.strengthMinimumDays == 0 {
                return AppLanguage.localized(
                    "Your aerobic target is covered.",
                    locale: locale
                )
            }

            return AppLanguage.localized(
                "Your recorded aerobic and strength targets are met.",
                locale: locale
            )
        case .aerobicCoverageExpiringSoon:
            return AppLanguage.localized("""
            Enough aerobic activity will leave your rolling \
            seven-day window soon to put the target at risk.
            """, locale: locale)

        case .strengthCoverageExpiringSoon:
            return AppLanguage.localized("""
            At least one counted strength day will leave your \
            rolling seven-day window soon.
            """, locale: locale)
            
        case .movementBelowUsual:
            return AppLanguage.localized("""
            Your average steps across the last seven completed \
            days are substantially below your usual level.
            """, locale: locale)

        case .bothTargetsExpiringSoon:
            return AppLanguage.localized("""
            Aerobic activity and a strength day will leave your \
            rolling seven-day window soon.
            """, locale: locale)
            
        case .aerobicGap:
            return AppLanguage.localized("""
            A substantial aerobic gap remains in the \
            current seven-day window.
            """, locale: locale)

        case .strengthGap:
            return AppLanguage.localized("""
            Strength is still below your 7-day target.
            """, locale: locale)

        case .smallRemainingGap:
            return AppLanguage.localized("""
            A small activity gap remains. A hard workout \
            is unnecessary.
            """, locale: locale)

        case .recentStrengthSession:
            return AppLanguage.localized("""
            Strength is below target, but a recent \
            session is recorded.
            """, locale: locale)

        case .aerobicSessionAlreadyCompleted:
            return AppLanguage.localized("""
            An aerobic session has already been completed \
            today.
            """, locale: locale)

        case .lowMovement:
            return AppLanguage.localized("""
            Your targets are met, but today has involved \
            little movement.
            """, locale: locale)

        case .recoveryChoice:
            return AppLanguage.localized("""
            You selected a recovery day. Light movement \
            is enough if it feels appropriate.
            """, locale: locale)

        case .unavailableRecords:
            return AppLanguage.localized("""
            No accessible activity records are available.
            """, locale: locale)

        case .staleRecords:
            return AppLanguage.localized("""
            Your activity records need to be refreshed.
            """, locale: locale)

        case .importing:
            return AppLanguage.localized("""
            Activity history is still importing.
            """, locale: locale)

        case .outsideGuidedScope:
            return AppLanguage.localized("""
            The general V1 guidance does not fit this \
            profile.
            """, locale: locale)
        }
    }
}

private extension View {
    @ViewBuilder
    func stableTabBar() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(
                .never
            )
        } else {
            self
        }
    }
}

#Preview {
    ContentView()
}
