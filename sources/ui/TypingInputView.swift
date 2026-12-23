#if os(macOS)
import AppKit
import SwiftUI

/// Bridges AppKit editing events to the session while the editor owns IME composition.
struct TypingInputView: NSViewRepresentable {
    /// The window's practice session, shared with the reference view.
    let session: PracticeSession

    /// Creates the plain-text editor with its leading edge aligned to the passage.
    ///
    /// - Parameter context: The SwiftUI context supplying the editor delegate.
    /// - Returns: A scroll view containing the configured text editor.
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

    /// Locks the editor on completion without replacing its text or selection.
    ///
    /// - Parameters:
    ///   - scrollView: The container returned by `makeNSView(context:)`.
    ///   - context: The current SwiftUI update context.
    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let editor = scrollView.documentView as? NSTextView else { return }
        // SwiftUI refreshes must leave the IME's composition and selection intact.
        editor.isEditable = !session.isComplete
    }

    /// - Returns: The delegate that forwards committed edits to this session.
    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    /// Keeps the score in sync with AppKit editing events.
    final class Coordinator: NSObject, NSTextViewDelegate {
        /// The session associated with this editor for its lifetime.
        let session: PracticeSession

        /// - Parameter session: The destination for edits.
        init(session: PracticeSession) {
            self.session = session
        }

        /// Rescores the text once the input method confirms it.
        ///
        /// - Parameter notification: An edit notification whose object is the text view.
        func textDidChange(_ notification: Notification) {
            // Marked text can change as the typist selects candidates. Wait for confirmation.
            guard let editor = notification.object as? NSTextView,
                  !editor.hasMarkedText() else { return }
            session.update(committedText: editor.string)
        }
    }
}
#endif
