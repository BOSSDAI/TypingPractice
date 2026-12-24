import SwiftUI

/// Groups the loading controls with the scrollable passage text.
struct PassagePanel: View {
    let session: PracticeSession
    let attemptID: Int
    let onStartSession: (PracticeSession) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("原文", systemImage: "book")
                    .foregroundStyle(.secondary)
                if let metadata = session.passage.metadata {
                    Link(destination: metadata.url) {
                        Label(
                            metadata.title?.simplifiedChinese ?? String(localized: "出处"),
                            systemImage: "link")
                    }
                }
                Spacer()
                #if os(macOS)
                Text("⌘V 从剪贴板载文")
                    .foregroundStyle(Color.secondary)
                #endif
                LoadPassageMenu(
                    currentPassageText: session.passage.text, onStartSession: onStartSession)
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
    PassagePanel(session: session, attemptID: 0) { session = $0 }
    .padding()
    .frame(width: 720)
}
#endif
