import Foundation

/// Emergency override settings and today's override count (stored on-device).
enum OverrideSettings {
    static let minutesKey = "override.minutes"
    static let maxPerDayKey = "override.maxPerDay"
    private static let countKey = "override.countToday"
    private static let countDayKey = "override.countDay"

    // Prototype defaults.
    static let defaultMinutes = 5
    /// 0 means unlimited.
    static let defaultMaxPerDay = 0
    static let minutesRange = 1...15
    static let maxPerDayRange = 0...10

    private static var defaults: UserDefaults { .standard }

    /// How long one override lifts the block.
    static var minutes: Int {
        let value = defaults.object(forKey: minutesKey) as? Int ?? defaultMinutes
        return min(max(value, minutesRange.lowerBound), minutesRange.upperBound)
    }

    /// Maximum overrides per day; 0 means unlimited.
    static var maxPerDay: Int {
        defaults.object(forKey: maxPerDayKey) as? Int ?? defaultMaxPerDay
    }

    /// Overrides used today (resets each day).
    static var usedToday: Int {
        guard let day = defaults.object(forKey: countDayKey) as? Date,
              Calendar.current.isDateInToday(day) else { return 0 }
        return defaults.integer(forKey: countKey)
    }

    /// Overrides left today, or nil when unlimited.
    static var remainingToday: Int? {
        let max = maxPerDay
        guard max > 0 else { return nil }
        return Swift.max(0, max - usedToday)
    }

    static var canOverride: Bool {
        remainingToday.map { $0 > 0 } ?? true
    }

    static func recordOverride() {
        defaults.set(usedToday + 1, forKey: countKey)
        defaults.set(Date(), forKey: countDayKey)
    }

    static func describe(maxPerDay value: Int) -> String {
        value == 0 ? "Unlimited" : "\(value)"
    }
}
