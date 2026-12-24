import SwiftUI

/// Groups passage loading controls with the scrollable reference text.
struct ReferencePanel: View {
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
                    currentPassage: session.referenceText, onLoadPassage: onLoadPassage)
            }
            .font(.subheadline.weight(.medium))
            ReferenceTextView(session: session, attemptID: attemptID)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .applyPracticePanelStyle()
    }
}

#if DEBUG
#Preview("Reference Panel") {
    @Previewable @State var session = PracticeSession.makePreviewSession()
    ReferencePanel(session: session, attemptID: 0) { passageText in
        session = PracticeSession(referenceText: passageText)
    }
    .padding()
    .frame(width: 720)
}
#endif
