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

    var body: some View {
        if let finalSample = samples.last {
            Chart {
                // The last running average covers the entire attempt.
                RuleMark(y: .value("平均速度", finalSample.correctCharactersPerMinute))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(.secondary)
                ForEach(samples, id: \.elapsedTime) { sample in
                    LineMark(
                        x: .value("用时（秒）", sample.elapsedTime / .seconds(1)),
                        y: .value("速度（字/分）", sample.correctCharactersPerMinute)
                    )
                    .foregroundStyle(Color.accentColor)
                }
                // A single sample has no line segment, so always mark the finish.
                PointMark(
                    x: .value("用时（秒）", finalSample.elapsedTime / .seconds(1)),
                    y: .value("速度（字/分）", finalSample.correctCharactersPerMinute)
                )
                .foregroundStyle(Color.accentColor)
            }
            .chartXScale(
                domain: 0...(finalSample.elapsedTime / .seconds(1)),
                range: .plotDimension(endPadding: 28)
            )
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
