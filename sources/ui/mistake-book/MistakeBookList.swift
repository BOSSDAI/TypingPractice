#if os(macOS)
import SwiftUI

/// Keeps the column headers fixed while scrolling through filtered terms.
struct MistakeBookList: View {
    typealias Column = MistakeBookDraft.Column
    @Binding var book: MistakeBookDraft
    let rows: [MistakeBookEntry]
    let compact: Bool
    let horizontalInset: CGFloat
    let onRemove: (String) -> Void
    @State private var hovered: String?

    private let selectionInset: CGFloat = 6
    private let checkboxSpace: CGFloat = 29
    private let sortArrowSpace: CGFloat = 15

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Column.allCases, id: \.self) { column in
                    if !compact || column != .added {
                        header(column)
                    }
                }
            }
            .padding(.horizontal, horizontalInset)
            .frame(height: 41)
            Divider()
            if rows.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { entry in
                            row(entry)
                            if entry.id != rows.last?.id {
                                Divider().padding(.horizontal, horizontalInset)
                            }
                        }
                    }
                }
                .id(book.scope)
                .id(book.column)
                .id(book.ascending)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var emptyState: some View {
        let empty = book.entries.isEmpty
        let noSelection = book.scope == .selected && book.selected.isEmpty
        return ContentUnavailableView {
            if empty {
                Label("暂无错题", systemImage: "text.book.closed")
            } else if noSelection {
                Label("尚未选择字词", systemImage: "checkmark.square")
            } else {
                Label("没有符合条件的字词", systemImage: "magnifyingglass")
            }
        } actions: {
            if !empty {
                Button("显示全部") {
                    book.show(.all)
                    book.query = ""
                    book.filter = .init()
                }
            }
        }
    }

    private func header(_ column: Column) -> some View {
        let active = book.column == column
        return Button {
            book.sort(by: column)
        } label: {
            HStack(spacing: 0) {
                Text(column.rawValue)
                    .lineLimit(1)
                Image(systemName: book.ascending ? "arrow.up" : "arrow.down")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: sortArrowSpace, alignment: .trailing)
                    .opacity(active ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(active ? Color.accentColor : .secondary)
            .padding(.leading, column == .text ? checkboxSpace : sortArrowSpace)
            .frame(
                minWidth: minimumWidth(column), maxWidth: .infinity,
                alignment: column == .text ? .leading : .center
            )
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("按" + column.rawValue + "排序")
        .accessibilityValue(active ? (book.ascending ? "升序" : "降序") : "")
        .contextMenu {
            if compact { Button("按加入时间排序") { book.sort(by: .added) } }
        }
    }

    private func minimumWidth(_ column: Column) -> CGFloat {
        switch column {
        case .text: return 110
        case .accuracy: return compact ? 104 : 128
        case .attempts, .errors, .lastPractice, .added: return 80
        }
    }

    private func row(_ entry: MistakeBookEntry) -> some View {
        let selected = book.selected.contains(entry.id)
        let fill =
            selected
            ? Color.accentColor.opacity(0.12)
            : Color.primary.opacity(hovered == entry.id ? 0.045 : 0)
        return Button {
            book.toggle(entry.id, extending: NSEvent.modifierFlags.contains(.shift), in: rows)
        } label: {
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(selected ? Color.accentColor : .secondary)
                        .frame(width: checkboxSpace, alignment: .leading)
                        .accessibilityHidden(true)
                    Text(entry.text)
                        .font(.system(size: 18, weight: .medium))
                        .lineLimit(2)
                }
                .frame(minWidth: minimumWidth(.text), maxWidth: .infinity, alignment: .leading)
                score(entry)
                    .frame(minWidth: minimumWidth(.accuracy), maxWidth: .infinity)
                Text(entry.attempts, format: .number)
                    .frame(minWidth: minimumWidth(.attempts), maxWidth: .infinity)
                Text(entry.errors, format: .number)
                    .frame(minWidth: minimumWidth(.errors), maxWidth: .infinity)
                date(entry.lastPractice)
                    .frame(minWidth: minimumWidth(.lastPractice), maxWidth: .infinity)
                if !compact {
                    date(entry.added)
                        .frame(minWidth: minimumWidth(.added), maxWidth: .infinity)
                }
            }
            .monospacedDigit()
            .padding(.horizontal, horizontalInset - selectionInset)
            .padding(.vertical, 7)
            .frame(minHeight: compact ? 43 : 49)
            .background(fill, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, selectionInset)
        .onHover { inside in
            if inside { hovered = entry.id } else if hovered == entry.id { hovered = nil }
        }
        .accessibilityValue(selected ? "已选择" : "未选择")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(entry.text)
        .contextMenu {
            Button(selected ? "取消选择" : "选择") { book.toggle(entry.id, in: rows) }
            Divider()
            Button("从错题本移除…", role: .destructive) { onRemove(entry.id) }
        }
    }

    @ViewBuilder private func score(_ entry: MistakeBookEntry) -> some View {
        if let accuracy = entry.accuracy {
            HStack(spacing: 7) {
                let barWidth: CGFloat = compact ? 44 : 66
                Capsule().fill(.primary.opacity(0.09))
                    .frame(width: barWidth, height: 5)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color.accentColor.opacity(0.82))
                            .frame(width: barWidth * accuracy, height: 5)
                    }
                Text(percentage(accuracy))
                    .frame(width: 42, alignment: .trailing)
            }
        } else {
            Text("未练习").font(.callout).foregroundStyle(.secondary)
        }
    }

    private func percentage(_ accuracy: Double) -> String {
        if accuracy > 0 && accuracy < 0.01 { return "<1%" }
        if accuracy > 0.99 && accuracy < 1 { return ">99%" }
        return accuracy.formatted(.percent.precision(.fractionLength(0)))
    }

    private func date(_ date: Date?) -> some View {
        let label: String
        if let date {
            let calendar = Calendar.current
            if calendar.isDateInToday(date) {
                label = "今天"
            } else if calendar.isDateInYesterday(date) {
                label = "昨天"
            } else if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
                label = date.formatted(.dateTime.month().day())
            } else {
                label = date.formatted(date: .numeric, time: .omitted)
            }
        } else {
            label = "—"
        }
        return Text(label).foregroundStyle(.secondary)
    }
}
#endif
