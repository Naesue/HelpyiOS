/// Every widget the Helpy app ships, by the kind WidgetKit knows it by. The widgets declare their
/// kind from here, so the app's « Actualiser les widgets » reloads each of them.
public enum HelpyWidgetKind: String, CaseIterable {
    case habits = "HabitWidget"
    case smallTask = "SmallTaskWidget"
    case agenda = "AgendaWidget"

    /// Asks `reload` (WidgetKit's `reloadTimelines(ofKind:)`) for a new timeline of every kind.
    public static func reloadEvery(_ reload: (String) -> Void) {
        allCases.forEach { reload($0.rawValue) }
    }
}
