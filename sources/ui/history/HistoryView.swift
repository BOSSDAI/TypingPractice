#if os(macOS)
import SwiftUI

struct HistoryView: View {
    let workspace: PracticeWorkspace
    let compact: Bool
    @Environment(\.practicePanelSpacing) private var panelSpacing
    @AppStorage("history.hiddenPanels") private var hidden = 0
    @State private var period = HistoryPeriod.all
    @State private var summary: HistorySummary?
    @State private var failed = false
    @State private var choosingPanels = false

    private var spacing: CGFloat { min(16, max(10, panelSpacing)) }

    var body: some View {
        VStack(spacing: spacing) {
            toolbar
            Group {
                if failed {
                    ContentUnavailableView {
                        Label("无法读取历史记录", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("重试", action: reload)
                    }
                } else if !HistoryPanel.allCases.contains(where: { $0.isVisible(in: hidden) }) {
                    ContentUnavailableView {
                        Label("面板已全部隐藏", systemImage: "square.grid.2x2")
                    } actions: {
                        Button("显示全部面板") { hidden = 0 }
                    }
                } else if let summary {
                    ScrollView {
                        LazyVStack(spacing: spacing) {
                            metrics(summary)
                            if HistoryPanel.heatmap.isVisible(in: hidden) {
                                HistoryHeatmap(activity: summary.activity)
                            }
                            trends(summary)
                            if HistoryPanel.records.isVisible(in: hidden) {
                                HistoryRecords(entries: summary.entries, compact: compact)
                            }
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                    }
                    .padding(.horizontal, -12)
                    .padding(.top, -10)
                    .id(period)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in reload()
        }
        .onChange(of: period, reload)
    }

    private func reload() {
        do {
            summary = try workspace.history(period: period)
            failed = false
        } catch {
            failed = true
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Text("历史记录").font(.title2.bold())
            Spacer()
            Picker("时间范围", selection: $period) {
                Text("全部").tag(HistoryPeriod.all)
                Text("7 天").tag(HistoryPeriod.week)
                Text("30 天").tag(HistoryPeriod.month)
                Text("3 个月").tag(HistoryPeriod.threeMonths)
                Text("1 年").tag(HistoryPeriod.year)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Button("显示面板", systemImage: "square.grid.2x2") { choosingPanels.toggle() }
                .buttonStyle(PanelActionStyle(layout: .menu))
                .help("选择要显示的面板")
                .popover(isPresented: $choosingPanels, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(HistoryPanel.allCases, id: \.self) { panel in
                            if panel == .heatmap || panel == .records { Divider() }
                            Toggle(
                                panel.title,
                                isOn: Binding(
                                    get: { panel.isVisible(in: hidden) },
                                    set: { show in
                                        if show {
                                            hidden &= ~panel.bit
                                        } else {
                                            hidden |= panel.bit
                                        }
                                    }))
                        }
                        Divider()
                        Button("显示全部面板") { hidden = 0 }
                            .buttonStyle(.link)
                            .disabled(hidden == 0)
                    }
                    .fixedSize()
                    .padding(14)
                }
        }
    }

    @ViewBuilder
    private func metrics(_ summary: HistorySummary) -> some View {
        let panels = [HistoryPanel.volume, .duration, .speed, .keystrokes, .accuracy].filter {
            $0.isVisible(in: hidden)
        }
        if !panels.isEmpty {
            let count = compact && panels.count > 3 ? (panels.count + 1) / 2 : panels.count
            rows(panels, columns: count) { panel in
                HistoryMetric(panel: panel, summary: summary)
            }
        }
    }

    @ViewBuilder
    private func trends(_ summary: HistorySummary) -> some View {
        let panels = HistoryPanel.allCases.filter {
            $0.trendMetric != nil && $0.isVisible(in: hidden)
        }
        if !panels.isEmpty {
            rows(panels, columns: compact ? 1 : 2) { panel in
                if let metric = panel.trendMetric {
                    HistoryTrend(summary: summary, title: panel.title, metric: metric)
                }
            }
        }
    }

    /// Let the last row use the full width even when panels are hidden.
    private func rows<Content: View>(
        _ panels: [HistoryPanel], columns: Int,
        @ViewBuilder content: @escaping (HistoryPanel) -> Content
    ) -> some View {
        VStack(spacing: spacing) {
            ForEach(Array(stride(from: 0, to: panels.count, by: columns)), id: \.self) { index in
                HStack(spacing: spacing) {
                    ForEach(panels[index...].prefix(columns), id: \.self) { panel in
                        content(panel).frame(minWidth: 0, maxWidth: .infinity)
                    }
                }
            }
        }
    }
}
#endif
