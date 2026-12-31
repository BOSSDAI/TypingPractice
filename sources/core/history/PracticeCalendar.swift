import Foundation

/// A rolling calendar year, with Monday at the top of each weekly column.
struct PracticeCalendar {
    struct Day: Identifiable {
        let date: Date
        let characters: Int
        let column: Int
        let row: Int
        var id: Date { date }
    }

    struct Month: Identifiable {
        let number: Int
        let column: Int
        var id: Int { column }
    }

    let days: [Day]
    let months: [Month]
    let columnCount: Int
    let activeDays: Int

    /// Maps a grid coordinate to its day, ignoring empty cells at either end of the year.
    func day(column: Int, row: Int) -> Day? {
        guard (0..<columnCount).contains(column), (0..<7).contains(row),
            let first = days.first
        else { return nil }
        let index = column * 7 + row - first.row
        return days.indices.contains(index) ? days[index] : nil
    }

    init(dailyCharacters: [Date: Int], through now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let lastYear = calendar.date(byAdding: .year, value: -1, to: today) ?? today
        var date = calendar.date(byAdding: .day, value: 1, to: lastYear) ?? today
        // Calendar weekday numbers start at 1 for Sunday.
        let offset = (calendar.component(.weekday, from: date) + 5) % 7
        var days: [Day] = []
        var months: [Month] = []
        while date <= today {
            let position = offset + days.count
            let column = position / 7
            if calendar.component(.day, from: date) == 1 {
                months.append(Month(number: calendar.component(.month, from: date), column: column))
            }
            days.append(
                Day(
                    date: date, characters: dailyCharacters[date, default: 0],
                    column: column, row: position % 7))
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
        }
        self.days = days
        self.months = months
        columnCount = (days.last?.column ?? 0) + 1
        activeDays = days.count { $0.characters > 0 }
    }
}
