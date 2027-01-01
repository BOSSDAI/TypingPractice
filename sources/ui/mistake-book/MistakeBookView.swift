#if os(macOS)
import SwiftUI

/// Browses and selects terms without mutating the paused typing session.
struct MistakeBookView: View {
    @Bindable var model: MistakeBook
    let compact: Bool
    @Environment(\.practicePanelSpacing) private var panelSpacing
    let onPractice: ([String]) -> Void

    @FocusState private var searching: Bool
    @State private var adding = false
    @State private var today = Date.now
    @FocusState private var focusedBound: String?
    @State private var pendingRemoval: Set<String> = []

    private var editingText: Bool { searching || adding || focusedBound != nil }

    var body: some View {
        let rows = model.draft.results(today: today)
        GeometryReader { geometry in
            let panelInset: CGFloat = compact ? 12 : 20
            VStack(spacing: panelSpacing) {
                BookFilterPanel(
                    filter: $model.draft.filter, focusedBound: $focusedBound, compact: compact,
                    availableWidth: max(0, geometry.size.width - 2 * panelInset)
                )
                .padding(.horizontal, panelInset)
                .padding(.vertical, compact ? 12 : 16)
                .modifier(PanelStyle())

                VStack(spacing: 0) {
                    listToolbar(count: rows.count)
                        .padding(.horizontal, panelInset)
                        .padding(.top, compact ? 10 : 14)
                    MistakeBookList(
                        book: $model.draft, rows: rows, compact: compact,
                        horizontalInset: panelInset
                    ) { id in
                        pendingRemoval = [id]
                    }
                    Divider()
                    selectionBar(rows)
                        .padding(.horizontal, panelInset)
                        .padding(.vertical, compact ? 8 : 12)
                }
                .modifier(PanelStyle())
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            today = .now
        }
        .onChange(of: model.draft.scope) {
            searching = false
            focusedBound = nil
        }
        .alert(
            "从错题本移除所选的 \(pendingRemoval.count) 项？",
            isPresented: Binding(
                get: { !pendingRemoval.isEmpty },
                set: { if !$0 { pendingRemoval.removeAll() } }),
            presenting: pendingRemoval
        ) { terms in
            Button("取消", role: .cancel) {}
            Button("移除", role: .destructive) { model.remove(terms) }
        } message: { terms in
            Text(terms.sorted().prefix(6).joined(separator: "、") + (terms.count > 6 ? "…" : ""))
        }
    }

    private func listToolbar(count: Int) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            scopePicker
            Text("\(count) 项")
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
            Spacer(minLength: 0)
            if model.draft.canUndo {
                Button("撤销移除", systemImage: "arrow.uturn.backward") { model.undoRemoval() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .keyboardShortcut("z")
                    .disabled(editingText)
                    .help("撤销移除（⌘Z）")
            }
            HStack(spacing: 0) {
                Button {
                    adding = true
                } label: {
                    Image(systemName: "plus").frame(width: 36, height: 30).contentShape(Rectangle())
                }
                .help("添加字词")
                .accessibilityLabel("添加字词")
                .popover(isPresented: $adding) { AddBookTerms(model: model) }
                Divider().frame(height: 15)
                Button {
                    pendingRemoval = model.draft.selected
                } label: {
                    Image(systemName: "trash").frame(width: 36, height: 30).contentShape(
                        Rectangle())
                }
                .keyboardShortcut(
                    editingText ? nil : KeyboardShortcut(.delete, modifiers: .command)
                )
                .disabled(model.draft.selected.isEmpty)
                .help("移除全部已选字词（⌘⌫）")
                .accessibilityLabel("移除全部已选字词")
            }
            .font(.system(size: 15, weight: .medium))
            .buttonStyle(.borderless)
            .foregroundStyle(.primary)
            .background(.primary.opacity(0.045), in: Capsule())
            .overlay(Capsule().strokeBorder(.primary.opacity(0.07)).allowsHitTesting(false))

            HStack(spacing: 6) {
                Button("查找", systemImage: "magnifyingglass") { searching = true }
                    .keyboardShortcut("f")
                    .labelStyle(.iconOnly)
                    .help("查找（⌘F）")
                TextField("搜索字词", text: $model.draft.query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .onExitCommand {
                        model.draft.query = ""
                        searching = false
                    }
                if !model.draft.query.isEmpty {
                    Button("清除搜索", systemImage: "xmark.circle.fill") { model.draft.query = "" }
                        .labelStyle(.iconOnly)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10)
            .frame(minWidth: 132, maxWidth: compact ? 144 : 182)
            .frame(height: 30)
            .background(.primary.opacity(0.045), in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    searching ? Color.accentColor : Color.primary.opacity(0.08),
                    lineWidth: searching ? 2 : 1
                ).allowsHitTesting(false)
            }
        }
        .frame(height: 32)
    }

    private var scopePicker: some View {
        Picker(
            "字词范围", selection: Binding(get: { model.draft.scope }, set: { model.draft.show($0) })
        ) {
            ForEach(MistakeBookDraft.Scope.allCases, id: \.self) { scope in
                Text(scope.rawValue).tag(scope)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private func selectionBar(_ rows: [MistakeBookEntry]) -> some View {
        let selectedCount = rows.count { model.draft.selected.contains($0.id) }
        let all = selectedCount == rows.count && !rows.isEmpty
        let mark =
            all ? "checkmark.square.fill" : selectedCount == 0 ? "square" : "minus.square.fill"
        return HStack(spacing: 12) {
            Button {
                model.draft.select(rows, included: !all)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: mark)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(selectedCount == 0 ? Color.secondary : .accentColor)
                        .frame(width: 17)
                    Text(model.draft.isRestricted ? "全选当前结果" : "全选")
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(rows.isEmpty)
            .accessibilityValue("已选 \(selectedCount) 项，共 \(rows.count) 项")
            .background {
                if !editingText {
                    Button("全选当前结果") { model.draft.select(rows, included: true) }
                        .keyboardShortcut("a").hidden()
                }
            }
            if !model.draft.selected.isEmpty {
                Divider().frame(height: 14)
                Text(
                    "已选 \(model.draft.selected.count) 项 · \(model.draft.selected.reduce(0) { $0 + $1.count }) 字"
                )
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button("练习所选", systemImage: "keyboard") {
                searching = false
                focusedBound = nil
                onPractice(model.draft.selectedTerms)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.draft.selected.isEmpty)
        }
        .frame(height: 34)
    }
}
#endif
