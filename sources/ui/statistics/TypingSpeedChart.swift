import Charts
import SwiftUI

/// Shows the final average and speed trend for a completed attempt.
struct TypingSpeedChart: View {
    let samples: [TypingSpeedSample]
    let formattedAverage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("速度趋势", systemImage: "chart.xyaxis.line")
                    .font(.headline)
                Spacer()
                Text("本次平均值：\(formattedAverage) 字/分")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            TypingSpeedPlot(samples: samples)
        }
        .frame(idealWidth: 440, maxWidth: 440)
        .padding()
    }
}

/// Plots the running average over active practice time, excluding pauses.
private struct TypingSpeedPlot: View {
    let samples: [TypingSpeedSample]
    @State private var hoveredSample: TypingSpeedSample?
    @State private var pinnedSample: TypingSpeedSample?

    var body: some View {
        if let finalSample = samples.last {
            Chart {
                RuleMark(y: .value("平均速度", finalSample.correctCharactersPerMinute))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(.secondary)
                ForEach(samples, id: \.elapsedTime) { sample in
                    let time = PlottableValue.value("用时（秒）", sample.elapsedTime / .seconds(1))
                    let speed = PlottableValue.value("速度（字/分）", sample.correctCharactersPerMinute)
                    LineMark(x: time, y: speed)
                        .foregroundStyle(Color.accentColor)
                    // Hide the default marker when the user hovers over or pins the last point.
                    if sample == finalSample && sample != pinnedSample && sample != hoveredSample {
                        PointMark(x: time, y: speed)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                if let pinnedSample {
                    SpeedSelection(
                        sample: pinnedSample, isPinned: true, endTime: finalSample.elapsedTime,
                        otherSpeed: hoveredSample?.correctCharactersPerMinute)
                }
                if let hoveredSample {
                    SpeedSelection(
                        sample: hoveredSample, isPinned: false, endTime: finalSample.elapsedTime,
                        otherSpeed: pinnedSample?.correctCharactersPerMinute)
                }
            }
            .chartOverlay { chartProxy in
                SpeedSelectionOverlay(
                    samples: samples, chartProxy: chartProxy, hoveredSample: $hoveredSample,
                    pinnedSample: $pinnedSample)
            }
            .chartXScale(
                domain: 0...(finalSample.elapsedTime / .seconds(1)),
                range: .plotDimension(endPadding: 28)
            )
            // Keep the two labels separated even at the top and bottom of the plot.
            .chartYScale(range: .plotDimension(startPadding: 12, endPadding: 12))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6))
            }
            .chartXAxisLabel("用时（秒）", position: .bottom, alignment: .center)
            .chartYAxis {
                AxisMarks(position: .leading)
            }
            .chartYAxisLabel("速度（字/分）", position: .top, alignment: .leading)
            .frame(height: 220)
        } else {
            Text("用时为零，无法计算速度")
                .foregroundStyle(.secondary)
        }
    }
}

#if DEBUG
#Preview("Typing Speed Trend") {
    let session = PracticeSession.makeCompletedPreviewSession()
    TypingSpeedChart(
        samples: TypingSpeedSample.makeSamples(from: session.typingProgress),
        formattedAverage: PracticeMetric.correctCharactersPerMinute.formatValue(
            session.makeStatisticsSnapshot()))
}

#Preview("Single Speed Sample") {
    TypingSpeedChart(
        samples: [
            TypingSpeedSample(elapsedTime: .milliseconds(500), correctCharactersPerMinute: 120)
        ],
        formattedAverage: 120.0.formatted(.number.precision(.fractionLength(2))))
}

#Preview("No Elapsed Time") {
    TypingSpeedChart(samples: [], formattedAverage: "—")
}
#endif
