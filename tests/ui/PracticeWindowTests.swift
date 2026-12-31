#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

/// Simulate key-window changes without stealing focus from another running test.
private final class FocusTestWindow: NSWindow {
    var simulatesKeyWindow = true
    override var isKeyWindow: Bool { simulatesKeyWindow }
}

@MainActor
struct PracticeWindowTests {
    @Test("Hiding the toolbar in full screen keeps the same distance to the first panel")
    func preserveTopInset() {
        // The window toolbar reserves 52 points. The workspace overlaps it by 20.
        let windowOrigin: CGFloat = 52 - 20
        let fullScreenOrigin: CGFloat = -20

        let windowInset = windowOrigin + AppTheme.topMargin(contentOriginY: windowOrigin)
        let fullScreenInset =
            fullScreenOrigin + AppTheme.topMargin(contentOriginY: fullScreenOrigin)

        #expect(windowInset == 72)
        #expect(fullScreenInset == windowInset)
    }

    @Test(
        "All passage sheets scale with the available window space within readable bounds",
        arguments: [
            (CGSize(width: 680, height: 600), CGSize(width: 510, height: 510)),
            (CGSize(width: 900, height: 800), CGSize(width: 675, height: 640)),
            (CGSize(width: 1_440, height: 900), CGSize(width: 1_080, height: 720)),
            (CGSize(width: 2_560, height: 1_440), CGSize(width: 1_080, height: 900)),
        ])
    func sizePassageSheets(windowSize: CGSize, expectedSize: CGSize) {
        func measure(_ sheet: some View) -> CGSize {
            let view = sheet.environment(\.practiceWindowSize, windowSize)
            return NSHostingController(rootView: view).sizeThatFits(in: windowSize)
        }

        let editor = measure(PassageEditorSheet { _ in })
        let online = measure(OnlinePassageSheet(currentPassageText: "") { _ in })
        let builtIn = measure(BuiltInPassageSheet { _ in })
        let session = PracticeSession(passageText: "练习")
        session.updateCommittedText("练西")
        let review = measure(
            MistakeReviewSheet(draft: MistakeReviewDraft(session: session)) { _ in })

        #expect(editor == expectedSize)
        #expect(online == expectedSize)
        #expect(builtIn == expectedSize)
        #expect(review == expectedSize)
    }

    @Test(
        "Passage dialogs leave window controls active and suspend practice input",
        arguments: [PassageDialog.editor, .online, .builtIn, .mistakeReview])
    func keepWindowControlsAvailable(_ dialog: PassageDialog) throws {
        let session = PracticeSession(passageText: "练习")
        let presenter = PracticeWorkspace.forTesting()
        presenter.loadPassage("练习")
        presenter.session.updateCommittedText("练西")
        func workspace(showing selection: PassageDialog?) -> some View {
            presenter.passageDialog = selection
            return TypingInputView(session: session) { _ in }
                .modifier(PassageDialogPresenter(workspace: presenter))
        }
        let controller = NSHostingController(rootView: workspace(showing: nil))
        let window = NSWindow(contentViewController: controller)
        window.setContentSize(WindowConfiguration.defaultSize)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)

        controller.rootView = workspace(showing: dialog)
        controller.view.layoutSubtreeIfNeeded()

        #expect(window.attachedSheet == nil)
        #expect(window.standardWindowButton(.closeButton)?.isEnabled == true)
        #expect(window.standardWindowButton(.zoomButton)?.isEnabled == true)
        #expect(!editor.isEditable)
        #expect(!editor.acceptsFirstResponder)
        #expect(window.firstResponder !== editor)

        controller.rootView = workspace(showing: nil)
        controller.view.layoutSubtreeIfNeeded()

        #expect(editor.isEditable)
        #expect(window.firstResponder === editor)
    }

    @Test("Escape closes mistake review without changing the completed attempt")
    func dismissMistakeReview() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("练习")
        let session = workspace.session
        session.updateCommittedText("练西")
        workspace.passageDialog = .mistakeReview
        let view = Color.clear.modifier(PassageDialogPresenter(workspace: workspace))
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.setContentSize(WindowConfiguration.defaultSize)
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        try pressShortcut("\u{1B}", keyCode: 53, modifiers: [], in: window)

        #expect(workspace.passageDialog == nil)
        #expect(workspace.session === session)
        #expect(session.isCompleted)
        #expect(session.committedText == "练西")
        #expect(workspace.review != nil)
        #expect(workspace.mistakeBook.draft.entries.isEmpty)
    }

    @Test("Return saves the real completed attempt from the review keyboard shortcut")
    func confirmMistakeReview() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("山水")
        workspace.session.updateCommittedText("山")
        workspace.session.updateCommittedText("山谁")
        workspace.passageDialog = .mistakeReview
        let view = Color.clear.modifier(PassageDialogPresenter(workspace: workspace))
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.setContentSize(WindowConfiguration.defaultSize)
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        try pressShortcut("\r", keyCode: 36, modifiers: [], in: window)

        #expect(workspace.passageDialog == nil)
        #expect(workspace.review == nil)
        #expect(workspace.mistakeBook.draft.entries.map(\.text) == ["水"])
        #expect(workspace.mistakeBook.draft.entries.first?.errors == 1)
    }

    @Test("The input border follows the active window and the actual text responder")
    func trackInputFocus() async throws {
        var isFocused = false
        let focus = Binding(get: { isFocused }, set: { isFocused = $0 })
        let view = TypingInputView(
            session: PracticeSession(passageText: "练习"), isFocused: focus, onLoad: { _ in })
        let window = FocusTestWindow(contentViewController: NSHostingController(rootView: view))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)

        // Let the editor report focus after AppKit finishes each transition.
        func checkFocus(_ expected: Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            #expect(isFocused == expected, sourceLocation: sourceLocation)
        }

        await checkFocus(true)
        window.simulatesKeyWindow = false
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        await checkFocus(false)
        window.simulatesKeyWindow = true
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        await checkFocus(true)

        window.makeFirstResponder(nil)
        await checkFocus(false)
        window.makeFirstResponder(editor)
        await checkFocus(true)
    }

    @Test("Adjusting the practice font preserves the editor, input and selection")
    func resizePracticeText() throws {
        let session = PracticeSession(passageText: "练习字号")
        func input(sizeStep: Int) -> some View {
            TypingInputView(session: session) { _ in }
                .environment(\.practiceFont, AppTheme.practiceFont(sizeStep: sizeStep))
        }
        let controller = NSHostingController(rootView: input(sizeStep: 0))
        let window = NSWindow(contentViewController: controller)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)
        let originalFont = try #require(editor.font)
        editor.insertText("练习", replacementRange: NSRange(location: NSNotFound, length: 0))
        let selection = NSRange(location: 1, length: 0)
        editor.setSelectedRange(selection)

        controller.rootView = input(sizeStep: 1)
        controller.view.layoutSubtreeIfNeeded()

        #expect(editor.font?.pointSize == originalFont.pointSize + 2)
        #expect(window.firstResponder === editor)
        #expect(editor.selectedRange() == selection)
        #expect(editor.string == "练习")
        #expect(session.committedText == "练习")
    }

    @Test("Returning from the mistake book restores the same editor and paused attempt")
    func returnFromMistakeBook() throws {
        let controller = NSHostingController(rootView: PracticeView(workspace: .forTesting()))
        let window = NSWindow(contentViewController: controller)
        window.setContentSize(WindowConfiguration.defaultSize)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)
        let session = try #require(editor.session)
        editor.insertText("练习", replacementRange: NSRange(location: NSNotFound, length: 0))
        let selection = NSRange(location: 1, length: 0)
        editor.setSelectedRange(selection)
        try #require(session.isRunning)

        try pressShortcut("2", keyCode: 19, in: window)

        #expect(session.isPaused)
        #expect(!editor.acceptsFirstResponder)
        #expect(window.firstResponder !== editor)

        try pressShortcut("1", keyCode: 18, in: window)

        #expect(window.firstResponder === editor)
        #expect(session.isPaused)
        #expect(editor.string == "练习")
        #expect(editor.selectedRange() == selection)
        #expect(session.committedText == "练习")
    }

    @Test("Collapsing the sidebar widens the editor without taking keyboard focus")
    func collapseSidebar() async throws {
        let controller = NSHostingController(rootView: PracticeView(workspace: .forTesting()))
        let window = NSWindow(contentViewController: controller)
        window.setContentSize(WindowConfiguration.minimumSize)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        controller.view.layoutSubtreeIfNeeded()
        let editor = try #require(window.firstResponder as? TypingTextView)
        let input = try #require(editor.enclosingScrollView)
        let originalWidth = input.bounds.width
        let windowWidth = WindowConfiguration.minimumSize.width
        let widthGain =
            PracticeSidebar.width(isExpanded: true, windowWidth: windowWidth)
            - PracticeSidebar.width(isExpanded: false, windowWidth: windowWidth)

        func waitForWidth(_ width: CGFloat) async throws {
            let deadline = ContinuousClock.now + .seconds(2)
            while input.bounds.width != width && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(16))
            }
            #expect(input.bounds.width == width)
        }

        try pressShortcut("s", keyCode: 1, modifiers: [.command, .control], in: window)

        try await waitForWidth(originalWidth + widthGain)
        #expect(input.bounds.width > originalWidth)
        #expect(window.firstResponder === editor)

        try pressShortcut("s", keyCode: 1, modifiers: [.command, .control], in: window)

        try await waitForWidth(originalWidth)
        #expect(window.firstResponder === editor)
    }

    private func pressShortcut(
        _ key: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = .command,
        in window: NSWindow
    ) throws {
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: false, keyCode: keyCode))
        try #require(window.performKeyEquivalent(with: event))
        window.contentView?.layoutSubtreeIfNeeded()
    }

    @Test("The smallest window keeps the entire editor visible", arguments: [false, true])
    func fitSmallWindow(showAllMetrics: Bool) throws {
        let suite = "PracticeWindowTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let mask = showAllMetrics ? ~0 : PracticeMetric.defaultVisibilityMask
        defaults.set(mask, forKey: "practice.visibleMetrics")
        let view = PracticeView(workspace: .forTesting()).defaultAppStorage(defaults)
        let controller = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: controller)
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        let minimumSize = controller.sizeThatFits(in: .zero)
        window.setContentSize(minimumSize)
        controller.view.layoutSubtreeIfNeeded()

        #expect(minimumSize == WindowConfiguration.minimumSize)
        #expect(window.contentLayoutRect.size == minimumSize)
        let editor = try #require(window.firstResponder as? TypingTextView)
        let input = try #require(editor.enclosingScrollView)
        let inputFrame = input.convert(input.bounds, to: nil)
        #expect(window.contentLayoutRect.contains(inputFrame))
        #expect(inputFrame.height >= 64)
    }
}
#endif
