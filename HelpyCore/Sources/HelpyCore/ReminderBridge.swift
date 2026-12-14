import Foundation
import JavaScriptCore

/// Helpy's reminder diff, `createReminderBridge(obsidian, platform).diff` (Helpy's
/// `TaskReminderSync.diff`), booted over the iPhone's side of Obsidian the way `TaskBridge`
/// boots a tap. Helpy decides which reminder of the « Helpy » list changes and when each one
/// rings, from the vault's task notes; `ReminderSync` lists the reminders and applies the answer.
/// Both cross as JSON, so a ticked reminder's `isCompleted` reaches Helpy as the boolean its diff
/// compares. `scripts/check-helpy-bridge.mjs` runs it against a Helpy checkout.
struct ReminderBridge {
    /// HelpyiOS's name in Helpy's « Deux écrivains » contract: the PC is the other writer.
    static let writer = "phone"

    let obsidian: ObsidianApp
    let runtime: HelpyRuntime

    init(files: VaultFiles, cache: FrontmatterCache) throws {
        let booted = try TaskBridge.boot("createReminderBridge", files: files, cache: cache)
        obsidian = booted.obsidian
        runtime = booted.runtime
    }

    /// What Helpy asks the phone to change, given the list as it stands and the task uuids this
    /// phone has seen before; the parses this boot made are kept for the next one.
    func diff(_ listed: [ListedReminder], seenUuids: [String]) throws -> ReminderDiff {
        let listedJSON = try VaultHost.json(listed)
        let seenJSON = try VaultHost.json(seenUuids)
        let json: JSValue = runtime.context.objectForKeyedSubscript("JSON")
        let reminders: JSValue = json.invokeMethod("parse", withArguments: [listedJSON])
        let seen: JSValue = json.invokeMethod("parse", withArguments: [seenJSON])
        let changes = try runtime.call("diff", [reminders, Self.writer, seen])
        let text: JSValue = json.invokeMethod("stringify", withArguments: [changes])
        try HelpyRuntime.rethrowException(in: runtime.context)
        try obsidian.rememberFrontmatter()
        do {
            return try JSONDecoder().decode(ReminderDiff.self, from: Data(text.toString().utf8))
        } catch {
            throw HelpyError.reminderDiffUnreadable(String(describing: error))
        }
    }
}

/// What Helpy's diff asks the phone to change in the list.
struct ReminderDiff: Decodable {
    let creates: [WantedReminder]
    let updates: [Update]
    /// The reminders whose rappels did not change while their task did: only their key line moves.
    let restamps: [Restamp]
    let removals: [Removal]
    /// The tasks a ticked reminder completes.
    let completions: [Completion]
    /// The urgent rappels with no reminder yet: only a Shortcut can make a reminder Urgent.
    let urgentToCreate: [WantedReminder]
    /// The tasks with a rappel Helpy cannot read, in no other list.
    let errors: [ReminderTaskError]
    /// The task uuids this phone has now seen (prior ones merged with the vault's), to persist.
    let seenUuids: [String]

    struct Update: Decodable {
        let id: String
        let reminder: WantedReminder
    }

    struct Restamp: Decodable, Equatable {
        let id: String
        let uuid: String
        let slot: String
        /// The reminder's whole new notes: her lines above kept, the key line replaced.
        let notes: String
    }

    struct Removal: Decodable {
        let id: String
        /// The task the removed reminder belongs to.
        let uuid: String
    }

    struct Completion: Decodable {
        let path: String
    }
}

/// One reminder as Helpy wants it, in its local time: due on `date` at `time` (`nil` for an
/// all-day one), ringing at each of `alarms` (`YYYY-MM-DDTHH:MM`), its key line in `notes`.
struct WantedReminder: Decodable, Equatable {
    let uuid: String
    let path: String
    let title: String
    let date: String
    let time: String?
    let alarms: [String]
    let notes: String
}

extension TaskVault {
    func reminderDiff(_ listed: [ListedReminder], seenUuids: [String]) throws -> ReminderDiff {
        try ReminderBridge(files: files, cache: cache).diff(listed, seenUuids: seenUuids)
    }
}
