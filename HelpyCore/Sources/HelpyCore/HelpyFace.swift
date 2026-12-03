import Foundation

/// One of Helpy's importance faces, read from the vault (`_app/assets/icons/faces/importance-<n>.svg`)
/// so the app draws Helpy's own drawing, never a copy: filled dots and round-capped strokes on a
/// 24-point grid. Helpy's faces use nothing else, so any other shape or path command fails loud
/// instead of being drawn wrong.
public struct HelpyFace: Equatable, Sendable {
    public static let grid = 24.0

    public let marks: [Mark]

    public enum Mark: Equatable, Sendable {
        /// A `<circle>` filled with the face's colour.
        case dot(x: Double, y: Double, radius: Double)
        /// A `<path>` stroked `width` wide with round caps and joins.
        case stroke([Segment], width: Double)
    }

    /// An absolute command of a path's `d`.
    public enum Segment: Equatable, Sendable {
        case move(x: Double, y: Double)
        case line(x: Double, y: Double)
        case quad(controlX: Double, controlY: Double, x: Double, y: Double)
    }

    static func path(level: Int) -> String {
        "_app/assets/icons/faces/importance-\(level).svg"
    }

    /// `source` names the file in a failure.
    public init(svg: String, source: String) throws {
        marks = try SVGElements.of(svg).compactMap { try Self.mark($0, source: source) }
    }

    private static func mark(_ element: SVGElements.Element, source: String) throws -> Mark? {
        let number = { (name: String) throws -> Double in
            guard let value = element.attributes[name].flatMap(Double.init) else {
                throw HelpyError.faceUnreadable(path: source, detail: "<\(element.name)> sans \(name) lisible")
            }
            return value
        }
        switch element.name {
        case "svg": return nil
        case "circle": return .dot(x: try number("cx"), y: try number("cy"), radius: try number("r"))
        case "path": return .stroke(try PathData.segments(element.attributes["d"] ?? "", source: source), width: try number("stroke-width"))
        default: throw HelpyError.faceUnreadable(path: source, detail: "forme <\(element.name)> inconnue")
        }
    }
}

extension TaskVault {
    /// Helpy's face for an importance level.
    public func face(level: Int) throws -> HelpyFace {
        let path = HelpyFace.path(level: level)
        return try HelpyFace(svg: files.read(path), source: path)
    }
}

/// The opening tags of an SVG and their attributes.
private enum SVGElements {
    struct Element {
        let name: String
        let attributes: [String: String]
    }

    static func of(_ svg: String) -> [Element] {
        matches(of: #"<([a-zA-Z]+)([^>]*)>"#, in: svg).map { groups in
            Element(name: groups[0], attributes: Dictionary(matches(of: #"([\w-]+)="([^"]*)""#, in: groups[1]).map { ($0[0], $0[1]) }) { $1 })
        }
    }

    private static func matches(of pattern: String, in text: String) -> [[String]] {
        let expression = try! NSRegularExpression(pattern: pattern)
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).map { String(text[Range(match.range(at: $0), in: text)!]) }
        }
    }
}

/// A path's `d` with the absolute commands Helpy's faces use: M, L and Q.
private enum PathData {
    static func segments(_ data: String, source: String) throws -> [HelpyFace.Segment] {
        var tokens = scan(data)
        var segments: [HelpyFace.Segment] = []
        while let command = tokens.popFirst() {
            let numbers = try (0..<arity(of: command, source: source)).map { _ in try number(tokens.popFirst(), in: data, source: source) }
            segments.append(segment(command, numbers))
        }
        return segments
    }

    /// A letter sticks to its first number (`M16.4 10`); anything else is a token of its own, which
    /// then reads as no number and fails loud.
    private static func scan(_ data: String) -> ArraySlice<Substring> {
        let expression = try! NSRegularExpression(pattern: #"[A-Za-z]|[-+]?(?:\d+\.?\d*|\.\d+)|[^\s,]"#)
        return expression.matches(in: data, range: NSRange(data.startIndex..., in: data)).map { data[Range($0.range, in: data)!] }[...]
    }

    private static func arity(of command: Substring, source: String) throws -> Int {
        switch command {
        case "M", "L": return 2
        case "Q": return 4
        default: throw HelpyError.faceUnreadable(path: source, detail: "commande de tracé « \(command) » inconnue")
        }
    }

    private static func number(_ token: Substring?, in data: String, source: String) throws -> Double {
        guard let value = token.flatMap({ Double($0) }) else {
            throw HelpyError.faceUnreadable(path: source, detail: "tracé illisible : « \(data) »")
        }
        return value
    }

    private static func segment(_ command: Substring, _ numbers: [Double]) -> HelpyFace.Segment {
        switch command {
        case "M": return .move(x: numbers[0], y: numbers[1])
        case "L": return .line(x: numbers[0], y: numbers[1])
        default: return .quad(controlX: numbers[0], controlY: numbers[1], x: numbers[2], y: numbers[3])
        }
    }
}
