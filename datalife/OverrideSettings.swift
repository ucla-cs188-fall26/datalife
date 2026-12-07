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
    static let minutesRange = 1...60
    static let maxPerDayRange = 0...100

    /// Stepper values: small steps for small numbers, bigger jumps further up.
    static let minutesSteps = Array(1...15) + Array(stride(from: 20, through: 60, by: 5))
    static let maxPerDaySteps = Array(0...10) + Array(stride(from: 15, through: 50, by: 5))
        + Array(stride(from: 60, through: 100, by: 10))

    /// The next value up or down from `value` in `steps` (clamped to the ends).
    static func step(_ value: Int, in steps: [Int], up: Bool) -> Int {
        if up { return steps.first { $0 > value } ?? steps.last ?? value }
        return steps.last { $0 < value } ?? steps.first ?? value
    }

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
