#if os(macOS)
import SwiftUI

/// Mirror the picker's visible and hidden sections in the native menu.
struct StatisticsMenu: View {
    private var preferences = MetricPreferences()

    var body: some View {
        let selection = preferences.selection.wrappedValue
        toggles(for: selection.visible)
        if !selection.visible.isEmpty && !selection.hidden.isEmpty {
            Divider()
        }
        toggles(for: selection.hidden)
    }

    private func toggles(for metrics: [PracticeMetric]) -> some View {
        ForEach(metrics, id: \.self) { metric in
            Toggle(metric.title, isOn: preferences.selection.visibility(of: metric))
        }
    }
}
#endif
