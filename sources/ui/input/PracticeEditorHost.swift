#if os(macOS)
import AppKit
import SwiftUI

/// Keep one first responder, undo stack and input context across both presentations.
final class PracticeEditorHost: NSView {
    let input = TypingTextView.scrollableTextView()
    private var pairs: NSScrollView?

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(input)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        input.frame = bounds
        pairs?.frame = bounds
        (pairs?.documentView as? PairedLinesView)?.refresh()
    }

    func displayPairs(_ enabled: Bool, hint: Binding<Bool>) {
        guard let editor = input.documentView as? TypingTextView else { return }
        if enabled && pairs == nil {
            let scroll = NSScrollView(frame: bounds)
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            let document = PairedLinesView(editor: editor, hint: hint)
            editor.pairedView = document
            scroll.documentView = document
            addSubview(scroll)
            pairs = scroll
            input.alphaValue = 0
        } else if !enabled, let pairs {
            editor.pairedView = nil
            pairs.removeFromSuperview()
            self.pairs = nil
            input.alphaValue = 1
            editor.scrollRangeToVisible(editor.selectedRange())
        }
        editor.pairedView?.refresh()
    }
}
#endif
