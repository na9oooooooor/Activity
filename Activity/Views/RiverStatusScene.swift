import SwiftUI
import UIKit
import AVFAudio

struct RiverStatusScene: View {
    let aerobicProgress: Double
    let strengthProgress: Double
    let recommendationReason: DecisionReason
    let recordState: RecordState
    let canCelebrate: Bool
    
    @Environment(\.layoutDirection)
    private var layoutDirection

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.scenePhase) private var scenePhase
    @State private var completionPlayer: AVAudioPlayer?
    
    @State private var revealedStoneCount: Int?

    private var activeCompletion: Bool? {
        guard scenePhase == .active,
              recordState == .current,
              !AppRuntime.isScreenshotMode else { return nil }
        if targetsCovered && !canCelebrate { return nil }
        return targetsCovered
    }
    
    private let stonePositions: [CGFloat] = [
        0.14,
        0.28,
        0.42,
        0.56,
        0.70
    ]

    private var waterColor: Color {
        colorScheme == .dark
            ? Color(
                red: 0.035,
                green: 0.16,
                blue: 0.22
            )
            : Color(
                red: 0.74,
                green: 0.87,
                blue: 0.91
            )
    }

    private var normalizedAerobicProgress: Double {
        min(max(aerobicProgress, 0), 1)
    }

    private var normalizedStrengthProgress: Double {
        min(max(strengthProgress, 0), 1)
    }

    private var targetsCovered: Bool {
        recordState == .current
            && normalizedAerobicProgress >= 1
            && normalizedStrengthProgress >= 1
    }

 

    private var currentStoneIndex: Int {
        guard recordState == .current else {
            return 0
        }

        let index = Int(
            floor(
                normalizedAerobicProgress *
                Double(stonePositions.count)
            )
        )

        return min(
            max(index, 0),
            stonePositions.count - 1
        )
    }

    private var pebbleAssetName: String {
        guard recordState == .current else {
            return "pebble_stream_neutral"
        }

        if normalizedStrengthProgress >= 1 {
            return "pebble_stream_walking"
        }

        if normalizedAerobicProgress >= 1,
           UIImage(named: "pebble_stream_strength_remaining") != nil {
            return "pebble_stream_strength_remaining"
        }

        return "pebble_stream_strength"
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height

            let waterHeight =
                height * 0.48

            let waterY =
                height * 0.61

            let shoreWidth =
                width * 0.30

            let shoreHeight =
                waterHeight * 1.35

            ZStack {
                skyLayer(
                    width: width,
                    height: height
                )

                waterLayer(
                    width: width,
                    height: waterHeight
                )
                .position(
                    x: width / 2,
                    y: waterY
                )
                let crossedCount = targetsCovered
                    ? (revealedStoneCount ?? stonePositions.count)
                    : currentStoneIndex
                let stonesWidth = width * 0.70

                ForEach(0..<crossedCount, id: \.self) { index in
                    let center = (30 + 74 * CGFloat(index)) / 356

                    Ellipse()
                        .fill(ActivityTheme.success.opacity(0.22))
                        .overlay {
                            Ellipse()
                                .strokeBorder(ActivityTheme.success.opacity(0.35), lineWidth: 1)
                        }
                        .frame(width: stonesWidth * 0.19, height: stonesWidth * 0.035)
                        .position(
                            x: width * 0.42 + stonesWidth * (center - 0.5),
                            y: waterY + 8 + stonesWidth * 0.041
                        )
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
                Image("river_stones")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(
                        width: width * 0.70
                    )
                    .position(
                        x: width * 0.42,
                        y: waterY + 8
                    )

                shoreImage(
                    named: targetsCovered
                        ? "stream_shore_right_complete"
                        : "stream_shore_right",
                    width: shoreWidth,
                    height: shoreHeight
                )
                .position(
                    x: width - shoreWidth / 2,
                    y: waterY
                )

                Image("finish_lantern")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(height: shoreHeight * 0.46)
                    .position(
                        x: width - shoreWidth * (targetsCovered ? 0.47 : 0.24),
                        y: waterY - shoreHeight * (targetsCovered ? 0.14 : 0.48)
                    )
                    .opacity(targetsCovered && revealedStoneCount != nil ? 0 : 1)
                    .transition(.opacity)
                    .accessibilityHidden(true)

                if !targetsCovered {
                    Image(pebbleAssetName)
                        .resizable()
                        .renderingMode(.original)
                        .scaledToFit()
                        .frame(width: width * 0.19)
                        .position(
                            x: width * stonePositions[currentStoneIndex],
                            y: height * 0.47
                        )
                        .transition(.opacity)
                }
            }
            .scaleEffect(
                x:
                    layoutDirection == .rightToLeft
                    ? -1
                    : 1,
                y: 1
            )
            .clipped()
        }
        .frame(height: 190)
        .task(id: activeCompletion) {
            await revealCompletion()
        }
        .animation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.7),
            value: currentStoneIndex
        )
        .animation(
            reduceMotion
                ? nil
                : .easeInOut(duration: 0.7),
            value: targetsCovered
        )
        .accessibilityElement(
            children: .ignore
        )
        .accessibilityLabel(
            accessibilityDescription
        )
    }
    private func playCompletionSound() {
        guard activeCompletion == true,
              !CompletionCelebration.soundHandled,
              let url = Bundle.main.url(forResource: "targets_met", withExtension: "wav"),
              let player = try? AVAudioPlayer(contentsOf: url),
              player.play() else { return }

        CompletionCelebration.soundHandled = true
        completionPlayer = player
    }
    
    private func revealCompletion() async {
        guard let complete = activeCompletion else { return }

        if !complete {
            CompletionCelebration.reset()
            return
        }

        guard !CompletionCelebration.revealPlayed else { return }
        CompletionCelebration.revealPlayed = true

        guard !reduceMotion else {
            playCompletionSound()
            return
        }

        revealedStoneCount = 0
        defer { revealedStoneCount = nil }

        do {
            for index in stonePositions.indices {
                try await Task.sleep(for: .milliseconds(140))
                withAnimation(.easeOut(duration: 0.2)) {
                    revealedStoneCount = index + 1
                }
            }

            try await Task.sleep(for: .milliseconds(160))
            withAnimation(.easeOut(duration: 0.25)) {
                revealedStoneCount = nil
            }
            playCompletionSound()
        } catch {
            return
        }
    }

    private func skyLayer(
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        ZStack {
            if colorScheme == .dark {
                Image("stars_field_dark")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(
                        width: width * 0.78
                    )
                    .opacity(0.55)
                    .position(
                        x: width * 0.45,
                        y: height * 0.20
                    )

                Image("moon_dark")
                    .resizable()
                    .renderingMode(.original)
                    .scaledToFit()
                    .frame(
                        width: width * 0.11
                    )
                    .position(
                        x: width * 0.66,
                        y: 42
                    )
            }

            Image("cloud_wide")
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .frame(
                    width: width * 0.25
                )
                .opacity(0.65)
                .position(
                    x: width * 0.18,
                    y: height * 0.24
                )

            Image("cloud_medium")
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .frame(
                    width: width * 0.18
                )
                .opacity(0.55)
                .position(
                    x: width * 0.52,
                    y: height * 0.14
                )

            Image("cloud_small")
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .frame(
                    width: width * 0.12
                )
                .opacity(0.50)
                .position(
                    x: width * 0.72,
                    y: height * 0.29
                )
        }
    }

    private func waterLayer(
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        ZStack {
            Rectangle()
                .fill(waterColor)

            MovingStreamView()
                .padding(.vertical, 8)
        }
        .frame(
            width: width,
            height: height
        )
        .mask {
            LinearGradient(
                stops: [
                    .init(
                        color: .clear,
                        location: 0
                    ),
                    .init(
                        color: .black,
                        location: 0.12
                    ),
                    .init(
                        color: .black,
                        location: 0.88
                    ),
                    .init(
                        color: .clear,
                        location: 1
                    )
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private func shoreImage(
        named imageName: String,
        width: CGFloat,
        height: CGFloat
    ) -> some View {
        Image(imageName)
            .resizable()
            .renderingMode(.original)
            .aspectRatio(contentMode: targetsCovered ? .fit : .fill)
            .frame(
                width: width,
                height: height,
                alignment: targetsCovered ? .bottomTrailing : .center
            )
            .clipped()
    }

    private var accessibilityDescription: String {
        if targetsCovered {
            return """
            Both seven-day targets are covered. \
            Pebble is resting.
            """
        }

        return """
        Pebble is crossing the stream as you progress \
        toward your seven-day targets.
        """
    }
}

