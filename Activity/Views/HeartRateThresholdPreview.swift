import SwiftUI

struct HeartRateThresholdPreview: View {
    let thresholds: WorkoutHeartRateThresholds

    private var bpmFormat: FloatingPointFormatStyle<Double> {
        .number.precision(.fractionLength(0...1))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            segment(
                "Light",
                color: .secondary.opacity(0.35),
                range: Text(
                    "<\(thresholds.moderateStart, format: bpmFormat) bpm"
                )
            )

            segment(
                "Moderate",
                color: ActivityTheme.accent,
                range: Text(
                    "\(thresholds.moderateStart, format: bpmFormat)–<\(thresholds.vigorousStart, format: bpmFormat) bpm"
                )
            )

            segment(
                "Vigorous",
                color: ActivityTheme.caution,
                range: Text(
                    "\(thresholds.vigorousStart, format: bpmFormat)+ bpm"
                )
            )
        }
        .padding(.vertical, 6)
    }

    private func segment(
        _ title: LocalizedStringKey,
        color: Color,
        range: Text
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(height: 10)
                .accessibilityHidden(true)

            Text(title)
                .font(.caption.weight(.semibold))

            range
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
