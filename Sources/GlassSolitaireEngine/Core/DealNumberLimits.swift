import Foundation

/// Deal numbers a player can type or that a saved file can restore.
/// Values outside the range would overflow when the app adds one for the next deal.
public enum DealNumberLimits {
    public static let minimum = 0
    public static let maximum = 999_999_999

    public static func clamp(_ number: Int) -> Int {
        min(maximum, max(minimum, number))
    }

    public static func contains(_ number: Int) -> Bool {
        number >= minimum && number <= maximum
    }

    /// number + delta without trapping, or nil when the result leaves the allowed range.
    public static func adding(_ number: Int, _ delta: Int) -> Int? {
        let (sum, overflow) = number.addingReportingOverflow(delta)
        guard !overflow, contains(sum) else { return nil }
        return sum
    }

    /// Adds one to a counter and stops at Int.max instead of trapping.
    public static func incremented(_ value: Int) -> Int {
        value == .max ? .max : value + 1
    }
}
