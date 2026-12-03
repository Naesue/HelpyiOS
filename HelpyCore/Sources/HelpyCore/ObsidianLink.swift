import Foundation

/// A link from a tile to Obsidian. A widget `Link` or `widgetURL` opens the Helpy app with it,
/// whatever its scheme, and the app hands it to Obsidian at once.
public struct ObsidianLink: Equatable {
    public let url: URL

    /// helpy-links' `obsidian://helpy-open-task`: Helpy opens the task's modal.
    public static func task(at path: String) -> ObsidianLink {
        let basename = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        var components = URLComponents(string: "obsidian://helpy-open-task")!
        components.queryItems = [URLQueryItem(name: "uuid", value: basename)]
        return ObsidianLink(url: components.url!)
    }

    /// helpy-links' `obsidian://helpy-add-task`: Helpy's « new task for today ».
    public static let newTask = ObsidianLink(url: URL(string: "obsidian://helpy-add-task")!)

    /// helpy-links' `obsidian://helpy-open-today`: Helpy's « Aujourd'hui ».
    public static let today = ObsidianLink(url: URL(string: "obsidian://helpy-open-today")!)

    private init(url: URL) {
        self.url = url
    }
}

/// A tile's link to a screen of the Helpy app, which a widget `Link` opens with it.
public enum AppLink {
    /// The small tile's « Choisir »: the app's « Choisir une tâche ».
    public static let chooseTask = URL(string: "helpy://choisir")!
}
