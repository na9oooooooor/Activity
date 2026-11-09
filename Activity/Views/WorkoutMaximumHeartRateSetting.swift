import SwiftUI

extension WorkoutIntensityPreferences {
    static let maximumHeartRateKey = "workoutMaximumHeartRate"
    static let maximumHeartRateRange = 60...260

    static var measuredMaximumHeartRate: Double? {
        let bpm = UserDefaults.standard.integer(forKey: maximumHeartRateKey)
        return maximumHeartRateRange.contains(bpm) ? Double(bpm) : nil
    }
}

struct WorkoutMaximumHeartRateSetting: View {
    @AppStorage(WorkoutIntensityPreferences.maximumHeartRateKey)
    private var savedMaximum = 0

    @State private var draft = ""
    @FocusState private var isEditing: Bool

    private var validMaximum: Int? {
        guard let bpm = Int(draft.trimmingCharacters(in: .whitespacesAndNewlines)),
              WorkoutIntensityPreferences.maximumHeartRateRange.contains(bpm)
        else { return nil }

        return bpm
    }

    var body: some View {
        NavigationLink {
            Form {
                Section {
                    TextField("Measured maximum (bpm)", text: $draft)
                        .keyboardType(.numberPad)
                        .focused($isEditing)

                    Button("Save") {
                        guard let validMaximum else { return }
                        savedMaximum = validMaximum
                        isEditing = false
                    }
                    .disabled(validMaximum == nil || validMaximum == savedMaximum)

                    if savedMaximum > 0 {
                        Button("Reset to automatic") {
                            savedMaximum = 0
                            draft = ""
                            isEditing = false
                        }
                    }
                } footer: {
                    Text("Enter a measured maximum from 60 to 260 bpm. Automatic estimates it from your age.")
                }
            }
            .navigationTitle("Maximum Heart Rate")
            .onAppear {
                draft = savedMaximum == 0 ? "" : String(savedMaximum)
            }
        } label: {
            LabeledContent("Maximum heart rate") {
                if savedMaximum == 0 {
                    Text("Automatic")
                } else {
                    Text("\(savedMaximum) bpm")
                }
            }
        }
    }
}
