#if os(macOS)
import SwiftUI

struct HistoryRecords: View {
    let entries: [HistoryEntry]
    let compact: Bool

    var body: some View {
        LazyVStack(spacing: 0) {
            HStack {
                Label(HistoryPanel.records.title, systemImage: HistoryPanel.records.icon)
                Text("保留 90 天")
                    .font(.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("字数").frame(width: 54, alignment: .trailing)
                Text("用时").frame(width: 70, alignment: .trailing)
                Text("速度（字/分）").frame(width: 84, alignment: .trailing)
                Text("准确率").frame(width: 62, alignment: .trailing)
            }
            .font(AppTheme.panelTitleFont)
            .foregroundStyle(.secondary)
            .padding(.bottom, 12)

            if entries.isEmpty {
                Text("当前范围内暂无练习记录")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 64)
            }
            ForEach(entries) { entry in
                Divider()
                row(entry)
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 5)
        .modifier(PanelStyle())
    }

    private func row(_ entry: HistoryEntry) -> some View {
        let attempt = entry.attempt
        let stats = attempt.statistics
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(attempt.title ?? attempt.source.label)
                        .fontWeight(.medium)
                        .help(attempt.source.label)
                    if attempt.isShuffled {
                        Image(systemName: "shuffle").foregroundStyle(.secondary)
                            .accessibilityLabel("乱序").help("乱序")
                    }
                }
                HStack(spacing: 6) {
                    Text(
                        entry.completedAt,
                        format: .dateTime.year().month(.twoDigits).day(.twoDigits).hour().minute())
                    if attempt.isBackspaceDisabled {
                        Text("禁用退格").foregroundStyle(Color.accentColor).fixedSize()
                    }
                }
                .foregroundStyle(.secondary)
                .font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(stats.committedCharacterCount.formatted()).frame(width: 54, alignment: .trailing)
            Text(stats.elapsedTime.formatted(.time(pattern: .hourMinuteSecond)))
                .frame(width: 70, alignment: .trailing)
            Text(PracticeMetric.correctCharactersPerMinute.formatValue(stats))
                .frame(width: 84, alignment: .trailing)
            Text(PracticeMetric.accuracy.formatValue(stats))
                .frame(width: 62, alignment: .trailing)
        }
        .monospacedDigit()
        .font(compact ? .subheadline : .body)
    }
}

extension Passage.Source {
    fileprivate var label: String {
        switch self {
        case .initial: "默认文章"
        case .clipboard: "剪贴板"
        case .editor: "写字板"
        case .online: "网络文章"
        case .builtIn: "内置文章"
        case .mistakeBook: "错题本"
        case .personalArticle: "个人文章"
        }
    }
}
#endif
