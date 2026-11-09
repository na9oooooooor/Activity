import SwiftUI

enum WorkoutIntensityPreferences {
    static let birthYearKey = "workoutIntensityBirthYear"
}

struct WorkoutBirthYearPicker: View {
    @AppStorage(WorkoutIntensityPreferences.birthYearKey)
    private var birthYear = 0

    private var currentYear: Int {
        Calendar(identifier: .gregorian).component(.year, from: .now)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent("Birth year (optional)") {
                Picker("Birth year", selection: $birthYear) {
                    Text("Not set").tag(0)

                    ForEach((currentYear - 120...currentYear - 18).reversed(), id: \.self) { year in
                        Text(String(year)).tag(year)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            Text("Used to estimate workout intensity when your birth date is unavailable in Apple Health.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
