#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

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

    @Test("The smallest window keeps the entire editor visible", arguments: [false, true])
    func fitSmallWindow(showAllMetrics: Bool) throws {
        let suite = "PracticeWindowTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let mask = showAllMetrics ? ~0 : PracticeMetric.defaultVisibilityMask
        defaults.set(mask, forKey: "practice.visibleMetrics")
        let view = PracticeView().defaultAppStorage(defaults)
        let controller = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: controller)
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        let minimumSize = controller.sizeThatFits(in: .zero)
        window.setContentSize(minimumSize)
        controller.view.layoutSubtreeIfNeeded()

        #expect(minimumSize == WindowConfiguration.minimumSize)
        #expect(window.contentLayoutRect.size == minimumSize)
        let editor = try #require(window.firstResponder as? PracticeEditor)
        let input = try #require(editor.enclosingScrollView)
        let inputFrame = input.convert(input.bounds, to: nil)
        #expect(window.contentLayoutRect.contains(inputFrame))
        #expect(inputFrame.height >= 64)
    }
}
#endif
