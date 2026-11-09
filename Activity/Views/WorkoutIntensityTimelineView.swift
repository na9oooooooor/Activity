import SwiftUI
import Charts

struct WorkoutIntensityTimelineView: View {
    let segments: [WorkoutIntensitySegment]
    let elapsedMinutes: Double

    var body: some View {
        Chart(segments, id: \.startOffset) { segment in
            let style = style(for: segment.band)

            RectangleMark(
                xStart: .value("Start minute", segment.startOffset / 60),
                xEnd: .value("End minute", segment.endOffset / 60),
                yStart: .value("Base", 0),
                yEnd: .value("Intensity level", style.height)
            )
            .foregroundStyle(by: .value("Intensity", AppLanguage.text(style.title)))
        }
        .chartForegroundStyleScale(
            domain: ["Below moderate", "Moderate", "Vigorous"].map(AppLanguage.text),
            range: [Color.secondary.opacity(0.65), ActivityTheme.accent, ActivityTheme.caution]
        )
        .chartXScale(domain: 0.0...max(elapsedMinutes, 1.0))
        .chartYScale(domain: 0...3)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: [0.0, elapsedMinutes / 2, elapsedMinutes]) { value in
                AxisValueLabel {
                    if let minute = value.as(Double.self) {
                        let label = minute.formatted(.number.precision(.fractionLength(0)))
                        Text(minute == elapsedMinutes ? AppLanguage.localized("\(label) min") : label)
                    }
                }
            }
        }
        .frame(height: 150)
    }

    private func style(
        for band: RelativeIntensityBand
    ) -> (title: String, height: Int) {
        switch band {
        case .belowModerate: ("Below moderate", 1)
        case .moderate: ("Moderate", 2)
        case .vigorous: ("Vigorous", 3)
        }
    }
}
