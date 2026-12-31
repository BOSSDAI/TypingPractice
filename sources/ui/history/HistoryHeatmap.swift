#if os(macOS)
import SwiftUI

/// Each blue cell represents the number of committed characters on one local day.
struct HistoryHeatmap: View {
    let activity: PracticeCalendar
    @Environment(\.colorScheme) private var scheme
    @State private var hovered: PracticeCalendar.Day?

    private static let thresholds = [0, 1, 500, 1500, 3000]
    private let rowHeight: CGFloat = 13
    private let monthHeight: CGFloat = 17

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label(HistoryPanel.heatmap.title, systemImage: HistoryPanel.heatmap.icon)
                    .font(AppTheme.panelTitleFont)
                Text(hovered.map(description) ?? "练习了 \(activity.activeDays) 天")
                    .font(.subheadline.monospacedDigit())
                Spacer()
                legend
            }
            .foregroundStyle(.secondary)
            .lineLimit(1)

            if activity.days.count <= 31 {
                strip
            } else {
                weeklyGrid
            }
        }
        .padding(18)
        .modifier(PanelStyle())
    }

    /// Short periods fit in a single row without stretching one week to seven rows.
    private var strip: some View {
        HStack(spacing: activity.days.count <= 10 ? 6 : 2) {
            ForEach(activity.days) { day in
                VStack(spacing: 5) {
                    cell(day)
                        .frame(height: 22)
                    Text(
                        activity.days.count <= 10
                            ? day.date.formatted(.dateTime.month(.defaultDigits).day())
                            : String(Calendar.current.component(.day, from: day.date))
                    )
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onHover { inside in
                    if inside { hovered = day } else if hovered?.date == day.date { hovered = nil }
                }
            }
        }
    }

    private var weeklyGrid: some View {
        HStack(spacing: 6) {
            VStack(spacing: 0) {
                ForEach(["一", "三", "五", "日"], id: \.self) { label in
                    Text(label).frame(height: rowHeight)
                    if label != "日" { Spacer().frame(height: rowHeight) }
                }
            }
            .padding(.top, monthHeight)
            GeometryReader { proxy in
                let step = max(9, proxy.size.width / CGFloat(activity.columnCount))
                ScrollView(.horizontal) {
                    weeks(step: step)
                }
                .defaultScrollAnchor(.trailing)
            }
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
        .frame(height: monthHeight + rowHeight * 7)
    }

    private func weeks(step: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(activity.months) { month in
                if CGFloat(activity.columnCount - month.column) * step >= 24 {
                    Text(
                        verbatim: month.number == 1 && activity.days.count > 366
                            ? String(month.year) : "\(month.number)月"
                    )
                    .fixedSize()
                    .offset(x: CGFloat(month.column) * step)
                }
            }
            ForEach(activity.days) { day in
                cell(day)
                    .frame(width: step - 2, height: rowHeight - 2)
                    .offset(
                        x: CGFloat(day.column) * step, y: monthHeight + CGFloat(day.row) * rowHeight
                    )
            }
        }
        .frame(
            width: step * CGFloat(activity.columnCount), height: monthHeight + rowHeight * 7,
            alignment: .topLeading
        )
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            guard case .active(let point) = phase else {
                hovered = nil
                return
            }
            let column = Int(floor(point.x / step))
            let row = Int(floor((point.y - monthHeight) / rowHeight))
            let day = activity.day(column: column, row: row)
            if day?.date != hovered?.date { hovered = day }
        }
    }

    private func cell(_ day: PracticeCalendar.Day) -> some View {
        let level = Self.thresholds.lastIndex { $0 <= day.characters } ?? 0
        let shape = RoundedRectangle(cornerRadius: 2.5)
        return shape.fill(color(level))
            .overlay {
                if hovered?.date == day.date { shape.strokeBorder(Color.primary, lineWidth: 1) }
            }
            .accessibilityLabel(description(day))
    }

    private var legend: some View {
        HStack(spacing: 4) {
            Text("少")
            ForEach(Self.thresholds.indices, id: \.self) { level in
                RoundedRectangle(cornerRadius: 2)
                    .fill(color(level))
                    .frame(width: 10, height: 10)
                    .help(level == 0 ? "未练习" : "至少 \(Self.thresholds[level]) 字")
            }
            Text("多")
        }
        .font(.caption)
    }

    private func color(_ level: Int) -> Color {
        if level == 0 { return Color.primary.opacity(scheme == .dark ? 0.12 : 0.07) }
        return Color.blue.opacity(Double(level) / Double(Self.thresholds.count - 1))
    }

    private func description(_ day: PracticeCalendar.Day) -> String {
        let date = day.date.formatted(.dateTime.year().month().day())
        return "\(date) · \(day.characters.formatted()) 字"
    }
}
#endif
