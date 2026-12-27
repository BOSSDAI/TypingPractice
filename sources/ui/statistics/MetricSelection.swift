/// The picker and statistics grid share one ordered list of visible metrics.
struct MetricSelection: RawRepresentable, Equatable {
    private(set) var visible: [PracticeMetric]

    var hidden: [PracticeMetric] {
        PracticeMetric.allCases.filter { !visible.contains($0) }
    }

    /// Restore the previous checkbox selection in its original display order.
    init(visibilityMask: Int = PracticeMetric.defaultVisibilityMask) {
        visible = PracticeMetric.allCases.filter { $0.isVisible(in: visibilityMask) }
    }

    /// An empty saved list means the user deliberately hid every metric.
    init(rawValue: String) {
        var seen = Set<PracticeMetric>()
        visible = rawValue.split(separator: ",").compactMap { value in
            guard let id = Int(value), let metric = PracticeMetric(rawValue: id),
                seen.insert(metric).inserted
            else {
                return nil
            }
            return metric
        }
    }

    var rawValue: String {
        visible.map { String($0.rawValue) }.joined(separator: ",")
    }

    /// Append newly enabled metrics without rearranging the existing grid.
    mutating func setVisible(_ enabled: Bool, for metric: PracticeMetric) {
        if !enabled {
            visible.removeAll { $0 == metric }
        } else if !visible.contains(metric) {
            visible.append(metric)
        }
    }

    /// Move a displayed metric to its final zero-based position in the grid.
    mutating func move(_ metric: PracticeMetric, to destination: Int) {
        guard let source = visible.firstIndex(of: metric),
            visible.indices.contains(destination), source != destination
        else {
            return
        }
        visible.remove(at: source)
        visible.insert(metric, at: destination)
    }
}
