#if os(macOS)
import AppKit
import SwiftUI

struct TypingInputView: NSViewRepresentable {
    let session: PracticeSession

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        if let editor = scrollView.documentView as? NSTextView {
            editor.isRichText = false
            editor.textContainer?.lineFragmentPadding = 0
            editor.font = .preferredFont(forTextStyle: .title2)
            editor.delegate = context.coordinator
            editor.setAccessibilityLabel(String(localized: "跟打输入区"))
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let editor = scrollView.documentView as? NSTextView else { return }
        // SwiftUI refreshes must leave the IME's composition and selection intact.
        editor.isEditable = !session.isComplete
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let session: PracticeSession

        init(session: PracticeSession) {
            self.session = session
        }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView,
                  !editor.hasMarkedText() else { return }
            session.update(committedText: editor.string)
            updateCursor(in: editor)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView,
                  !editor.hasMarkedText(), editor.string == session.input else { return }
            updateCursor(in: editor)
        }

        private func updateCursor(in editor: NSTextView) {
            // AppKit selection offsets use UTF-16, while scoring uses Swift characters.
            let text = editor.string
            guard let selection = Range(editor.selectedRange(), in: text) else { return }
            session.moveCursor(to: text[..<selection.lowerBound].count)
        }
    }
}
#endif
