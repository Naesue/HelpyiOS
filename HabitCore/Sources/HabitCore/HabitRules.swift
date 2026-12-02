import Foundation

/// Port of Helpy's `domain/habit/HabitRules.js`. Keep the two in step.
public enum HabitRules {
    /// Daily counter: +1, wrapping to 0 once the goal is reached.
    public static func nextValue(_ current: Int, goal: Int) -> Int {
        current >= goal ? 0 : current + 1
    }

    /// The next daily-note value: daily habits wrap at their goal, weekly ones toggle 0 ↔ 1
    /// so a week's sum of daily notes counts the days the habit was done.
    public static func nextDailyValue(for habit: HabitDefinition, current: Int) throws -> Int {
        if try habit.frequency() == .weekly { return current == 0 ? 1 : 0 }
        return nextValue(current, goal: habit.count)
    }

    /// The moment whose calendar day owns the habit, for habits whose day starts after midnight.
    public static func effectiveDate(for habit: HabitDefinition, at date: Date) throws -> Date {
        guard let hour = habit.dayStartHour else { return date }
        guard (0...23).contains(hour) else { throw HabitError.invalidDayStartHour(hour) }
        return date.addingTimeInterval(-Double(hour) * 3600)
    }
}
