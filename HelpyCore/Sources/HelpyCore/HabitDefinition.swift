import Foundation

/// What the widget shows of a habit from the sidecar's `habits.definitions`. Frequency,
/// automatic habits and late day starts are Helpy's business: its code reads them itself.
public struct HabitDefinition: Decodable, Equatable, Sendable {
    public let name: String
    public let icon: String
    public let count: Int
}

/// A habit with how much of its goal is done: today for daily habits, this week for weekly ones.
public struct HabitProgress: Equatable, Identifiable, Sendable {
    public let definition: HabitDefinition
    public let done: Double

    public init(definition: HabitDefinition, done: Double) {
        self.definition = definition
        self.done = done
    }

    public var id: String { definition.name }
    public var isComplete: Bool { done >= Double(definition.count) }

    /// `morning_walk` reads as `Morning walk`, as in the Scriptable widget.
    public var displayName: String {
        let spaced = definition.name.replacingOccurrences(of: "_", with: " ")
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }
}
