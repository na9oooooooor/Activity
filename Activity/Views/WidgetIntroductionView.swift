import SwiftUI

struct WidgetIntroductionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image("WidgetIntroductionIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 116, height: 116)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
                    .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
                    .accessibilityHidden(true)

                VStack(spacing: 12) {
                    Text("New")
                        .font(.caption.bold())
                        .textCase(.uppercase)
                        .tracking(1.6)
                        .foregroundStyle(ActivityTheme.accent)

                    Text("Now there’s a widget")
                        .font(.largeTitle.bold())
                        .fontWidth(.condensed)
                        .accessibilityAddTraits(.isHeader)

                    Text("See your week on your Home Screen without opening the app.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }

                widgetPreview

                Text("Press and hold a blank spot on your Home Screen. Open Edit → Add Widget, or tap + on iOS 17. Find Enough, pick a size, and tap Add Widget.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 30)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .background(ActivityTheme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            Button {
                dismiss()
            } label: {
                Text("Got it")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(ActivityTheme.accent)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(ActivityTheme.background)
        }
    }

    private var widgetPreview: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                ActivitySectionLabel(title: "Widget preview")
                Spacer()
                Text(exampleDateRange)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 12) {
                previewMetric("Aerobic", value: 40, target: 60, goal: Text("/ \(60) min"))
                Rectangle()
                    .fill(ActivityTheme.divider)
                    .frame(width: 1, height: 60)
                    .accessibilityHidden(true)
                previewMetric("Strength", value: 1, target: 2, goal: Text("/ \(Text("\(2) days"))"))
            }

            Text("\(20) min · 1 strength day to go")
                .font(.subheadline)
                .foregroundStyle(ActivityTheme.accent)
        }
        .multilineTextAlignment(.leading)
        .activityCard()
        .accessibilityElement(children: .combine)
    }

    private var exampleDateRange: String {
        let end = Date.now
        let start = Calendar.current.date(byAdding: .day, value: -6, to: end) ?? end
        let formatter = DateIntervalFormatter()
        formatter.locale = locale
        formatter.dateTemplate = "MMMd"
        return formatter.string(from: start, to: end)
    }

    private func previewMetric(
        _ title: LocalizedStringKey,
        value: Int,
        target: Double,
        goal: Text
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value, format: .number)
                    .font(.system(size: 32, weight: .bold))
                    .fontWidth(.condensed)
                goal.font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            ActivityProgressTrack(value: Double(value), target: target)
                .accessibilityHidden(true)

            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
