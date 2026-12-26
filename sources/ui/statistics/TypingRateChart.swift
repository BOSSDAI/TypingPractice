import Charts
import SwiftUI

/// Shows the final average and trend for a completed attempt.
struct TypingRateChart: View {
    private let title: LocalizedStringKey
    private let average: LocalizedStringKey
    private let axisLabel: LocalizedStringKey
    private let samples: [TypingRateSample]
    private let emptyMessage: LocalizedStringKey

    init(metric: PracticeMetric, session: PracticeSession) {
        let statistics = session.makeStatisticsSnapshot()
        let formattedAverage = metric.formatValue(statistics)
        axisLabel = metric.title
        if metric == .keystrokesPerSecond {
            title = "击键趋势"
            average = "本次平均值：\(formattedAverage) 次/秒"
            samples = TypingRateSample.keystrokes(
                from: session.keystrokeTimes, through: statistics.elapsedTime)
            emptyMessage =
                statistics.elapsedTime == .zero
                ? "用时为零，无法计算击键频率" : "本次练习未记录击键"
        } else {
            title = "速度趋势"
            average = "本次平均值：\(formattedAverage) 字/分"
            samples = TypingRateSample.speed(from: session.typingProgress)
            emptyMessage = "用时为零，无法计算速度"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(title, systemImage: "chart.xyaxis.line")
                    .font(.headline)
                Spacer()
                Text(average)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if samples.isEmpty {
                Text(emptyMessage)
                    .foregroundStyle(.secondary)
            } else {
                TypingRatePlot(axisLabel: axisLabel, samples: samples)
            }
        }
        .frame(idealWidth: 440, maxWidth: 440)
        .padding()
    }
}

/// Plots the running average over active practice time, excluding pauses.
private struct TypingRatePlot: View {
    let axisLabel: LocalizedStringKey
    let samples: [TypingRateSample]
    @State private var hoveredSample: TypingRateSample?
    @State private var pinnedSample: TypingRateSample?

    var body: some View {
        if let finalSample = samples.last {
            Chart {
                RuleMark(y: .value("本次平均值", finalSample.value))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(.secondary)
                ForEach(samples, id: \.elapsedTime) { sample in
                    let time = PlottableValue.value("用时（秒）", sample.elapsedTime / .seconds(1))
                    let rate = PlottableValue.value(axisLabel, sample.value)
                    LineMark(x: time, y: rate)
                        .foregroundStyle(Color.accentColor)
                    // Hide the default marker when the user hovers over or pins the last point.
                    if sample == finalSample && sample != pinnedSample && sample != hoveredSample {
                        PointMark(x: time, y: rate)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                if let pinnedSample {
                    RateSelection(
                        sample: pinnedSample, axisLabel: axisLabel, isPinned: true,
                        endTime: finalSample.elapsedTime,
                        otherValue: hoveredSample?.value)
                }
                if let hoveredSample {
                    RateSelection(
                        sample: hoveredSample, axisLabel: axisLabel, isPinned: false,
                        endTime: finalSample.elapsedTime,
                        otherValue: pinnedSample?.value)
                }
            }
            .chartOverlay { chartProxy in
                RateSelectionOverlay(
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
            .chartYAxisLabel(axisLabel, position: .top, alignment: .leading)
            .frame(height: 220)
        }
    }
}

#if DEBUG
#Preview("Typing Speed Trend") {
    TypingRateChart(
        metric: .correctCharactersPerMinute, session: .makeCompletedPreviewSession())
}

#Preview("Keystroke Rate Trend") {
    TypingRateChart(metric: .keystrokesPerSecond, session: .makeCompletedPreviewSession())
}

#Preview("Single Speed Sample") {
    TypingRatePlot(
        axisLabel: PracticeMetric.correctCharactersPerMinute.title,
        samples: [TypingRateSample(elapsedTime: .milliseconds(500), value: 120)]
    )
    .frame(width: 440)
}

#Preview("No Elapsed Time") {
    TypingRateChart(metric: .keystrokesPerSecond, session: PracticeSession(passageText: "清"))
}
#endif
