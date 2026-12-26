import Foundation

@main
enum StreakDaysTests {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let base = calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 12))!
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: base)! }
        var streak = StreakDays(stored: "")
        assert(streak.current(on: base) == 0)
        streak.toggle(day(-3))
        streak.toggle(day(-2))
        streak.toggle(day(-1))
        assert(streak.current(on: base) == 3)
        assert(streak.longest == 3)
        streak.toggle(base)
        assert(streak.current(on: base) == 4)
        assert(streak.longest == 4)
        assert(StreakDays(stored: streak.stored).count == 4)
        streak.toggle(base)
        assert(streak.current(on: base) == 3)
        assert(streak.current(on: day(1)) == 0)
        streak.toggle(day(2))
        assert(streak.current(on: day(2)) == 1)
        assert(streak.longest == 3)
        streak.toggle(day(3))
        assert(streak.current(on: day(3)) == 2)
        assert(streak.longest == 3)
        print("Streak checks passed.")
    }
}
