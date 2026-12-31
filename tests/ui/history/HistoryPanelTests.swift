#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
struct HistoryPanelTests {
    @Test("Each saved visibility bit hides just one panel", arguments: HistoryPanel.allCases)
    func independentVisibility(panel: HistoryPanel) {
        let mask = panel.bit

        let hidden = HistoryPanel.allCases.filter { !$0.isVisible(in: mask) }

        #expect(hidden == [panel])
        #expect(panel.isVisible(in: 0))
    }

    @Test("The history toolbar and cards fit the narrowest practice window")
    func minimumWindow() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("清晨")
        workspace.session.updateCommittedText("清晨")
        workspace.selectSection(.history)
        let controller = NSHostingController(rootView: PracticeView(workspace: workspace))
        let minimum = WindowConfiguration.minimumSize

        let size = controller.sizeThatFits(in: minimum)

        #expect(size == minimum)
    }
}
#endif
