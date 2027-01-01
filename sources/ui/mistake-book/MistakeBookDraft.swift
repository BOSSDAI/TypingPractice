import Foundation

/// Keeps the selection independent of search results and sort order for this window.
struct MistakeBookDraft {
    enum Scope: String, CaseIterable {
        case all = "全部"
        case characters = "单字"
        case phrases = "词"
        case selected = "已选"
    }

    enum Column: String, CaseIterable {
        case text = "字词"
        case accuracy = "正确率"
        case attempts = "练习次数"
        case errors = "错误次数"
        case lastPractice = "最近练习"
        case added = "加入时间"
    }

    /// Both bounds are inclusive. A cleared minimum is zero and a missing maximum is unbounded.
    struct FilterRange: Equatable {
        var minimum = 0
        var maximum: Int?

        var isActive: Bool { minimum > 0 || maximum != nil }

        func contains(_ value: Int) -> Bool {
            value >= minimum && value <= (maximum ?? Int.max)
        }

        /// Compare ratios directly to avoid rounding fractional scores at the endpoints.
        func containsAccuracy(_ ratio: Double?) -> Bool {
            guard isActive else { return true }
            guard let ratio else { return false }
            return ratio >= Double(minimum) / 100 && ratio <= Double(maximum ?? 100) / 100
        }

        /// Convert inclusive day counts to local midnights once per search, including DST changes.
        func dates(through today: Date, calendar: Calendar) -> Range<Date>? {
            guard isActive else { return nil }
            // The numeric fields accept Int.max, beyond the range of calendar arithmetic.
            let availableDays =
                calendar.dateComponents([.day], from: .distantPast, to: today).day ?? 0
            func midnight(daysAgo: Int) -> Date {
                guard daysAgo <= availableDays,
                    let date = calendar.date(byAdding: .day, value: -daysAgo, to: today)
                else { return .distantPast }
                return calendar.startOfDay(for: date)
            }

            let start = maximum.map { midnight(daysAgo: $0) } ?? .distantPast
            let end = midnight(daysAgo: minimum - 1)
            return start..<max(start, end)
        }
    }

    struct Filter: Equatable {
        var accuracy = FilterRange()
        var attempts = FilterRange()
        var errors = FilterRange()
        var inactiveDays = FilterRange()
        var daysSinceAdded = FilterRange()

        /// Prepare the date bounds before visiting any records.
        func makePredicate(today: Date, calendar: Calendar) -> (MistakeBookEntry) -> Bool {
            let additionDates = daysSinceAdded.dates(through: today, calendar: calendar)
            let practiceDates = inactiveDays.dates(through: today, calendar: calendar)
            return { entry in
                guard attempts.contains(entry.attempts), errors.contains(entry.errors),
                    accuracy.containsAccuracy(entry.accuracy),
                    additionDates?.contains(entry.added) ?? true
                else { return false }

                // A never-practiced term has no finite upper bound on its wait.
                guard let date = entry.lastPractice else { return inactiveDays.maximum == nil }
                return practiceDates?.contains(date) ?? true
            }
        }
    }

    // Leave removed records in place so undo preserves the relative order of equal sort keys.
    private var records: [MistakeBookEntry]
    private var removed: Set<String> = []
    var entries: [MistakeBookEntry] { records.filter { !removed.contains($0.id) } }
    private(set) var selected: Set<String> = []
    private var deletionHistory: [Set<String>] = []
    private var anchor: String?
    var query = ""
    var scope = Scope.all
    var filter = Filter()
    private(set) var column = Column.added
    private(set) var ascending = false

    init(entries: [MistakeBookEntry]) {
        records = entries
    }

    /// Merge authoritative rows without discarding filters, selection or removed rows used by undo.
    @discardableResult
    mutating func refreshScores(from rows: [MistakeBookEntry]) -> [String: MistakeBookEntry] {
        guard !rows.isEmpty else { return [:] }
        var changes = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        for index in records.indices {
            let old = records[index]
            if let entry = changes[old.id] {
                records[index] = entry
                changes[old.id] = old
            }
        }
        return changes
    }

    var canUndo: Bool { !deletionHistory.isEmpty }
    var hasFilters: Bool { filter != Filter() }
    var isRestricted: Bool { hasFilters || scope != .all || !query.isEmpty }
    var selectedTerms: [String] {
        entries.filter { selected.contains($0.id) }.sorted(by: precedes).map(\.text)
    }

    /// Returns matching terms in display order. Missing scores and dates always sort last.
    func results(today: Date = .now, calendar: Calendar = .current) -> [MistakeBookEntry] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = filter.makePredicate(today: today, calendar: calendar)
        return records.filter { entry in
            guard !removed.contains(entry.id), search.isEmpty || entry.text.contains(search),
                matches(entry)
            else { return false }
            switch scope {
            case .all: return true
            case .characters: return entry.text.count == 1
            case .phrases: return entry.text.count > 1
            case .selected: return selected.contains(entry.id)
            }
        }.sorted(by: precedes)
    }

    private func precedes(_ lhs: MistakeBookEntry, _ rhs: MistakeBookEntry) -> Bool {
        func compare<T: Comparable>(_ a: T?, _ b: T?) -> Bool {
            guard let a else { return false }
            guard let b else { return true }
            return ascending ? a < b : a > b
        }
        switch column {
        case .text: return compare(lhs.text, rhs.text)
        case .accuracy: return compare(lhs.accuracy, rhs.accuracy)
        case .attempts: return compare(lhs.attempts, rhs.attempts)
        case .errors: return compare(lhs.errors, rhs.errors)
        case .lastPractice: return compare(lhs.lastPractice, rhs.lastPractice)
        case .added: return compare(lhs.added, rhs.added)
        }
    }

    /// Reverses the active column or applies the most useful initial direction.
    mutating func sort(by newColumn: Column) {
        ascending = newColumn == column ? !ascending : [.text, .accuracy].contains(newColumn)
        column = newColumn
    }

    /// Opens the complete selection even if some of its terms were picked under another search.
    mutating func show(_ scope: Scope) {
        self.scope = scope
        if scope == .selected {
            query = ""
            filter = Filter()
        }
        anchor = nil
    }

    /// Shift extends the most recent click across the current result order.
    mutating func toggle(_ id: String, extending: Bool = false, in rows: [MistakeBookEntry]) {
        if extending, let anchor, let start = rows.firstIndex(where: { $0.id == anchor }),
            let end = rows.firstIndex(where: { $0.id == id })
        {
            selected.formUnion(rows[min(start, end)...max(start, end)].map(\.id))
        } else {
            if !selected.insert(id).inserted { selected.remove(id) }
            anchor = id
        }
    }

    /// Updates all matching terms, including those scrolled out of view.
    mutating func select(_ rows: [MistakeBookEntry], included: Bool) {
        let ids = rows.map(\.id)
        if included { selected.formUnion(ids) } else { selected.subtract(ids) }
        anchor = nil
    }

    /// Accepts only Han terms and keeps the first occurrence in each batch.
    func newTerms(in input: String) -> [String] {
        var known = Set(entries.map(\.id))
        return input.precomposedStringWithCanonicalMapping
            .split { $0.isWhitespace || $0.isPunctuation }
            .map(String.init)
            .filter { $0.allSatisfy(\.isPracticeIdeograph) && known.insert($0).inserted }
    }

    /// Re-adding a removed term recovers its scores and gives it a fresh addition date.
    mutating func add(_ input: String, now: Date = .now) {
        insert(newTerms(in: input), now: now)
    }

    /// Return whether the accepted terms changed the set of words in the search index.
    mutating func addReviewedTerms(_ terms: [String], now: Date) -> Bool {
        var known = Set(entries.map(\.id))
        let additions = terms.filter { known.insert($0).inserted }
        guard !additions.isEmpty else { return false }
        insert(additions, now: now)
        return true
    }

    private mutating func insert(_ terms: [String], now: Date) {
        guard !terms.isEmpty else { return }
        let ids = Set(terms)
        let previous = Dictionary(
            uniqueKeysWithValues: records.filter { ids.contains($0.id) }.map { ($0.id, $0) })
        let additions = terms.map { text in
            var entry =
                previous[text]
                ?? MistakeBookEntry(
                    text: text, added: now, correct: 0, errors: 0, lastPractice: nil)
            entry.added = now
            return entry
        }
        records.removeAll { ids.contains($0.id) }
        records.insert(contentsOf: additions, at: 0)
        removed.subtract(ids)
        deletionHistory = deletionHistory.map { $0.subtracting(ids) }.filter { !$0.isEmpty }
        show(.all)
        query = ""
        filter = Filter()
        column = .added
        ascending = false
    }

    /// Removes the confirmed terms together so a single undo restores the entire batch.
    mutating func remove(_ ids: Set<String>) {
        let deleted = ids.intersection(entries.map(\.id))
        guard !deleted.isEmpty else { return }
        deletionHistory.append(deleted)
        removed.formUnion(deleted)
        selected.subtract(deleted)
        anchor = nil
    }

    /// Restores the most recent batch in its original order and reselects those terms.
    mutating func undoRemoval() {
        guard let ids = deletionHistory.popLast() else { return }
        removed.subtract(ids)
        selected.formUnion(ids)
    }
}
