import Charts
import SwiftUI

/// Shows the final average and trend for a completed attempt.
struct TypingRateChart: View {
    private let title: LocalizedStringKey
    private let averageLabel: LocalizedStringKey
    private let overallAverage: Double?
    private let windowSeconds: Int
    private let axisLabel: LocalizedStringKey
    private let samples: [TypingRateSample]
    private let emptyMessage: LocalizedStringKey

    init(metric: PracticeMetric, session: PracticeSession) {
        let statistics = session.makeStatisticsSnapshot()
        let formattedAverage = metric.formatValue(statistics)
        axisLabel = metric.title
        if metric == .keystrokesPerSecond {
            title = "击键趋势"
            windowSeconds = TypingRateSample.calculateKeystrokeWindowSeconds(
                for: statistics.elapsedTime)
            overallAverage = statistics.keystrokesPerSecond
            averageLabel = "整篇平均：\(formattedAverage) 次/秒"
            samples = TypingRateSample.keystrokes(
                from: session.keystrokeTimes, through: statistics.elapsedTime)
            emptyMessage =
                statistics.elapsedTime == .zero
                ? "用时为零，无法计算击键频率" : "本次练习未记录击键"
        } else {
            title = "速度趋势"
            windowSeconds = TypingRateSample.calculateSpeedWindowSeconds(
                for: statistics.elapsedTime)
            overallAverage = statistics.correctCharactersPerMinute
            averageLabel = "整篇平均：\(formattedAverage) 字/分"
            samples = TypingRateSample.speed(from: session.typingProgress)
            emptyMessage = "用时为零，无法计算速度"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(title, systemImage: "chart.xyaxis.line")
                    .font(.headline)
                Text("近 \(windowSeconds) 秒滑动平均")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(averageLabel)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if let overallAverage, !samples.isEmpty {
                TypingRatePlot(
                    axisLabel: axisLabel, samples: samples, overallAverage: overallAverage)
            } else {
                Text(emptyMessage)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(idealWidth: 440, maxWidth: 440)
        .padding()
    }
}

/// Compare the recent rate with a fixed reference for the entire attempt.
private struct TypingRatePlot: View {
    let axisLabel: LocalizedStringKey
    let samples: [TypingRateSample]
    let overallAverage: Double
    @State private var selection = TypingRateSelection()

    var body: some View {
        let hoveredSample = selection.hovered
        let pinnedSample = selection.pinned
        if let finalSample = samples.last {
            Chart {
                RuleMark(y: .value("整篇平均", overallAverage))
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
                    TypingRateMarker(
                        sample: pinnedSample, axisLabel: axisLabel, isPinned: true,
                        endTime: finalSample.elapsedTime,
                        otherMarkerValue: hoveredSample?.value)
                }
                if let hoveredSample {
                    TypingRateMarker(
                        sample: hoveredSample, axisLabel: axisLabel, isPinned: false,
                        endTime: finalSample.elapsedTime,
                        otherMarkerValue: pinnedSample?.value)
                }
            }
            .chartOverlay { chartProxy in
                TypingRateSelectionOverlay(
                    samples: samples, chartProxy: chartProxy, selection: $selection)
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
        samples: [TypingRateSample(elapsedTime: .milliseconds(500), value: 120)],
        overallAverage: 120
    )
    .frame(width: 440)
}

#Preview("No Elapsed Time") {
    TypingRateChart(metric: .keystrokesPerSecond, session: PracticeSession(passageText: "清"))
}
#endif
