import Foundation
import Testing

@testable import TypingPractice

struct PracticeCalendarTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    @Test("A rolling year includes leap day, skips future cells, and respects local midnights")
    func leapYear() throws {
        let now = try #require(
            calendar.date(from: DateComponents(year: 2025, month: 2, day: 28, hour: 15)))
        let today = calendar.startOfDay(for: now)
        let leapDay = try #require(
            calendar.date(from: DateComponents(year: 2024, month: 2, day: 29)))
        let expired = try #require(calendar.date(byAdding: .day, value: -1, to: leapDay))
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))

        let activity = PracticeCalendar(
            dailyCharacters: [expired: 900, leapDay: 100, today: 500, tomorrow: 1000],
            from: try #require(HistoryPeriod.year.start(through: now, calendar: calendar)),
            through: now, calendar: calendar)

        #expect(activity.days.count == 366)
        #expect(activity.days.first?.date == leapDay)
        #expect(activity.days.first?.characters == 100)
        #expect(activity.days.last?.date == today)
        #expect(activity.days.last?.characters == 500)
        #expect(activity.activeDays == 2)
        #expect(activity.days.allSatisfy { calendar.startOfDay(for: $0.date) == $0.date })
        #expect(activity.months.map(\.number) == [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 1, 2])
    }

    @Test("Sunday and Monday occupy different columns even in a 54-column leap year")
    func weekBoundary() throws {
        let end = try #require(calendar.date(from: DateComponents(year: 2024, month: 12, day: 30)))

        let activity = PracticeCalendar(
            dailyCharacters: [:],
            from: try #require(HistoryPeriod.year.start(through: end, calendar: calendar)),
            through: end, calendar: calendar)

        #expect(activity.columnCount == 54)
        #expect(activity.days.first?.row == 6)
        #expect(activity.days.first?.column == 0)
        #expect(activity.days[1].row == 0)
        #expect(activity.days[1].column == 1)
        #expect(activity.days.last?.row == 0)
        #expect(activity.days.last?.column == 53)
        #expect(activity.activeDays == 0)
        #expect(activity.day(column: 0, row: 5) == nil)
        #expect(activity.day(column: 0, row: 6)?.date == activity.days.first?.date)
        #expect(activity.day(column: 1, row: 0)?.date == activity.days[1].date)
        #expect(activity.day(column: 53, row: 0)?.date == end)
        #expect(activity.day(column: 53, row: 1) == nil)
        #expect(activity.day(column: 1, row: -1) == nil)
    }
}
