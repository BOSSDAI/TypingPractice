import SwiftUI

/// Groups the loading controls with the scrollable passage text.
struct PassagePanel: View {
    let session: PracticeSession
    let attemptID: Int
    let onLoadPassage: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("原文", systemImage: "book")
                    .foregroundStyle(.secondary)
                Spacer()
                #if os(macOS)
                Text("⌘V 从剪贴板载文")
                    .foregroundStyle(Color.secondary)
                #endif
                LoadPassageMenu(
                    currentPassageText: session.passage.text, onLoadPassage: onLoadPassage)
            }
            .font(.subheadline.weight(.medium))
            PassageTextView(session: session, attemptID: attemptID)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .applyPracticePanelStyle()
    }
}

#if DEBUG
#Preview("Passage Panel") {
    @Previewable @State var session = PracticeSession.makePreviewSession()
    PassagePanel(session: session, attemptID: 0) { passageText in
        session = PracticeSession(passageText: passageText)
    }
    .padding()
    .frame(width: 720)
}
#endif
