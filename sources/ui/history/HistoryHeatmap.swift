#if os(macOS)
import SwiftUI

/// Each square represents the number of committed characters on one local day.
struct HistoryHeatmap: View {
    let activity: PracticeCalendar
    @Environment(\.colorScheme) private var scheme
    @State private var hovered: PracticeCalendar.Day?

    // Fixed bands keep the same volume comparable across days and editing modes.
    private static let thresholds = [0, 1, 500, 1500, 3000]
    private let weekdayWidth: CGFloat = 18

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label(HistoryPanel.heatmap.title, systemImage: HistoryPanel.heatmap.icon)
                    .font(AppTheme.panelTitleFont)
                Text(hovered.map(description) ?? "近一年练习了 \(activity.activeDays) 天")
                    .font(.subheadline.monospacedDigit())
                Spacer()
                legend
            }
            .foregroundStyle(.secondary)
            .lineLimit(1)

            GeometryReader { proxy in
                let step = max(3, (proxy.size.width - weekdayWidth) / CGFloat(activity.columnCount))
                let side = step - (step < 11 ? 2 : 3)
                let top: CGFloat = 17
                ZStack(alignment: .topLeading) {
                    ForEach(activity.months) { month in
                        if month.column + 2 < activity.columnCount {
                            Text("\(month.number)月")
                                .fixedSize()
                                .offset(x: weekdayWidth + CGFloat(month.column) * step)
                        }
                    }
                    ForEach([0, 2, 4, 6], id: \.self) { row in
                        Text(["一", "三", "五", "日"][row / 2])
                            .frame(height: step)
                            .offset(y: top + CGFloat(row) * step)
                    }
                    ForEach(activity.days) { day in
                        let level = Self.thresholds.lastIndex { $0 <= day.characters } ?? 0
                        let shape = RoundedRectangle(cornerRadius: min(2.5, side / 4))
                        shape.fill(color(level))
                            .overlay {
                                if hovered?.date == day.date {
                                    shape.stroke(Color.primary, lineWidth: 1)
                                }
                            }
                            .frame(width: side, height: side)
                            .frame(width: step, height: step)
                            .accessibilityLabel(description(day))
                            .offset(
                                x: weekdayWidth + CGFloat(day.column) * step,
                                y: top + CGFloat(day.row) * step)
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .frame(width: proxy.size.width, height: top + step * 7, alignment: .topLeading)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    guard case .active(let point) = phase else {
                        hovered = nil
                        return
                    }
                    let column = Int(floor((point.x - weekdayWidth) / step))
                    let row = Int(floor((point.y - top) / step))
                    let day = activity.day(column: column, row: row)
                    if day?.date != hovered?.date { hovered = day }
                }
            }
            .aspectRatio(CGFloat(activity.columnCount) / 7, contentMode: .fit)
            .padding(.bottom, 17)
        }
        .padding(18)
        .modifier(PanelStyle())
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
        let green = scheme == .dark ? Color.green : Color(red: 0.06, green: 0.55, blue: 0.26)
        return green.opacity(Double(level) / 4)
    }

    private func description(_ day: PracticeCalendar.Day) -> String {
        let date = day.date.formatted(.dateTime.year().month().day())
        return "\(date) · \(day.characters.formatted()) 字"
    }
}
#endif
