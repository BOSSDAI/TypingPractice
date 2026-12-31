#if os(macOS)
import SwiftUI

/// Raw values are persisted as hidden bits, so new panels are visible by default.
enum HistoryPanel: Int, CaseIterable {
    case volume = 0
    case duration = 1
    case speed = 2
    case accuracy = 3
    case heatmap = 6
    case trend = 4
    case records = 5

    var title: LocalizedStringKey {
        switch self {
        case .volume: "练习字数"
        case .duration: "练习用时"
        case .speed: "平均速度"
        case .accuracy: "准确率"
        case .heatmap: "练习热力图"
        case .trend: "练习趋势"
        case .records: "练习明细"
        }
    }

    var icon: String {
        switch self {
        case .volume: "textformat.123"
        case .duration: "timer"
        case .speed: "speedometer"
        case .accuracy: "target"
        case .heatmap: "calendar"
        case .trend: "chart.bar"
        case .records: "list.bullet"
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
                Text(value).font(.system(.title, design: .rounded).weight(.semibold))
                if panel == .speed {
                    Text("字/分").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .modifier(PanelStyle())
        .accessibilityElement(children: .combine)
    }

    private var value: String {
        switch panel {
        case .volume: PracticeMetric.committedCharacterCount.formatValue(stats)
        case .duration: stats.elapsedTime.formatted(.time(pattern: .hourMinuteSecond))
        case .speed: PracticeMetric.correctCharactersPerMinute.formatValue(stats)
        case .accuracy: PracticeMetric.accuracy.formatValue(stats)
        default: ""
        }
    }

    private var detail: String {
        switch panel {
        case .volume: return "共 \(summary.totals.attempts) 次练习"
        case .duration: return "练习 \(summary.activeDays) 天"
        case .speed: return "击键 \(PracticeMetric.keystrokesPerSecond.formatValue(stats)) 次/秒"
        case .accuracy:
            let rate = summary.totals.firstTryAccuracy?.formatted(
                .percent.precision(.fractionLength(1)))
            return "一次正确 \(rate ?? "—")"
        default: return ""
        }
    }
}
#endif
