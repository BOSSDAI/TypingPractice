#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
struct StatisticsMenuTests {
    @Test("The menu reads the panel order and appends a newly enabled metric")
    func shareMetricOrder() throws {
        let suite = "StatisticsMenuTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("8,0", forKey: "practice.metricOrder")
        let menu = NSHostingMenu(rootView: StatisticsMenu().defaultAppStorage(defaults))

        menu.delegate?.menuNeedsUpdate?(menu)
        menu.update()

        #expect(menu.items.prefix(2).map(\.title) == ["错字数", "速度（字/分）"])
        #expect(menu.items.prefix(2).allSatisfy { $0.state == .on })
        #expect(menu.items.firstIndex(where: \.isSeparatorItem) == 2)
        let elapsed = try #require(menu.item(withTitle: "用时"))
        #expect(elapsed.state == .off)

        menu.performActionForItem(at: menu.index(of: elapsed))

        #expect(defaults.string(forKey: "practice.metricOrder") == "8,0,1")
    }
}
#endif
