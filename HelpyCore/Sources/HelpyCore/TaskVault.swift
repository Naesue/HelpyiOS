import Foundation

/// The task side of a Helpy vault: her day, as Helpy last published it in
/// `_app/tasks-index.json`.
public struct TaskVault {
    let files: VaultFiles

    public init(root: URL) {
        files = VaultFiles(root: root)
    }

    public func day() throws -> HelpyDay {
        try HelpyDay(Sidecar.read(from: files).payload)
    }
}
