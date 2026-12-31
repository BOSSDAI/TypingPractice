import Foundation

enum HistoryPeriod: CaseIterable {
    case all, week, month, threeMonths, year

    /// Includes today. The longer periods follow calendar months and years, including leap days.
    func start(through now: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: now)
        let previous: Date?
        switch self {
        case .all: return nil
        case .week: return calendar.date(byAdding: .day, value: -6, to: today)
        case .month: return calendar.date(byAdding: .day, value: -29, to: today)
        case .threeMonths: previous = calendar.date(byAdding: .month, value: -3, to: today)
        case .year: previous = calendar.date(byAdding: .year, value: -1, to: today)
        }
        return previous.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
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
    var activeDays: Int { activity.activeDays }
    let activity: PracticeCalendar
    let intervals: [Interval]
    let groupsByMonth: Bool

    /// Fills gaps for the volume chart without inventing speed or accuracy on idle days.
    init(
        entries: [HistoryEntry], archived: [PracticeDay] = [], period: HistoryPeriod,
        now: Date, calendar: Calendar = .current
    ) {
        let start = period.start(through: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let lastDay = calendar.date(byAdding: .day, value: 1, to: today) ?? .distantFuture
        let range = (start ?? .distantPast)..<lastDay
        self.entries = entries.filter { range.contains($0.completedAt) }
        let days = archived.filter { range.contains($0.start) }
        let firstDetail = self.entries.lazy.map(\.completedAt).min() ?? today
        let firstArchive = days.lazy.map(\.start).min() ?? today
        let firstDay = start ?? calendar.startOfDay(for: min(firstDetail, firstArchive))
        groupsByMonth = (calendar.dateComponents([.day], from: firstDay, to: today).day ?? 0) > 45
        let unit: Calendar.Component = groupsByMonth ? .month : .day
        var total = HistoryTotals()
        var buckets: [Date: HistoryTotals] = [:]
        var activity: [Date: Int] = [:]

        func accumulate(on day: Date, stats: PracticeStatistics, attempts: Int, corrections: Int) {
            activity[day, default: 0] += stats.committedCharacterCount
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
        for entry in self.entries {
            let attempt = entry.attempt
            accumulate(
                on: calendar.startOfDay(for: entry.completedAt), stats: attempt.statistics,
                attempts: 1, corrections: attempt.correctedCount + attempt.editedBeforeCommitCount)
        }
        self.activity = PracticeCalendar(
            dailyCharacters: activity, from: firstDay, through: today, calendar: calendar)
        totals = total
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
