import Foundation

/// A link from a tile to Obsidian. The tile hands it to the system as a widget `Link` or
/// `widgetURL`, which opens Obsidian with no Helpy app in between.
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
