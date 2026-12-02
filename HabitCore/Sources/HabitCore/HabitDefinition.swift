import Foundation

public enum HabitFrequency: Equatable, Sendable {
    case daily
    case weekly
}

/// One habit from the vault sidecar's `habits.definitions`, which Helpy builds from Current.md.
public struct HabitDefinition: Decodable, Equatable, Sendable {
    public let name: String
    public let icon: String
    public let count: Int
    public let dayStartHour: Int?
    let frequencyField: String?
    let auto: Bool?

    enum CodingKeys: String, CodingKey {
        case name, icon, count, auto
        case dayStartHour = "day_start_hour"
        case frequencyField = "frequency"
    }

    public var isAutomatic: Bool { auto == true }

    /// Mirrors `HabitRules.frequency`: a missing field means daily, anything unknown fails loud.
    public func frequency() throws -> HabitFrequency {
        switch frequencyField ?? "" {
        case "", "daily": return .daily
        case "weekly": return .weekly
        case let other: throw HabitError.unknownFrequency(other)
        }
    }
}

/// A habit with how much of its goal is done: today for daily habits, this week for weekly ones.
public struct HabitProgress: Equatable, Identifiable, Sendable {
    public let definition: HabitDefinition
    public let done: Int

    public var id: String { definition.name }
    public var isComplete: Bool { done >= definition.count }

    /// `morning_walk` reads as `Morning walk`, as in the Scriptable widget.
    public var displayName: String {
        let spaced = definition.name.replacingOccurrences(of: "_", with: " ")
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }
}
