import Foundation

/// Override minutes borrowed from tomorrow. Minutes borrowed today come off
/// tomorrow's daily limit. Only today's and yesterday's totals are kept (on-device).
enum Borrowing {
    private static let key = "borrow.minutesByDay"

    /// Minutes borrowed today (they come off tomorrow's limit).
    static var borrowedToday: Int { stored[dayKey(for: .now)] ?? 0 }

    /// Minutes borrowed yesterday, which come off today's limit.
    static var owedToday: Int {
        guard let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) else { return 0 }
        return stored[dayKey(for: yesterday)] ?? 0
    }

    static func borrow(_ minutes: Int) {
        let today = dayKey(for: .now)
        var totals = stored
        totals[today, default: 0] += minutes
        // Keep only today and yesterday.
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now).map(dayKey(for:))
        totals = totals.filter { $0.key == today || $0.key == yesterday }
        UserDefaults.standard.set(totals, forKey: key)
    }

    /// A daily limit after taking off what's owed. Never below 1 minute.
    static func limit(_ limit: Int, minus owed: Int) -> Int {
        max(1, limit - owed)
    }

    private static var stored: [String: Int] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:]
    }

    private static func dayKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
}
