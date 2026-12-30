import SwiftUI

/// Reviews a local copy of the suggestions. Only confirmation passes terms to the caller.
struct EditableMistakeReview: View {
    @Environment(\.passageDialog) private var dialog
    @Environment(\.colorScheme) private var scheme
    @State var draft: MistakeReviewDraft
    let onConfirm: ([String]) -> Void

    var body: some View {
        VStack(spacing: 18) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) {
                    title
                    Spacer(minLength: 0)
                    modeSwitches
                }
                VStack(alignment: .leading, spacing: 14) {
                    title
                    modeSwitches
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ReviewPassageView(draft: $draft)
                .background(.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(.primary.opacity(0.09))
                        .allowsHitTesting(false)
                }
            HStack(spacing: 12) {
                Button("恢复自动选择", systemImage: "arrow.counterclockwise") {
                    draft.reset()
                }
                .buttonStyle(.borderless)
                .disabled(!draft.canReset)
                Spacer()
                Button("取消", role: .cancel) { dialog.wrappedValue = nil }
                    .keyboardShortcut(.cancelAction)
                Button("加入错题本") { onConfirm(draft.includedTerms) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.includedTerms.isEmpty)
            }
            .controlSize(.large)
            .background {
                Button("撤销") { draft.undo() }
                    .keyboardShortcut("z")
                    .disabled(!draft.canUndo)
                    .hidden()
            }
        }
        .padding(24)
        #if os(macOS)
        .modifier(PassageSheetLayout())
        #endif
    }

    private var title: some View {
        MistakeReviewLabel()
            .font(.title2.bold())
            .fixedSize()
    }

    private var modeSwitches: some View {
        let highlighter = PassageHighlighter(colorScheme: scheme)
        return HStack(spacing: 15) {
            ForEach(MistakeReviewDraft.modes, id: \.self) { mode in
                if mode != MistakeReviewDraft.modes.first {
                    Divider().frame(height: 16)
                }
                Toggle(
                    mode.title,
                    isOn: Binding(
                        get: { draft.enabledModes.contains(mode) },
                        set: { enabled in
                            if enabled {
                                draft.enabledModes.insert(mode)
                            } else {
                                draft.enabledModes.remove(mode)
                            }
                        })
                )
                .toggleStyle(.switch)
                .tint(highlighter.color(for: mode))
            }
        }
        .controlSize(.small)
        .fixedSize()
    }
}

#if DEBUG
/// The sample's confirmation shows the hand-off without writing to the mistake book.
struct MistakeReviewExampleSheet: View {
    @Environment(\.passageDialog) private var dialog
    @State private var terms: [String] = []
    @State private var showsResult = false

    var body: some View {
        EditableMistakeReview(draft: MistakeReviewExample.makeDraft()) {
            terms = $0
            showsResult = true
        }
        .alert("收录预览（示例）", isPresented: $showsResult) {
            Button("返回调整", role: .cancel) {}
            Button("完成") { dialog.wrappedValue = nil }
        } message: {
            Text(terms.joined(separator: "、") + "\n\n本次示例不会写入错题本。")
        }
    }
}

#Preview("Editable mistake review") {
    MistakeReviewExampleSheet()
}
#endif
