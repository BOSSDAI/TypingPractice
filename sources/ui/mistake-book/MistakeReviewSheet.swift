import SwiftUI

/// Shows a read-only summary of this attempt while the user reviews the passage.
struct MistakeReviewSheet: View {
    @Environment(\.passageDialog) private var dialog
    @Environment(\.colorScheme) private var colorScheme
    let session: PracticeSession

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            MistakeReviewLabel()
                .font(.title2.bold())
            HStack(spacing: 0) {
                summary
                Divider()
                passagePreview
            }
            .background(.background)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08))
            }
            HStack {
                Spacer()
                Button("关闭", role: .cancel) {
                    dialog.wrappedValue = nil
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        #if os(macOS)
        .modifier(PassageSheetLayout())
        #endif
    }

    private var summary: some View {
        let reviewHighlights: [PassageHighlight] = [.editedBeforeCommit, .corrected, .incorrect]
        let counts = PassageHighlighter.counts(in: session)
        let highlighter = PassageHighlighter(colorScheme: colorScheme)
        return VStack(alignment: .leading, spacing: 16) {
            Text("本次练习")
                .font(AppTheme.panelTitleFont)
                .foregroundStyle(.secondary)
            ForEach(reviewHighlights, id: \.self) { result in
                HStack {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(highlighter.color(for: result))
                        .frame(width: 12, height: 12)
                        .accessibilityHidden(true)
                    Text(result.title)
                    Spacer()
                    Text(counts[result, default: 0], format: .number)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .frame(width: 180, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.primary.opacity(0.03))
    }

    private var passagePreview: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("原文")
                .font(AppTheme.panelTitleFont)
                .foregroundStyle(.secondary)
            ScrollView {
                Text(PassageHighlighter(colorScheme: colorScheme).highlight(session))
                    .font(.title3)
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
    }
}

#if DEBUG
#Preview("Mistake Review") {
    MistakeReviewSheet(session: .makeCompletedPreviewSession())
}
#endif
