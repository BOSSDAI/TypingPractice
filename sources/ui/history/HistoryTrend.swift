#if os(macOS)
import Charts
import SwiftUI

struct HistoryTrend: View {
    let summary: HistorySummary
    @Binding var metric: PracticeMetric
    @State private var selection: Date?

    private var unit: Calendar.Component { summary.groupsByMonth ? .month : .day }
    private var selected: HistorySummary.Interval? {
        guard let selection else { return nil }
        return summary.intervals.first {
            Calendar.current.isDate($0.start, equalTo: selection, toGranularity: unit)
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label(HistoryPanel.trend.title, systemImage: HistoryPanel.trend.icon)
                    .font(AppTheme.panelTitleFont)
                    .foregroundStyle(.secondary)
                if let point = selected {
                    Text("\(label(point.start)) · \(metric.formatValue(point.totals.statistics))")
                        .font(.subheadline.monospacedDigit())
                }
                Spacer()
                Picker("趋势指标", selection: $metric) {
                    Text("字数").tag(PracticeMetric.committedCharacterCount)
                    Text("速度").tag(PracticeMetric.correctCharactersPerMinute)
                    Text("准确率").tag(PracticeMetric.accuracy)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .fixedSize()
            }
            if summary.totals.attempts == 0 {
                Label("完成跟打后即可查看趋势", systemImage: "chart.bar")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 132)
            } else {
                chart
            }
        }
        .padding(18)
        .modifier(PanelStyle())
    }

    private var chart: some View {
        Chart(summary.intervals) { point in
            if let value = value(point.totals.statistics) {
                BarMark(
                    x: .value("日期", point.start, unit: unit),
                    y: .value(metric.title, value),
                    width: .ratio(0.58)
                )
                .cornerRadius(4)
                .foregroundStyle(Color.accentColor.gradient)
                .opacity(selected == nil || point.id == selected?.id ? 1 : 0.45)
            }
        }
        .chartXScale(domain: domain)
        .chartXSelection(value: $selection)
        .chartXAxis {
            AxisMarks(values: summary.intervals.map(\.start) + [domain.upperBound]) { tick in
                // Keep one boundary per bar even when the label density is reduced.
                AxisValueLabel(centered: true) {
                    if tick.index < summary.intervals.count, tick.index.isMultiple(of: tickStride),
                        let date = tick.as(Date.self)
                    {
                        Text(label(date))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                if metric == .accuracy {
                    AxisValueLabel(format: FloatingPointFormatStyle<Double>.Percent.percent)
                } else {
                    AxisValueLabel()
                }
            }
        }
        .frame(height: 132)
    }

    /// Keep idle days in the domain when the selected metric has no rate for those days.
    private var domain: ClosedRange<Date> {
        let first = summary.intervals.first?.start ?? .now
        let last = summary.intervals.last?.start ?? first
        return first...(Calendar.current.date(byAdding: unit, value: 1, to: last) ?? last)
    }

    private var tickStride: Int { max(1, (summary.intervals.count + 6) / 7) }

    private func label(_ date: Date) -> String {
        date.formatted(
            summary.groupsByMonth
                ? .dateTime.year(.twoDigits).month(.twoDigits)
                : .dateTime.month(.defaultDigits).day())
    }

    private func value(_ stats: PracticeStatistics) -> Double? {
        switch metric {
        case .accuracy: stats.calculateAccuracy()
        case .correctCharactersPerMinute: stats.correctCharactersPerMinute
        default: Double(stats.committedCharacterCount)
        }
    }
}
#endif
