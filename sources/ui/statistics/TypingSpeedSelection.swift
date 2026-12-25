import Charts
import SwiftUI

/// Uses the same chart coordinates for clicks and mouse movement.
struct SpeedSelectionOverlay: View {
    let samples: [TypingSpeedSample]
    let chartProxy: ChartProxy
    @Binding var hoveredSample: TypingSpeedSample?
    @Binding var pinnedSample: TypingSpeedSample?

    var body: some View {
        GeometryReader { geometry in
            if let plotAnchor = chartProxy.plotFrame {
                let plotFrame = geometry[plotAnchor]
                Color.clear
                    .frame(width: plotFrame.width, height: plotFrame.height)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let location) = phase {
                            // Show only the pinned marker when both point to the same sample.
                            let sample = nearestSample(at: location.x)
                            hoveredSample = sample == pinnedSample ? nil : sample
                        } else {
                            hoveredSample = nil
                        }
                    }
                    .onTapGesture { location in
                        if let sample = nearestSample(at: location.x) {
                            pinnedSample = sample
                            hoveredSample = nil
                        }
                    }
                    .position(x: plotFrame.midX, y: plotFrame.midY)
            }
        }
    }

    /// The last sample can fall between whole seconds.
    private func nearestSample(at x: CGFloat) -> TypingSpeedSample? {
        guard let targetSeconds = chartProxy.value(atX: x, as: Double.self) else {
            return nil
        }
        return samples.min {
            abs($0.elapsedTime / .seconds(1) - targetSeconds)
                < abs($1.elapsedTime / .seconds(1) - targetSeconds)
        }
    }
}

/// Shows which speed the user pinned and which one is under the pointer.
struct SpeedSelection: ChartContent {
    let sample: TypingSpeedSample
    let isPinned: Bool
    let endTime: Duration
    let otherSpeed: Double?

    var body: some ChartContent {
        let seconds = sample.elapsedTime / .seconds(1)
        let speed = sample.correctCharactersPerMinute
        let color = Color.accentColor

        RuleMark(x: .value("用时（秒）", seconds))
            .foregroundStyle(color)
            .zIndex(-1)
            .lineStyle(
                isPinned
                    ? StrokeStyle(lineWidth: 1, dash: [4, 3])
                    : StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0, 4])
            )
        PointMark(x: .value("用时（秒）", seconds), y: .value("速度（字/分）", speed))
            .symbol {
                Circle()
                    .fill(isPinned ? AnyShapeStyle(.background) : AnyShapeStyle(color.opacity(0.3)))
                    .strokeBorder(isPinned ? color : .clear, lineWidth: 2)
                    .frame(width: 10, height: 10)
            }
            .annotation(
                position: labelPosition, spacing: 6,
                overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
            ) {
                Text(speed, format: .number.precision(.fractionLength(2)))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .fixedSize()
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(color.opacity(0.7))
                    }
                    .allowsHitTesting(false)
            }
    }

    /// Put the higher speed above its point and the lower one below to separate nearby labels.
    private var labelPosition: AnnotationPosition {
        let useTrailingSide = sample.elapsedTime < endTime / 2
        guard let otherSpeed else {
            return useTrailingSide ? .trailing : .leading
        }
        let speed = sample.correctCharactersPerMinute
        if speed > otherSpeed || (speed == otherSpeed && isPinned) {
            return useTrailingSide ? .topTrailing : .topLeading
        }
        return useTrailingSide ? .bottomTrailing : .bottomLeading
    }
}
