import SwiftUI

/// Reviews a local copy of the suggestions. Only confirmation passes terms to the caller.
struct EditableMistakeReview: View {
    @Environment(\.passageDialog) private var dialog
    @State var draft: MistakeReviewDraft
    let onConfirm: ([String]) -> Void

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                MistakeReviewLabel()
                    .font(.title2.bold())
                Spacer()
                Text("已选 \(draft.includedTerms.count) 项")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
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
                Button("撤销", systemImage: "arrow.uturn.backward") {
                    draft.undo()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("撤销（⌘Z）")
                .keyboardShortcut("z")
                .disabled(!draft.canUndo)
                Spacer()
                Button("取消", role: .cancel) { dialog.wrappedValue = nil }
                    .keyboardShortcut(.cancelAction)
                Button("加入错题本") { onConfirm(draft.includedTerms) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.includedTerms.isEmpty)
            }
            .controlSize(.large)
        }
        .padding(24)
        #if os(macOS)
        .modifier(PassageSheetLayout())
        #endif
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
