#if os(macOS)
import SwiftUI

struct HistoryView: View {
    let workspace: PracticeWorkspace
    let compact: Bool
    @Environment(\.practicePanelSpacing) private var panelSpacing
    @AppStorage("history.hiddenPanels") private var hidden = 0
    @State private var period = HistoryPeriod.week
    @State private var mode = BackspaceMode.all
    @State private var trendMetric = PracticeMetric.committedCharacterCount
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
                            if HistoryPanel.trend.isVisible(in: hidden) {
                                HistoryTrend(summary: summary, metric: $trendMetric)
                            }
                            if HistoryPanel.records.isVisible(in: hidden) {
                                HistoryRecords(entries: summary.entries, compact: compact)
                            }
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                    }
                    .padding(.horizontal, -12)
                    .padding(.top, -10)
                    .id(period).id(mode)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in reload() }
        .onChange(of: period, reload)
        .onChange(of: mode, reload)
    }

    private func reload() {
        do {
            summary = try workspace.history(period: period, mode: mode)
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
                Text("近 7 天").tag(HistoryPeriod.week)
                Text("近 30 天").tag(HistoryPeriod.month)
                Text("全部").tag(HistoryPeriod.all)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Picker("退格模式", selection: $mode) {
                Text("全部模式").tag(BackspaceMode.all)
                Text("允许退格").tag(BackspaceMode.allowed)
                Text("禁用退格").tag(BackspaceMode.disabled)
            }
            .labelsHidden()
            .fixedSize()
            Button("显示面板", systemImage: "square.grid.2x2") { choosingPanels.toggle() }
                .buttonStyle(PanelActionStyle(layout: .menu))
                .help("选择要显示的面板")
                .popover(isPresented: $choosingPanels, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(HistoryPanel.allCases, id: \.self) { panel in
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
        let panels = [HistoryPanel.volume, .duration, .speed, .accuracy].filter {
            $0.isVisible(in: hidden)
        }
        if !panels.isEmpty {
            let count = compact && panels.count == 4 ? 2 : panels.count
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: count),
                spacing: spacing
            ) {
                ForEach(panels, id: \.self) { panel in
                    HistoryMetric(panel: panel, summary: summary)
                }
            }
        }
    }
}
#endif
