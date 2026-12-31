import Foundation

enum HistoryPeriod: Int, CaseIterable {
    case week = 7
    case month = 30
    case all = 0

    /// Includes today. Calendar arithmetic keeps local midnight stable across DST changes.
    func start(through now: Date, calendar: Calendar = .current) -> Date? {
        guard self != .all else { return nil }
        return calendar.date(byAdding: .day, value: 1 - rawValue, to: calendar.startOfDay(for: now))
    }
}

enum BackspaceMode: CaseIterable {
    case all, allowed, disabled

    func includes(_ entry: HistoryEntry) -> Bool {
        self == .all || entry.attempt.isBackspaceDisabled == (self == .disabled)
    }
}

/// Aggregates raw counts before calculating rates, giving long exercises their proper weight.
struct HistoryTotals {
    private(set) var attempts = 0
    private var elapsed: Duration = .zero
    private var keys = 0
    private var effectiveKeys = 0
    private var backspaces = 0
    private var characters = 0
    private var correct = 0
    private var corrections = 0

    var statistics: PracticeStatistics {
        PracticeStatistics(
            elapsedTime: elapsed, totalKeystrokeCount: keys, effectiveKeystrokeCount: effectiveKeys,
            backspaceCount: backspaces, committedCharacterCount: characters,
            correctCharacterCount: correct)
    }

    var firstTryAccuracy: Double? {
        guard characters > 0 else { return nil }
        return Double(correct - corrections) / Double(characters)
    }

    mutating func add(_ attempt: PracticeAttempt) {
        let stats = attempt.statistics
        attempts += 1
        elapsed += stats.elapsedTime
        keys += stats.totalKeystrokeCount
        effectiveKeys += stats.effectiveKeystrokeCount
        backspaces += stats.backspaceCount
        characters += stats.committedCharacterCount
        correct += stats.correctCharacterCount
        corrections += attempt.correctedCount + attempt.editedBeforeCommitCount
    }
}

struct HistorySummary {
    struct Interval: Identifiable {
        let start: Date
        let totals: HistoryTotals
        var id: Date { start }
    }

    let entries: [HistoryEntry]
    let totals: HistoryTotals
    let activeDays: Int
    let intervals: [Interval]
    let groupsByMonth: Bool

    /// Fills gaps for the volume chart without inventing speed or accuracy on idle days.
    init(
        entries: [HistoryEntry], period: HistoryPeriod, mode: BackspaceMode,
        now: Date, calendar: Calendar = .current
    ) {
        let start = period.start(through: now, calendar: calendar)
        self.entries = entries.filter {
            $0.completedAt >= (start ?? .distantPast) && mode.includes($0)
        }
        let today = calendar.startOfDay(for: now)
        let earliest = self.entries.map(\.completedAt).min() ?? now
        let firstDay = start ?? calendar.startOfDay(for: earliest)
        groupsByMonth = (calendar.dateComponents([.day], from: firstDay, to: today).day ?? 0) > 45
        let unit: Calendar.Component = groupsByMonth ? .month : .day
        var total = HistoryTotals()
        var buckets: [Date: HistoryTotals] = [:]
        var days: Set<Date> = []
        for entry in self.entries {
            days.insert(calendar.startOfDay(for: entry.completedAt))
            total.add(entry.attempt)
            let date =
                calendar.dateInterval(of: unit, for: entry.completedAt)?.start ?? entry.completedAt
            buckets[date, default: HistoryTotals()].add(entry.attempt)
        }
        totals = total
        activeDays = days.count
        var points: [Interval] = []
        var date = calendar.dateInterval(of: unit, for: firstDay)?.start ?? firstDay
        while date <= today {
            points.append(Interval(start: date, totals: buckets[date] ?? HistoryTotals()))
            guard let next = calendar.date(byAdding: unit, value: 1, to: date) else { break }
            date = next
        }
        intervals = points
    }
}
