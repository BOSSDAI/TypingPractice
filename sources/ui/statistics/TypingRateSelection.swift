import Charts
import SwiftUI

/// Coordinates the two markers so hovering over a pinned point never duplicates it.
struct TypingRateSelection {
    private(set) var hovered: TypingRateSample?
    private(set) var pinned: TypingRateSample?

    /// Shows a temporary marker until the pointer leaves the chart or reaches the pinned point.
    mutating func hover(over sample: TypingRateSample?) {
        hovered = sample == pinned ? nil : sample
    }

    /// Keeps the clicked point visible when the pointer moves away.
    mutating func pin(_ sample: TypingRateSample) {
        pinned = sample
        hovered = nil
    }

    /// Looks up the closest sample by elapsed time, preferring the earlier point on a tie.
    ///
    /// - Parameters:
    ///   - seconds: The pointer's time on the chart axis.
    ///   - samples: Samples in time order. The final time can be a fractional second.
    /// - Returns: The closest point, or nil for an empty series.
    static func nearestSample(to seconds: Double, in samples: [TypingRateSample])
        -> TypingRateSample?
    {
        var lower = samples.startIndex
        var upper = samples.endIndex
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if samples[middle].elapsedTime / .seconds(1) < seconds {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        guard lower > samples.startIndex else { return samples.first }
        guard lower < samples.endIndex else { return samples.last }
        let earlier = samples[lower - 1]
        let later = samples[lower]
        let midpoint = (earlier.elapsedTime + later.elapsedTime) / .seconds(2)
        return seconds <= midpoint ? earlier : later
    }
}

/// Uses the same chart coordinates for clicks and mouse movement.
struct TypingRateSelectionOverlay: View {
    let samples: [TypingRateSample]
    let chartProxy: ChartProxy
    @Binding var selection: TypingRateSelection

    var body: some View {
        GeometryReader { geometry in
            if let plotAnchor = chartProxy.plotFrame {
                let plotFrame = geometry[plotAnchor]
                Color.clear
                    .frame(width: plotFrame.width, height: plotFrame.height)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let location) = phase {
                            selection.hover(over: nearestSample(at: location.x))
                        } else {
                            selection.hover(over: nil)
                        }
                    }
                    .onTapGesture { location in
                        if let sample = nearestSample(at: location.x) {
                            selection.pin(sample)
                        }
                    }
                    .position(x: plotFrame.midX, y: plotFrame.midY)
            }
        }
    }

    /// The last sample can fall between whole seconds.
    private func nearestSample(at x: CGFloat) -> TypingRateSample? {
        guard let targetSeconds = chartProxy.value(atX: x, as: Double.self) else {
            return nil
        }
        return TypingRateSelection.nearestSample(to: targetSeconds, in: samples)
    }
}

/// Shows which value the user pinned and which one is under the pointer.
struct TypingRateMarker: ChartContent {
    let sample: TypingRateSample
    let axisLabel: LocalizedStringKey
    let isPinned: Bool
    let endTime: Duration
    let otherMarkerValue: Double?

    var body: some ChartContent {
        let seconds = sample.elapsedTime / .seconds(1)
        let value = sample.value
        let color = Color.accentColor

        RuleMark(x: .value("用时（秒）", seconds))
            .foregroundStyle(color)
            .zIndex(-1)
            .lineStyle(
                isPinned
                    ? StrokeStyle(lineWidth: 1, dash: [4, 3])
                    : StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0, 4])
            )
        PointMark(x: .value("用时（秒）", seconds), y: .value(axisLabel, value))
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
                Text(value, format: .number.precision(.fractionLength(2)))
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

    /// Put the higher value above its point and the lower one below to separate nearby labels.
    private var labelPosition: AnnotationPosition {
        let useTrailingSide = sample.elapsedTime < endTime / 2
        guard let otherMarkerValue else {
            return useTrailingSide ? .trailing : .leading
        }
        let value = sample.value
        if value > otherMarkerValue || (value == otherMarkerValue && isPinned) {
            return useTrailingSide ? .topTrailing : .topLeading
        }
        return useTrailingSide ? .bottomTrailing : .bottomLeading
    }
}
