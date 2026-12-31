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

    func includes(disabled: Bool) -> Bool {
        self == .all || disabled == (self == .disabled)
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

    mutating func add(_ stats: PracticeStatistics, attempts: Int, corrections: Int) {
        self.attempts += attempts
        elapsed += stats.elapsedTime
        keys += stats.totalKeystrokeCount
        effectiveKeys += stats.effectiveKeystrokeCount
        backspaces += stats.backspaceCount
        characters += stats.committedCharacterCount
        correct += stats.correctCharacterCount
        self.corrections += corrections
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
    let activity: PracticeCalendar
    let intervals: [Interval]
    let groupsByMonth: Bool

    /// Fills gaps for the volume chart without inventing speed or accuracy on idle days.
    init(
        entries: [HistoryEntry], archived: [PracticeDay] = [], period: HistoryPeriod,
        mode: BackspaceMode,
        now: Date, calendar: Calendar = .current
    ) {
        let start = period.start(through: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let matching = entries.filter { mode.includes(disabled: $0.attempt.isBackspaceDisabled) }
        let days = archived.filter { mode.includes(disabled: $0.isBackspaceDisabled) }
        self.entries = matching.filter { $0.completedAt >= (start ?? .distantPast) }
        let firstDetail = matching.map(\.completedAt).min() ?? now
        let firstArchive = days.map(\.start).min() ?? now
        let firstDay = start ?? calendar.startOfDay(for: min(firstDetail, firstArchive))
        groupsByMonth = (calendar.dateComponents([.day], from: firstDay, to: today).day ?? 0) > 45
        let unit: Calendar.Component = groupsByMonth ? .month : .day
        var total = HistoryTotals()
        var buckets: [Date: HistoryTotals] = [:]
        var activity: [Date: Int] = [:]

        func accumulate(on day: Date, stats: PracticeStatistics, attempts: Int, corrections: Int) {
            // The activity calendar always covers a year, independent of the trend period.
            activity[day, default: 0] += stats.committedCharacterCount
            guard day >= firstDay else { return }
            total.add(stats, attempts: attempts, corrections: corrections)
            let date = calendar.dateInterval(of: unit, for: day)?.start ?? day
            buckets[date, default: HistoryTotals()].add(
                stats, attempts: attempts, corrections: corrections)
        }

        for day in days {
            accumulate(
                on: day.start, stats: day.statistics, attempts: day.attempts,
                corrections: day.corrections)
        }
        for entry in matching {
            let attempt = entry.attempt
            accumulate(
                on: calendar.startOfDay(for: entry.completedAt), stats: attempt.statistics,
                attempts: 1, corrections: attempt.correctedCount + attempt.editedBeforeCommitCount)
        }
        self.activity = PracticeCalendar(dailyCharacters: activity, through: now, calendar: calendar)
        totals = total
        activeDays = activity.keys.count { $0 >= firstDay }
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
