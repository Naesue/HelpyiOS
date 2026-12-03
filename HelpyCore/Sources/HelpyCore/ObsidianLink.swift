import Foundation

/// A link from a tile to Obsidian. iOS 17 has no `OpenURLIntent`, so a widget opens the Helpy
/// app with `helpy://obsidian?url=<obsidian:// URL>`, and the app opens the `obsidian://` URL.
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

    /// The `obsidian://` URL a widget link carries; anything else is refused.
    public init(forwardedBy link: URL) throws {
        let components = URLComponents(url: link, resolvingAgainstBaseURL: false)
        guard link.scheme == "helpy", link.host == "obsidian",
              let target = components?.queryItems?.first(where: { $0.name == "url" })?.value.flatMap(URL.init(string:)),
              target.scheme == "obsidian"
        else { throw HelpyError.linkNotForObsidian(link.absoluteString) }
        url = target
    }

    private init(url: URL) {
        self.url = url
    }

    /// The `helpy://` link a widget carries to the app.
    public var widgetURL: URL {
        let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return URL(string: "helpy://obsidian?url=\(url.absoluteString.addingPercentEncoding(withAllowedCharacters: unreserved)!)")!
    }
}
