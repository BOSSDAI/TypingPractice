import SwiftUI

/// The menu bar and the practice panel observe the same saved order, including an empty list.
struct MetricPreferences: DynamicProperty {
    @AppStorage("practice.visibleMetrics") private var legacyVisibilityMask =
        PracticeMetric.defaultVisibilityMask
    @AppStorage("practice.metricOrder") private var savedSelection: MetricSelection?

    var selection: Binding<MetricSelection> {
        Binding(
            get: { savedSelection ?? MetricSelection(visibilityMask: legacyVisibilityMask) },
            set: { savedSelection = $0 })
    }
}

extension Binding where Value == MetricSelection {
    /// Read the latest selection when toggling a metric so other edits keep their order.
    func visibility(of metric: PracticeMetric) -> Binding<Bool> {
        Binding<Bool>(
            get: { wrappedValue.visible.contains(metric) },
            set: { wrappedValue.setVisible($0, for: metric) })
    }
}
