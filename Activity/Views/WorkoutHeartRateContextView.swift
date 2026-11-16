import SwiftUI

struct WorkoutHeartRateContextView: View {
    let context: WorkoutHeartRateContext
    let isAdjusted: Bool

    private var bpmFormat: FloatingPointFormatStyle<Double> {
        .number.precision(.fractionLength(0...1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ActivitySectionLabel(
                title: AppLanguage.localized("Heart-rate thresholds")
            )

            LabeledContent("Moderate") {
                Text(
                    "\(context.thresholds.moderateStart, format: bpmFormat) to below \(context.thresholds.vigorousStart, format: bpmFormat) bpm"
                )
                .monospacedDigit()
            }

            ActivityDivider()

            LabeledContent("Vigorous") {
                Text(
                    "\(context.thresholds.vigorousStart, format: bpmFormat) bpm or above"
                )
                .monospacedDigit()
            }

            if let maximum = context.maximumHeartRate {
                ActivityDivider()

                LabeledContent {
                    bpmText(maximum)
                } label: {
                    if context.maximumIsEstimated {
                        Text("Maximum HR (estimated)")
                    } else {
                        Text("Maximum HR (custom)")
                    }
                }
            }

            if let resting = context.restingHeartRate {
                LabeledContent {
                    bpmText(resting)
                } label: {
                    if context.restingHeartRateIsCustom {
                        Text("Resting HR (custom)")
                    } else {
                        Text("Resting HR (Apple Health)")
                    }
                }
            }

            if context.maximumHeartRate == nil {
                Text("Custom bpm thresholds")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Text("Used for this workout’s latest automatic analysis. Movement data also affects which periods count.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if isAdjusted {
                Text("Your adjustment sets the credited minutes above.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .activityCard()
    }

    private func bpmText(_ value: Double) -> some View {
        Text("\(value, format: bpmFormat) bpm")
            .monospacedDigit()
    }
}
