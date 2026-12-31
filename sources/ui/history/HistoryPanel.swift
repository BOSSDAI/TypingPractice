#if os(macOS)
import SwiftUI

/// Raw values are persisted as hidden bits, so new panels are visible by default.
enum HistoryPanel: Int, CaseIterable {
    case volume = 0
    case duration = 1
    case speed = 2
    case keystrokes = 7
    case accuracy = 3
    case heatmap = 6
    case volumeTrend = 4
    case speedTrend = 8
    case accuracyTrend = 9
    case efficiencyTrend = 10
    case records = 5

    var title: LocalizedStringKey {
        switch self {
        case .volume: "练习字数"
        case .duration: "练习用时"
        case .speed: "平均速度"
        case .keystrokes: "平均击键"
        case .accuracy: "准确率"
        case .heatmap: "练习热力图"
        case .volumeTrend: "字数趋势"
        case .speedTrend: "速度趋势"
        case .accuracyTrend: "准确率趋势"
        case .efficiencyTrend: "击键效率趋势"
        case .records: "练习明细"
        }
    }

    var icon: String {
        switch self {
        case .volume: "textformat.123"
        case .duration: "timer"
        case .speed: "speedometer"
        case .keystrokes: "keyboard"
        case .accuracy: "target"
        case .heatmap: "calendar"
        case .volumeTrend, .speedTrend, .accuracyTrend, .efficiencyTrend: "chart.bar"
        case .records: "list.bullet"
        }
    }

    var trendMetric: PracticeMetric? {
        switch self {
        case .volumeTrend: .committedCharacterCount
        case .speedTrend: .correctCharactersPerMinute
        case .accuracyTrend: .accuracy
        case .efficiencyTrend: .keystrokeEfficiency
        default: nil
        }
    }

    var bit: Int { 1 << rawValue }

    func isVisible(in hidden: Int) -> Bool { hidden & bit == 0 }
}

struct HistoryMetric: View {
    let panel: HistoryPanel
    let summary: HistorySummary
    private var stats: PracticeStatistics { summary.totals.statistics }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(panel.title, systemImage: panel.icon)
                .font(AppTheme.panelTitleFont)
                .foregroundStyle(Color.accentColor)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 19, weight: .semibold, design: .rounded))
                if panel == .speed || panel == .keystrokes {
                    Text(panel == .speed ? "字/分" : "次/秒").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 16)
        .modifier(PanelStyle())
        .accessibilityElement(children: .combine)
    }

    private var value: String {
        switch panel {
        case .volume: PracticeMetric.committedCharacterCount.formatValue(stats)
        case .duration: stats.elapsedTime.formatted(.time(pattern: .hourMinuteSecond))
        case .speed: PracticeMetric.correctCharactersPerMinute.formatValue(stats)
        case .keystrokes: PracticeMetric.keystrokesPerSecond.formatValue(stats)
        case .accuracy: PracticeMetric.accuracy.formatValue(stats)
        default: ""
        }
    }

    private var detail: String {
        switch panel {
        case .volume: return "共 \(summary.totals.attempts) 次练习"
        case .duration: return "练习 \(summary.activeDays) 天"
        case .speed: return "正确 \(stats.correctCharacterCount.formatted()) 字"
        case .keystrokes: return "效率 \(PracticeMetric.keystrokeEfficiency.formatValue(stats))"
        case .accuracy:
            let rate = summary.totals.firstTryAccuracy?.formatted(
                .percent.precision(.fractionLength(1)))
            return "一次正确 \(rate ?? "—")"
        default: return ""
        }
    }
}
#endif
