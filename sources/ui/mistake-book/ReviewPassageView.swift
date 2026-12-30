import SwiftUI

/// Edits selections on top of the original text. Only the active term shows its controls.
struct ReviewPassageView: View {
    @Binding var draft: MistakeReviewDraft
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .title3) private var fontSize: CGFloat = 19
    @FocusState private var hasFocus: Bool
    @State private var hovered: Int?
    @State private var focused: Int?
    @State private var drag: Resize?

    private struct Resize {
        let id: Int
        let edge: MistakeReviewDraft.Edge
        var boundary: Int
    }

    // The opposite end stays inside the selection even when the left handle moves right.
    private var active: Int? {
        if let drag {
            if drag.edge == .left,
                let term = draft.selections.first(where: { $0.id == drag.id })
            {
                return term.range.upperBound - 1
            }
            return drag.id
        }
        return hovered ?? (hasFocus ? focused : nil)
    }

    private var preview: [ReviewSelection] {
        guard let drag else { return draft.selections }
        return draft.resizing(drag.id, edge: drag.edge, to: drag.boundary)
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = ReviewPassageLayout(
                draft: draft, width: geometry.size.width - 36, fontSize: fontSize)
            ScrollViewReader { scroll in
                ScrollView {
                    passage(layout)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                }
                .focusable()
                .focused($hasFocus)
                .focusEffectDisabled()
                .onChange(of: hasFocus) {
                    if hasFocus && focused == nil { focused = draft.selections.first?.id }
                }
                .onKeyPress(keys: [.leftArrow, .rightArrow, .space], action: handleKey)
                .onChange(of: focused) {
                    if let focused { scroll.scrollTo(focused) }
                }
            }
        }
    }

    private func passage(_ layout: ReviewPassageLayout) -> some View {
        let selections = preview
        let excluded = Set(selections.filter { !$0.isIncluded }.flatMap(\.range))
        let segments = layout.segments(for: selections)
        let activeSegments = segments.filter { $0.selection.range.contains(active ?? -1) }
        let highlighter = PassageHighlighter(colorScheme: scheme)
        return ZStack(alignment: .topLeading) {
            ForEach(layout.cells) { cell in
                if cell.isOmission {
                    Button {
                        draft.expanded.insert(cell.id)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: cell.frame.width - 6, height: 21)
                            .background(.quaternary, in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("展开省略的原文")
                    .accessibilityLabel("展开省略的 \(cell.range.count) 个字")
                    .position(x: cell.frame.midX, y: cell.frame.midY)
                } else {
                    let inactive = excluded.contains(cell.id)
                    Text(String(draft.characters[cell.id]))
                        .foregroundStyle(inactive ? Color.secondary : Color.primary)
                        .font(.system(size: fontSize))
                        .fixedSize()
                        .frame(width: cell.frame.width, height: cell.frame.height - 6)
                        .background {
                            if !inactive, let mark = draft.highlights[cell.id] {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(highlighter.color(for: mark))
                            }
                        }
                        .position(x: cell.frame.midX, y: cell.frame.midY)
                        .accessibilityHidden(true)
                }
            }
            ForEach(segments) { segment in
                outline(segment)
                    .position(x: segment.frame.midX, y: segment.frame.midY)
                    .id(segment.id)
            }
            if let first = activeSegments.first, let last = activeSegments.last {
                if first.selection.isIncluded {
                    handle(.left, frame: first.frame, layout: layout)
                    handle(.right, frame: last.frame, layout: layout)
                }
                if drag == nil {
                    closeButton(last)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: layout.height)
        .contentShape(Rectangle())
        .coordinateSpace(name: "reviewPassage")
        .onContinuousHover { phase in
            guard drag == nil else { return }
            guard case .active(let point) = phase else {
                hovered = nil
                return
            }
            // Keep the handles and close button reachable beyond the text's bounds.
            if let first = activeSegments.first, let last = activeSegments.last,
                (abs(point.x - last.frame.maxX) < 10 && abs(point.y - last.frame.minY) < 10)
                    || (abs(point.x - first.frame.minX) < 10
                        && abs(point.y - first.frame.maxY) < 10)
                    || (abs(point.x - last.frame.maxX) < 10 && abs(point.y - last.frame.maxY) < 10)
            {
                return
            }
            if let hit = segments.first(where: { $0.frame.contains(point) }) {
                hovered = hit.selection.id
            } else if !activeSegments.contains(where: {
                $0.frame.insetBy(dx: -10, dy: -13).contains(point)
            }) {
                hovered = nil
            }
        }
    }

    private func outline(_ segment: ReviewPassageLayout.Segment) -> some View {
        let term = segment.selection
        let included = term.isIncluded
        let isActive = term.range.contains(active ?? -1)
        let color = included ? Color.accentColor : Color.secondary
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let name = String(draft.characters[term.range])
        return
            shape
            .fill(included ? color.opacity(isActive ? 0.10 : 0.02) : Color.gray.opacity(0.16))
            .overlay {
                shape.strokeBorder(
                    color.opacity(isActive ? 1 : 0.72),
                    style: StrokeStyle(lineWidth: isActive ? 2 : 1.2, dash: included ? [] : [4, 3]))
            }
            .frame(width: segment.frame.width - 1, height: segment.frame.height)
            .contentShape(Rectangle())
            .onTapGesture {
                if !included { draft.toggle(term.id) }
                focused = term.id
                hasFocus = true
            }
            .contextMenu { menu(for: term) }
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityHint("空格切换选择，按住 Shift 或 Option 并按方向键调整范围")
            .accessibilityValue(included ? "已选择" : "已取消")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { draft.toggle(term.id) }
            .accessibilityActions { menu(for: term) }
    }

    private func closeButton(_ segment: ReviewPassageLayout.Segment) -> some View {
        let term = segment.selection
        let title = term.isIncluded ? "取消选择" : "恢复选择"
        return Button {
            draft.toggle(term.id)
        } label: {
            Image(systemName: term.isIncluded ? "xmark.circle.fill" : "plus.circle.fill")
                .font(.system(size: 15, weight: .medium))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Color.accentColor)
                .background(.background, in: Circle().inset(by: -1))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .position(x: segment.frame.maxX - 1, y: segment.frame.minY + 1)
    }

    private func handle(
        _ edge: MistakeReviewDraft.Edge, frame: CGRect, layout: ReviewPassageLayout
    ) -> some View {
        let x = edge == .left ? frame.minX + 1 : frame.maxX - 1
        return Circle()
            .fill(Color.accentColor)
            .frame(width: 9, height: 9)
            .overlay(Circle().stroke(.background, lineWidth: 1))
            .frame(width: 20, height: 20)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named("reviewPassage"))
                    .onChanged { value in
                        guard let id = drag?.id ?? active else { return }
                        let point = value.location
                        if let gap = layout.cells.first(where: {
                            $0.isOmission && $0.frame.insetBy(dx: 0, dy: -10).contains(point)
                        }) {
                            draft.expanded.insert(gap.id)
                            return
                        }
                        drag = Resize(id: id, edge: edge, boundary: layout.boundary(at: point))
                    }
                    .onEnded { _ in
                        guard drag != nil, let active else { return }
                        select(preview, containing: active)
                        self.drag = nil
                        hovered = nil
                    }
            )
            .position(x: x, y: frame.maxY + 2)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func menu(for term: ReviewSelection) -> some View {
        if term.isIncluded {
            let range = term.range
            Button("向左扩一字") { move(term, edge: .left, by: -1) }
                .disabled(!draft.canExtend(term, toward: .left))
            Button("向右扩一字") { move(term, edge: .right, by: 1) }
                .disabled(!draft.canExtend(term, toward: .right))
            if range.count > 1 {
                Button("左侧缩一字") { move(term, edge: .left, by: 1) }
                Button("右侧缩一字") { move(term, edge: .right, by: -1) }
                Menu("拆分") {
                    ForEach((range.lowerBound + 1)..<range.upperBound, id: \.self) { point in
                        let left = String(draft.characters[range.lowerBound..<point])
                        let right = String(draft.characters[point..<range.upperBound])
                        Button("\(left) ｜ \(right)") { draft.split(term.id, at: point) }
                    }
                }
            }
            Divider()
        }
        Button(term.isIncluded ? "取消选择" : "恢复选择") { draft.toggle(term.id) }
    }

    private func select(_ terms: [ReviewSelection], containing position: Int) {
        draft.apply(terms)
        focused = terms.first(where: { $0.range.contains(position) })?.id
        hasFocus = true
    }

    private func move(_ term: ReviewSelection, edge: MistakeReviewDraft.Edge, by delta: Int) {
        let boundary = edge == .left ? term.range.lowerBound : term.range.upperBound
        let edited = draft.resizing(term.id, edge: edge, to: boundary + delta)
        select(edited, containing: edge == .left ? term.range.upperBound - 1 : term.id)
    }

    private func handleKey(_ key: KeyPress) -> KeyPress.Result {
        guard !draft.selections.isEmpty else { return .ignored }
        hovered = nil
        guard let index = draft.selections.firstIndex(where: { $0.id == focused }) else {
            focused = draft.selections.first?.id
            return .handled
        }
        let term = draft.selections[index]
        let left = key.key == .leftArrow
        if key.key == .space {
            draft.toggle(term.id)
        } else if key.modifiers.contains(.shift) {
            move(term, edge: left ? .left : .right, by: left ? -1 : 1)
        } else if key.modifiers.contains(.option) {
            move(term, edge: left ? .left : .right, by: left ? 1 : -1)
        } else {
            let next = min(max(0, index + (left ? -1 : 1)), draft.selections.count - 1)
            focused = draft.selections[next].id
        }
        return .handled
    }
}
