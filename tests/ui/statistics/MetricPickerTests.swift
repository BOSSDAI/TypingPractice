#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
struct MetricPickerTests {
    @Test(
        "Dragging beyond either end keeps the row and the gap in the visible section",
        arguments: [
            (CGFloat(-100), "1,0,2", 0, 1), (CGFloat(100), "0,2,1", 2, -1),
            (CGFloat(1), "0,1,2", 1, 0),
        ])
    func dragMetric(translation: CGFloat, expectedOrder: String, destination: Int, shift: Int) {
        var selection = MetricSelection(rawValue: "0,1,2")
        let hidden = selection.hidden
        let drag = MetricRowDrag(
            source: 1, translation: translation, last: selection.visible.count - 1)

        selection.move(.elapsedTime, to: drag.destination)

        #expect(drag.destination == destination)
        #expect(selection.rawValue == expectedOrder)
        #expect(selection.hidden == hidden)
        #expect(abs(drag.offset(for: drag.source)) <= MetricRowDrag.rowHeight)
        if destination != drag.source {
            #expect(drag.offset(for: destination) == CGFloat(shift) * MetricRowDrag.rowHeight)
        }
    }

    @Test("Turning a displayed metric off and on appends it to the visible list")
    func toggleMetric() throws {
        var selection = MetricSelection(rawValue: "0,1,2")
        let original = selection.visible
        let binding = Binding(get: { selection }, set: { selection = $0 })
        let controller = NSHostingController(rootView: MetricPicker(selection: binding))
        let window = NSWindow(contentViewController: controller)
        window.setContentSize(controller.view.fittingSize)
        defer { window.orderOut(nil) }
        controller.view.layoutSubtreeIfNeeded()
        let switches = findSwitches(in: controller.view)
        let toggle = try #require(switches.first { $0.state == .on })

        toggle.performClick(nil)

        let hiddenMetric = try #require(original.first { selection.hidden.contains($0) })
        let remaining = original.filter { $0 != hiddenMetric }
        #expect(selection.visible == remaining)

        toggle.performClick(nil)

        #expect(selection.visible == remaining + [hiddenMetric])
    }

    private func findSwitches(in view: NSView) -> [NSSwitch] {
        if let toggle = view as? NSSwitch { return [toggle] }
        return view.subviews.flatMap { findSwitches(in: $0) }
    }
}
#endif
