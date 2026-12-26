import Foundation

/// Local calendar check-ins, not measured app usage or verified abstinence.
struct StreakDays {
    private var days: Set<String>
    var stored: String { days.sorted().joined(separator: ",") }
    var count: Int { days.count }

    init(stored: String) {
        days = Set(stored.split(separator: ",").map(String.init).filter { $0.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil })
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    private static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    func contains(_ date: Date) -> Bool { days.contains(Self.key(date)) }

    mutating func toggle(_ date: Date) {
        let key = Self.key(date)
        if days.contains(key) { days.remove(key) } else { days.insert(key) }
    }

    func current(on today: Date) -> Int {
        var cursor = today
        if !contains(cursor) {
            guard let yesterday = Self.calendar.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = yesterday
        }
        var result = 0
        while contains(cursor) {
            result += 1
            guard let previous = Self.calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return result
    }

    var longest: Int {
        var best = 0
        var run = 0
        var previous: Date?
        for key in days.sorted() {
            guard let day = Self.date(key) else { continue }
            if let previous, Self.calendar.dateComponents([.day], from: previous, to: day).day == 1 {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }
}
