#if os(macOS)
import Charts
import SwiftUI

struct HistoryTrend: View {
    let summary: HistorySummary
    let title: LocalizedStringKey
    let metric: PracticeMetric
    @State private var selection: Date?

    private var isPercentage: Bool { metric == .accuracy || metric == .keystrokeEfficiency }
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
                Label(title, systemImage: "chart.bar")
                    .font(AppTheme.panelTitleFont)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let point = selected {
                    Text("\(label(point.start)) · \(metric.formatValue(point.totals.statistics))")
                        .font(.subheadline.monospacedDigit())
                } else if metric == .correctCharactersPerMinute {
                    Text("字/分").font(.caption).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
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
        .chartYScale(
            domain: .automatic(includesZero: true, dataType: Double.self) { values in
                if isPercentage { values = [0, 1] }
            }
        )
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
                if isPercentage {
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

    private var tickStride: Int {
        let labels = summary.groupsByMonth ? 4 : 5
        return max(1, (summary.intervals.count + labels - 1) / labels)
    }

    private func label(_ date: Date) -> String {
        date.formatted(
            summary.groupsByMonth
                ? .dateTime.year(.twoDigits).month(.twoDigits)
                : .dateTime.month(.defaultDigits).day())
    }

    private func value(_ stats: PracticeStatistics) -> Double? {
        switch metric {
        case .accuracy: stats.calculateAccuracy()
        case .keystrokeEfficiency: stats.keystrokeEfficiency
        case .correctCharactersPerMinute: stats.correctCharactersPerMinute
        case .committedCharacterCount: Double(stats.committedCharacterCount)
        default: nil
        }
    }
}
#endif
