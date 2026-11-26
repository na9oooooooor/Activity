import SwiftUI

private enum TodayDashboardSheet:
    String,
    Identifiable {

    case today
    case targets
    
    var id: String {
        rawValue
    }
}

struct TodayDashboardView: View {
    let input: DashboardInput
    let assessment: ActivityAssessment
    let canCelebrate: Bool
    let hasPlusAccess: Bool
    let recommendationReason: String
    let onShowExplanation: () -> Void
    let onShowSettings: () -> Void
    let onShowPaywall: () -> Void
    let lastSuccessfulWorkoutCheck: Date?
    @State private var isRefreshingWorkouts = false
    let onRefresh: () async -> Void
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize)
    private var dynamicTypeSize:
        DynamicTypeSize
    
    @State private var presentedSheet:
        TodayDashboardSheet?
    
    private var pebbleAssetName: String? {
        switch assessment
            .recommendation
            .reason {

        case .strengthGap,
             .strengthCoverageExpiringSoon:
            return "pebble_strength"

        case .aerobicGap,
             .recentStrengthSession,
             .aerobicCoverageExpiringSoon:
            return "pebble_aerobic"

        case .smallRemainingGap,
             .lowMovement,
             .movementBelowUsual,
             .bothTargetsExpiringSoon:
            return "pebble_movement"

        case .targetsMet,
             .aerobicSessionAlreadyCompleted:
            return "pebble_enough"

        case .recoveryChoice:
            return "pebble_recovery"

        case .unavailableRecords,
             .outsideGuidedScope:
            return "pebble_no_data"

        case .staleRecords,
             .importing:
            return "pebble_updating"
            
            
        }
    }

    var body: some View {
        ScrollView {
            VStack(
                alignment: .leading,
                spacing: 20
            ) {
                pageHeader

                homeStatusHeader

                RiverStatusScene(
                    aerobicProgress: aerobicProgress,
                    strengthProgress: strengthProgress,
                    recommendationReason:
                        assessment.recommendation.reason,
                    recordState:
                        input.snapshot.recordState,
                    canCelebrate: canCelebrate && presentedSheet == nil
                ).padding(
                    .horizontal,
                    -ActivityTheme.pagePadding
                )
                

                if !targetsComplete { recommendationCard }

                Button {
                    if hasPlusAccess {
                        presentedSheet = .targets
                    } else {
                        onShowPaywall()
                    }
                } label: {
                    targetSection
                        .activityCard()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if targetsComplete {
                    recommendationCard
                }
                activityHealthHeader

                activitySummaryCard

              

                updateFooter
                    .padding(
                        .horizontal,
                        2
                    )
            }
            .padding(
                .horizontal,
                ActivityTheme.pagePadding
            )
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .background(
            ActivityTheme.background
                .ignoresSafeArea()
        )
        
        .refreshable {
            await onRefresh()
        }
        .sheet(
            item: $presentedSheet
        ) { sheet in
            switch sheet {
            case .today:
                TodayDecisionSheet(
                    assessment: assessment,
                    recommendationReason:
                        recommendationReason
                )
            case .targets:
                targetBreakdown
            
            }
        }
    }
    
    private var aerobicProgress: Double {
        let target =
            input.targets.aerobicMinimumMinutes

        guard target > 0 else {
            return 0
        }

        return input.snapshot
            .moderateEquivalentMinutes / target
    }

    private var strengthProgress: Double {
        let target =
            input.targets.strengthMinimumDays

        guard target > 0 else {
            return 1
        }

        return Double(
            input.snapshot.strengthDays
        ) / Double(target)
    }

    private var aerobicMinutesRemaining: Int {
        Int(
            max(
                0,
                input.targets.aerobicMinimumMinutes
                    - input.snapshot
                        .moderateEquivalentMinutes
            )
            .rounded(.up)
        )
    }

    private var strengthDaysRemaining: Int {
        max(
            0,
            input.targets.strengthMinimumDays
                - input.snapshot.strengthDays
        )
    }
    
    private var homeStatusHeader: some View {
        VStack(
            alignment: .leading,
            spacing: 6
        ) {
            Text(homeStatusTitle)
                .font(
                    .system(
                        size: 32,
                        weight: .bold
                    )
                )
                .fontWidth(.condensed)
                .tracking(-0.4)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )

            Text(homeStatusSubtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
        }
    }
    
    private var targetsComplete: Bool {
        input.snapshot.recordState == .current
            && assessment.aerobicTargetMet
            && assessment.strengthTargetMet
    }
    
    private var homeStatusTitle: String {
        switch input.snapshot.recordState {
        case .importing, .stale:
            return AppLanguage.localized("Updating your activity")
        case .unavailable:
            return AppLanguage.localized("Connect Apple Health")
        case .current:
            break
        }

        if assessment.aerobicTargetMet && assessment.strengthTargetMet {
            return AppLanguage.localized("You’ve done enough.")
        }

        if assessment.aerobicTargetMet {
            if strengthDaysRemaining == 1 {
                return AppLanguage.localized("One strength day would complete your week")
            }

            return AppLanguage.localized("\(strengthDaysRemaining) strength days would complete your week")
        }

        if assessment.strengthTargetMet {
            return AppLanguage.localized("\(aerobicMinutesRemaining) more aerobic minutes would complete your week")
        }

        return AppLanguage.localized("There’s room to build")
    }
    
    private var homeStatusSubtitle: String {
        switch input.snapshot.recordState {
        case .importing:
            return AppLanguage.localized("Enough is reading your recent activity.")
        case .stale:
            return AppLanguage.localized("Refresh to update your rolling seven-day window.")
        case .unavailable:
            return AppLanguage.localized("Allow Health access to see your progress.")
        case .current:
            break
        }

        if targetsComplete {
            return input.targets.strengthMinimumDays == 0
                ? AppLanguage.localized("Your aerobic target is covered.")
                : AppLanguage.localized("Your aerobic and strength targets are reached.")
        }

        if input.targets.strengthMinimumDays == 0 {
            if assessment.aerobicTargetMet {
                return AppLanguage.localized("Your aerobic target is covered.")
            }

            let minutes = Int(
                input.snapshot.moderateEquivalentMinutes.rounded()
            )

            if minutes == 0 {
                return AppLanguage.localized(
                    "Start small. Build at your own pace."
                )
            }

            return AppLanguage.localized(
                "\(minutes) aerobic min. Every bit adds up."
            )
        }
        if assessment.aerobicTargetMet {
            return AppLanguage.localized("Your aerobic target is covered.")
        }

        if assessment.strengthTargetMet {
            return AppLanguage.localized("Your strength target is covered.")
        }

        if strengthDaysRemaining == 1 {
            return AppLanguage.localized("\(aerobicMinutesRemaining) aerobic minutes and 1 strength day remain.")
        }

        return AppLanguage.localized("\(aerobicMinutesRemaining) aerobic minutes and \(strengthDaysRemaining) strength days remain.")
    }
    // MARK: - Page header

    private var usesThaiTypography: Bool {
        locale.language.languageCode?.identifier == "th"
    }

    private var pageHeader: some View {
        HStack(
            alignment: .center,
            spacing: 16
        ) {
            VStack(
                alignment: .leading,
                spacing: usesThaiTypography ? 9 : 1
            ) {
                Text(
                    input.windowEnd.formatted(
                        .dateTime
                            .weekday(.wide)
                            .day()
                            .month(.wide)
                            .locale(locale)
                    )
                )
                .font(
                    .subheadline.weight(
                        .semibold
                    )
                )
                .foregroundStyle(.secondary)

                Text("Today")
                    .font(
                        .system(
                            size: 40,
                            weight: .bold
                        )
                    )
                    .fontWidth(usesThaiTypography ? .standard : .condensed)
                    .tracking(usesThaiTypography ? 0 : -0.5)
                    .padding(.vertical, usesThaiTypography ? 3 : 0)
            }
            .accessibilityElement(
                children: .combine
            )

            Spacer(minLength: 12)

            Button(
                action: onShowSettings
            ) {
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
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(
            alignment: .leading,
            spacing: 14
        ) {
            HStack(spacing: 8) {
                ActivitySectionLabel(
                    title: "Activity health"
                )

                Button(
                    action: onShowExplanation
                ) {
                    Image(
                        systemName: "info.circle"
                    )
                    .font(.body)
                    .foregroundStyle(
                        ActivityTheme.accent
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "How Activity Health is calculated"
                )
            }

            SevenDayActivityStrip(
                days: input.activityStripDays,
                aerobicTargetMinutes:
                    input.targets
                        .aerobicMinimumMinutes,
                status: assessment.status,
                recordState:
                    input.snapshot.recordState,
                onTap: onShowExplanation
            )
            .padding(.top, 2)
            .padding(.bottom, 8)
            
            

            Text(activityProgressSummary)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
        }
        .padding(.bottom, 28)
    }
    
    // MARK: - Recommendation hero

    private var recommendationCard: some View {
        VStack(
            alignment: .leading,
            spacing: 14
        ) {
            Button {
                presentedSheet = .today
            } label: {
                HStack(spacing: 12) {
                    if targetsComplete {
                        Image(systemName: "leaf")
                            .foregroundStyle(ActivityTheme.success)
                            .accessibilityHidden(true)
                    } else {
                        recommendationSymbol
                    }

                    Text(targetsComplete
                        ? AppLanguage.localized("Anything more is optional.")
                        : recommendationTitle)
                        .font(.headline)
                        .foregroundStyle(
                            recommendationTint
                        )

                    Spacer()

                    Image(
                        systemName:
                            "chevron.right"
                    )
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !targetsComplete { recommendationContent }

          
        }
        .padding(16)
        .background(
            recommendationTint.opacity(0.10),
            in: RoundedRectangle(
                cornerRadius: 24,
                style: .continuous
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: 24,
                style: .continuous
            )
            .stroke(
                recommendationTint.opacity(0.32),
                lineWidth: 0.75
            )
        }
    }

    private var recommendationSymbol:
        some View {

        ZStack {
            Circle()
                .fill(recommendationTint)
                .frame(
                    width: 32,
                    height: 32
                )

            Circle()
                .fill(
                    ActivityTheme.background
                )
                .frame(
                    width: 10,
                    height: 10
                )
        }
        .accessibilityHidden(true)
    }
    
    @ViewBuilder
    private var recommendationContent: some View {
        recommendationCopy
    }

    private var recommendationCopy: some View {
        VStack(
            alignment: .leading,
            spacing: 8
        ) {
            Text(recommendationAction)
                .font(
                    .system(
                        size: 26,
                        weight: .bold
                    )
                )
                .tracking(-0.3)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )

            Text(recommendationReason)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(
                    horizontal: false,
                    vertical: true
                )
        }
    }


    // MARK: - Today

    private var todayRow: some View {
        Button {
            presentedSheet = .today
        } label: {
            VStack(
                alignment: .leading,
                spacing: 12
            ) {
                ActivitySectionLabel(
                    title: "Today"
                )

                HStack(spacing: 12) {
                    Circle()
                        .fill(
                            recommendationTint
                        )
                        .frame(
                            width: 9,
                            height: 9
                        )

                    Text("Today’s suggestion")
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)

                    Spacer()

                    Image(
                        systemName: "chevron.right"
                    )
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(
            "Opens the recommendation explanation and today context"
        )
    }
    
    private var aerobicMinutesNeededAfterExpiry:
        Int {

        let retainedMinutes =
            max(
                0,
                input.snapshot
                    .moderateEquivalentMinutes
                    - input.snapshot
                        .aerobicMinutesExpiringSoon
            )

        let neededMinutes =
            max(
                0,
                input.targets
                    .aerobicMinimumMinutes
                    - retainedMinutes
            )

        return Int(
            neededMinutes.rounded(.up)
        )
    }

    private var aerobicReplacementText:
        String {

        let minutes =
            aerobicMinutesNeededAfterExpiry

        return minutes == 1
            ? AppLanguage.localized("1 moderate minute")
            : AppLanguage.localized("\(minutes) moderate minutes")
    }
    
    private var recommendationAction: String {
        switch assessment
            .recommendation
            .reason {

        case .targetsMet:
            return AppLanguage.localized("""
            You’ve done enough for your current targets.
            """)
            
        case .aerobicCoverageExpiringSoon:
            return AppLanguage.localized("""
            About \(aerobicReplacementText) would keep your \
            rolling week covered.
            """)

        case .strengthCoverageExpiringSoon:
            return AppLanguage.localized("""
            One strength session would keep your rolling \
            week covered.
            """)

        case .bothTargetsExpiringSoon:
            return AppLanguage.localized("""
            One strength session and about \
            \(aerobicReplacementText) would keep your \
            rolling week covered.
            """)

        case .aerobicGap:
            return AppLanguage.localized("""
            A 20–30 min brisk walk or aerobic session.
            """)

        case .strengthGap:
            return AppLanguage.localized("20–30 min strength session")

        case .smallRemainingGap:
            return AppLanguage.localized("""
            A short, comfortable activity session can \
            close the gap.
            """)

        case .recentStrengthSession:
            return AppLanguage.localized("""
            Choose aerobic activity if you want to do \
            more today.
            """)

        case .aerobicSessionAlreadyCompleted:
            return AppLanguage.localized("""
            You’ve already completed aerobic activity today.
            """)

        case .lowMovement:
            return AppLanguage.localized("""
            A short walk or light movement would help today.
            """)

        case .recoveryChoice:
            return AppLanguage.localized("""
            Recovery today. Light movement is enough.
            """)

        case .unavailableRecords:
            return AppLanguage.localized("""
            Connect Apple Health to get today’s suggestion.
            """)

        case .staleRecords:
            return AppLanguage.localized("""
            Refresh your activity before using today’s \
            suggestion.
            """)

        case .importing:
            return AppLanguage.localized("""
            Your activity is being updated.
            """)

        case .outsideGuidedScope:
            return AppLanguage.localized("""
            Today’s suggestion is unavailable for this profile.
            """)
            
        case .movementBelowUsual:
            return AppLanguage.localized("""
            Your recent movement is lower than usual. A comfortable \
            walk would be enough today.
            """)
        }
    }

    // MARK: - Targets
    private var targetBreakdown: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(
                        "Moderate",
                        value: "\(formatted(input.snapshot.moderateMinutes, digits: 1)) \(AppLanguage.text("min"))"
                    )

                    LabeledContent(
                        "Vigorous",
                        value: "\(formatted(input.snapshot.vigorousMinutes, digits: 1)) min"
                    )

                    LabeledContent(
                        "Aerobic target",
                        value: "\(formatted(input.snapshot.moderateEquivalentMinutes, digits: 0)) / \(formatted(input.targets.aerobicMinimumMinutes, digits: 0)) min"
                    )
                } header: {
                    Text(activityWindowLabel)
                } footer: {
                    Text("Each vigorous minute counts as two minutes toward your aerobic target.")
                }
                if input.targets.strengthMinimumDays > 0 {
                    Section {
                        LabeledContent(
                            "Strength days",
                            value: "\(input.snapshot.strengthDays) / \(input.targets.strengthMinimumDays)"
                        )
                    } footer: {
                        Text("Multiple strength workouts on the same day count as one strength day.")
                    }}
            }
            .navigationTitle("7-Day Breakdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        presentedSheet = nil
                    }
                }
            }
        }
    }
    
    private var targetSection: some View {
        VStack(
            alignment: .leading,
            spacing: 16
        ) {
            HStack {
                ActivitySectionLabel(
                    title:
                        input
                            .usesCustomActivityTargets
                        ? "Your 7-day targets"
                        : "7-day targets"
                )

                Spacer()

                Text(activityWindowLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Image(systemName: hasPlusAccess ? "chevron.right" : "lock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            HStack(
                alignment: .top,
                spacing: 22
            ) {
                targetMetric(
                    title: "Aerobic",
                    metTitle: "Aerobic met",
                    value:
                        input.snapshot
                            .moderateEquivalentMinutes,
                    target:
                        input.targets
                            .aerobicMinimumMinutes,
                    unit: "min"
                )

                if input.targets.strengthMinimumDays > 0 {
                    Rectangle()
                        .fill(ActivityTheme.divider)
                        .frame(width: 0.75, height: 82)

                    targetMetric(
                        title: "Strength",
                        metTitle: "Strength met",
                        value: Double(input.snapshot.strengthDays),
                        target: Double(input.targets.strengthMinimumDays),
                        unit: "days"
                    )
                }
                   
            }
        }
    }

    private func targetMetric(
        title: String,
        metTitle: LocalizedStringKey,
        value: Double,
        target: Double,
        unit: String
    ) -> some View {
        VStack(
            alignment: input.targets.strengthMinimumDays == 0 ? .center : .leading,
            spacing: 10
        ) {
            HStack(
                alignment: .firstTextBaseline,
                spacing: 5
            ) {
                Text(
                    formatted(
                        value,
                        digits: 0
                    )
                )
                .font(
                    ActivityTheme.largeMetricFont
                )
                .fontWidth(.condensed)

                Text(
                    """
                    / \(formatted(
                        target,
                        digits: 0
                    )) \(AppLanguage.text(unit))
                    """
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }

            if input.snapshot.recordState == .current && value >= target {
                Label(metTitle, systemImage: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(ActivityTheme.success)
            } else {
                ActivityProgressTrack(
                    value: value,
                    target: target,
                    tint: ActivityTheme.accent
                )

                Text(LocalizedStringKey(title))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(
            maxWidth: .infinity,
            alignment: input.targets.strengthMinimumDays == 0 ? .center : .leading
        )
        .accessibilityElement(
            children: .combine
        )
        .accessibilityLabel(
            """
            \(AppLanguage.text(title)), \(formatted(
                value,
                digits: 0
            )) of \(formatted(
                target,
                digits: 0
            )) \(AppLanguage.text(unit)), rolling seven-day target
            """
        )
    }
    
    private var activitySummaryCard: some View {
        SevenDayWorkoutChart(
            days: input.activityStripDays,
            aerobicTargetMinutes: input.targets.aerobicMinimumMinutes,
            timeZoneIdentifier: input.analysisTimeZoneIdentifier
        )
        .opacity(
            input.snapshot.recordState == .stale
                || input.snapshot.recordState == .importing ? 0.5 : 1
        )
        .activityCard()
    }
    
    // MARK: - Activity Health

    private var activityHealthHeader:
        some View {

        VStack(
            alignment: .leading,
            spacing: 6
        ) {
            HStack(
                alignment: .firstTextBaseline
            ) {
                HStack(spacing: 8) {
                    Text("Your last 7 days")
                        .font(
                            .system(
                                size: 32,
                                weight: .bold
                            )
                        )
                        .fontWidth(.condensed)
                        .tracking(-0.4)

                    Button(
                        action:
                            onShowExplanation
                    ) {
                        Image(
                            systemName:
                                "info.circle"
                        )
                        .font(.body)
                        .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        "How Activity Health works"
                    )
                }

                Spacer()

        
            }
            if !targetsComplete {
                Text(healthSummary)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(
                        horizontal: false,
                        vertical: true
                    )
            }
        }
    }

    

    // MARK: - Footer

    private var updateFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                isRefreshingWorkouts = true
                Task {
                    defer { isRefreshingWorkouts = false }
                    await onRefresh()
                }
            } label: {
                Label {
                    Text("Refresh workouts")
                } icon: {
                    if isRefreshingWorkouts {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .buttonStyle(.bordered)
            .tint(ActivityTheme.accent)
            .disabled(isRefreshingWorkouts)

            if let lastSuccessfulWorkoutCheck {
                let checkedAt = lastSuccessfulWorkoutCheck.formatted(
                    Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)
                )
                Text("Last checked \(checkedAt)")
            }

            if input.usesCustomActivityTargets {
                Label(
                    "Personal targets",
                    systemImage: "slider.horizontal.3"
                )
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    // MARK: - Display values

    private var recommendationTitle: String {
        AppLanguage.text(
            assessment.recommendation.outcome?.rawValue ?? "Recommendation unavailable"
        )
    }

    
    private var activityProgressSummary: String {
        switch assessment.status {
        case .meetingTargets, .belowTargets:
            let aerobicMinutes = Int(
                input.snapshot
                    .moderateEquivalentMinutes
                    .rounded()
            )

            let aerobicTarget = Int(
                input.targets
                    .aerobicMinimumMinutes
                    .rounded()
            )

            let strengthDays =
                input.snapshot.strengthDays

            let strengthTarget =
                input.targets.strengthMinimumDays

            return """
            \(aerobicMinutes) of \(aerobicTarget) aerobic min • \
            \(strengthDays) of \(strengthTarget) strength days
            """

        case .updating, .unavailable:
            return healthSummary
        }
    }

    private var healthSummary: String {
        if input.targets.strengthMinimumDays == 0 {
            if assessment.aerobicTargetMet {
                return AppLanguage.localized("Your aerobic target is covered.")
            }

            let minutes = Int(
                input.snapshot.moderateEquivalentMinutes.rounded()
            )

            if minutes == 0 {
                return AppLanguage.localized(
                    "Start small. Build at your own pace."
                )
            }

            return AppLanguage.localized(
                "\(minutes) aerobic min. Every bit adds up."
            )
        }

        if assessment.aerobicTargetMet && assessment.strengthTargetMet {
            return AppLanguage.localized("Your aerobic and strength targets are reached.")
        }

        if assessment.aerobicTargetMet {
            return AppLanguage.localized("Aerobic target reached. Strength remains below your current target.")
        }

        if assessment.strengthTargetMet {
            return AppLanguage.localized("Strength target reached. Aerobic activity remains below your current target.")
        }

        let minutes = Int(
            input.snapshot.moderateEquivalentMinutes.rounded()
        )
        let strengthDays = input.snapshot.strengthDays

        if minutes == 0 && strengthDays == 0 {
            return AppLanguage.localized(
                "Start small. Build at your own pace."
            )
        }

        if strengthDays == 0 {
            return AppLanguage.localized(
                "\(minutes) aerobic min. Every bit adds up."
            )
        }

        if strengthDays == 1 {
            return AppLanguage.localized(
                "\(minutes) aerobic min · 1 strength day. Every bit adds up."
            )
        }

        return AppLanguage.localized(
            "\(minutes) aerobic min · \(strengthDays) strength days. Every bit adds up."
        )
    }

    
    
    private var activityWindowLabel: String {
        guard
            let firstDay = input.activityStripDays.first,
            let lastDay = input.activityStripDays.last
        else {
            return "—"
        }

        let timeZone =
            TimeZone(
                identifier:
                    input.analysisTimeZoneIdentifier
            ) ?? .current

        var calendar =
            Calendar(identifier: .gregorian)

        calendar.timeZone = timeZone

        let sameYear =
            calendar.component(
                .year,
                from: firstDay.dayStart
            ) == calendar.component(
                .year,
                from: lastDay.dayStart
            )

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = timeZone

        formatter.setLocalizedDateFormatFromTemplate(
            sameYear ? "MMMd" : "yMMMd"
        )

        let start =
            formatter.string(
                from: firstDay.dayStart
            )

        let end =
            formatter.string(
                from: lastDay.dayStart
            )

        return start + " – " + end
    }

    private var recommendationTint: Color {
        switch assessment
            .recommendation
            .outcome {

        case .workoutRecommended:
            return ActivityTheme.caution

        case .activityRecommended:
            return ActivityTheme.accent

        case .workoutOptional:
            return ActivityTheme.success

        case .recovery:
            return ActivityTheme.accent

        case nil:
            return .secondary
        }
    }

    private func formatted(
        _ value: Double,
        digits: Int
    ) -> String {
        value.formatted(
            .number.precision(
                .fractionLength(digits)
            )
        )
    }

    private func changeText(
        _ percentage: Double?
    ) -> String {
        guard let percentage else {
            return AppLanguage.localized("Usual")
        }

        if abs(percentage) < 0.5 {
            return AppLanguage.localized("Usual")
        }

        let arrow =
            percentage > 0 ? "↑" : "↓"

        let amount =
            abs(percentage).formatted(
                .number.precision(
                    .fractionLength(0)
                )
            )

        return "\(arrow) \(amount)%"
    }
}

// MARK: - Today details

private struct TodayDecisionSheet: View {
    let assessment: ActivityAssessment
    let recommendationReason: String

    @Environment(\.dismiss)
    private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(
                    alignment: .leading,
                    spacing: 22
                ) {
                    ActivitySectionLabel(
                        title: "Today"
                    )

                    Text(recommendationTitle)
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .fontWidth(.condensed)

                    Text(recommendationReason)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(
                            horizontal: false,
                            vertical: true
                        )

                    ActivityDivider()

                    VStack(
                        alignment: .leading,
                        spacing: 10
                    ) {
                        Text("How this was decided")
                            .font(.headline)

                        Text(
                            """
                            Enough uses your rolling seven-day \
                            aerobic minutes, strength days, recent \
                            activity, and activity that will soon \
                            leave the window.
                            """
                        )
                        .font(.body)
                        .foregroundStyle(.secondary)

                        Text(
                            """
                            This suggestion does not measure fatigue, \
                            illness, injury, or medical readiness.
                            """
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(
                    ActivityTheme.pagePadding
                )
            }
            .background(
                ActivityTheme.background
                    .ignoresSafeArea()
            )
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(
                    placement: .confirmationAction
                ) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents(
            [.medium, .large]
        )
    }

    private var recommendationTitle: String {
        AppLanguage.text(
            assessment.recommendation.outcome?.rawValue ?? "Recommendation unavailable"
        )
    }
}

// MARK: - Comparison details

 struct PersonalComparisonSheet: View {
    let input: DashboardInput

    @Environment(\.dismiss)
    private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(
                    alignment: .leading,
                    spacing: 22
                ) {
                    ActivitySectionLabel(
                        title: "Compared with you"
                    )

                    Text("Your recent pattern")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .fontWidth(.condensed)

                    Text(
                        """
                        Your latest 30 completed days are \
                        compared with the previous 60 \
                        completed days. Today is excluded.
                        """
                    )
                    .foregroundStyle(.secondary)

                    ActivityDivider()

                    comparisonMetric(
                        title: "Aerobic",
                        comparison:
                            input.comparison.aerobic,
                        unit: "min/week",
                        digits: 0
                    )

                    ActivityDivider()

                    comparisonMetric(
                        title: "Steps",
                        comparison:
                            input.comparison.steps,
                        unit: "steps/day",
                        digits: 0
                    )

                    ActivityDivider()

                    comparisonMetric(
                        title: "Stand hours",
                        comparison:
                            input.comparison
                                .standHours,
                        unit: "hours/day",
                        digits: 1
                    )

                    if let todaySteps =
                        input.snapshot
                            .recordedStepsToday {

                        ActivityDivider()

                        HStack {
                            Text("Today’s movement")

                            Spacer()

                            Text(
                                "\(todaySteps.formatted()) steps"
                            )
                            .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(
                    ActivityTheme.pagePadding
                )
            }
            .background(
                ActivityTheme.background
                    .ignoresSafeArea()
            )
            .navigationTitle(
                "Your baseline"
            )
            .navigationBarTitleDisplayMode(
                .inline
            )
            .toolbar {
                ToolbarItem(
                    placement: .confirmationAction
                ) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents(
            [.medium, .large]
        )
    }
   
    
    @ViewBuilder
    private func comparisonMetric(
        title: String,
        comparison:
            PersonalMetricComparison?,
        unit: String,
        digits: Int
    ) -> some View {
        if let comparison {
            VStack(
                alignment: .leading,
                spacing: 8
            ) {
                HStack {
                    Text(title)
                        .font(.headline)

                    Spacer()

                    Text(
                        changeText(
                            comparison.percentChange
                        )
                    )
                    .font(.headline)
                }

                Text(
                    """
                    \(formatted(
                        comparison.currentValue,
                        digits: digits
                    )) vs usual \(formatted(
                        comparison.usualValue,
                        digits: digits
                    )) \(AppLanguage.text(unit))
                    """
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        } else {
            HStack {
                Text(title)
                    .font(.headline)

                Spacer()

                Text("Not enough history")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func formatted(
        _ value: Double,
        digits: Int
    ) -> String {
        value.formatted(
            .number.precision(
                .fractionLength(digits)
            )
        )
    }

    private func changeText(
        _ percentage: Double?
    ) -> String {
        guard let percentage else {
            return AppLanguage.localized("Usual")
        }

        if abs(percentage) < 0.5 {
            return AppLanguage.localized("Usual")
        }

        let arrow =
            percentage > 0 ? "↑" : "↓"

        let amount =
            abs(percentage).formatted(
                .number.precision(
                    .fractionLength(0)
                )
            )

        return "\(arrow) \(amount)%"
    }
}

