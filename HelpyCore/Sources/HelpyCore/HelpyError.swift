import Foundation

/// Every failure the app or widget can hit, worded for the person reading the red tile.
public enum HelpyError: LocalizedError, Equatable {
    case appGroupUnavailable(String)
    case vaultNotChosen
    case vaultAccessDenied(String)
    case notHelpyVault(String)
    case unsupportedSidecarSchema(Int)
    case dayNotPublished
    case dayRowMissing(String)
    case chronoNotComputed(String)
    case dayNotToday
    case importanceOutsidePalette(name: String, level: Int)
    case linkNotForObsidian(String)
    case eventColourUnreadable(name: String, value: String?)
    case indexDateUnreadable(field: String, value: String)
    /// An error from Helpy's own code (`HelpyRuntime`), carrying Helpy's message as is.
    case helpyCodeFailed(String)
    case helpyCodePending
    case indexNotRewritten
    case missingProgress(String)
    case habitValueNotInteger(name: String, value: String)
    case missingFrontmatter(String)
    case unsupportedHabitsBlock(String)
    case nonNumericHabit(String)
    case frontmatterShapeUnknown(path: String, key: String)
    case frontmatterUnreadable(path: String, detail: String)
    case obsidianMemberMissing(String)
    case linkAmbiguous(name: String, paths: [String])
    case signingProfileMissing
    case signingProfileUnreadable(String)
    case remindersAccessDenied
    case remindersUnreadable
    case reminderListAmbiguous(Int)
    case reminderListUncreatable
    case reminderMissing(String)
    case reminderMomentUnreadable(String)
    case reminderDiffUnreadable(String)
    case urgentReminderLookedUp(String)

    public var errorDescription: String? { message }

    public var message: String {
        switch self {
        case .appGroupUnavailable(let id): return "Stockage partagé indisponible (\(id)) : réinstalle l’app avec iloader."
        case .vaultNotChosen: return "Ouvre l’app Helpy et choisis le dossier du coffre."
        case .vaultAccessDenied(let path): return "Accès refusé au coffre (\(path)) : choisis à nouveau le dossier dans l’app."
        case .notHelpyVault(let path): return "Ce dossier n’est pas le coffre Helpy : \(path) introuvable."
        case .unsupportedSidecarSchema(let schema): return "tasks-index.json : schéma \(schema) inconnu (attendu 2)."
        case .dayNotPublished: return "Helpy n’a pas encore publié la journée : ouvre Obsidian sur l’iPhone."
        case .dayRowMissing(let path): return "La journée de Helpy cite \(path), absent de tasks-index.json."
        case .chronoNotComputed(let name): return "Helpy n’a pas encore compté le chrono de « \(name) » : ouvre Obsidian sur l’iPhone."
        case .dayNotToday: return "Helpy a republié la journée, mais pas à la date de l’iPhone."
        case .importanceOutsidePalette(let name, let level): return "« \(name) » a l’importance \(level), hors de la palette de Helpy (0 à 4)."
        case .linkNotForObsidian(let link): return "Lien refusé : \(link) n’ouvre pas Obsidian."
        case .eventColourUnreadable(let name, let value):
            return "L’évènement « \(name) » n’a pas de couleur d’agenda lisible (_calendarColor : \(value ?? "absent"))."
        case .indexDateUnreadable(let field, let value): return "tasks-index.json : date illisible dans \(field) : « \(value) »."
        case .helpyCodeFailed(let message): return message
        case .helpyCodePending: return "Le code de Helpy n’a pas répondu : sa promesse est restée en attente."
        case .indexNotRewritten: return "Helpy refuse d’écrire tasks-index.json sur cet appareil : sidecarIndex.refresh() a rendu null."
        case .missingProgress(let name): return "Helpy n’a pas compté « \(name) »."
        case .habitValueNotInteger(let name, let value): return "Helpy veut écrire « \(value) » pour « \(name) » : pas un nombre entier."
        case .missingFrontmatter(let path): return "Pas de propriétés YAML dans \(path)."
        case .unsupportedHabitsBlock(let line): return "Bloc habits: non pris en charge : « \(line) »."
        case .nonNumericHabit(let name): return "La valeur de « \(name) » n’est pas un nombre."
        case .frontmatterShapeUnknown(let path, let key):
            return "\(path) : « \(key) » est une liste, une table ou un texte sur plusieurs lignes, l’iPhone ne la modifie pas."
        case .frontmatterUnreadable(let path, let detail): return "Propriétés YAML illisibles dans \(path) : \(detail)"
        case .obsidianMemberMissing(let name): return "Le code de Helpy demande « \(name) » à Obsidian, et l’iPhone ne le fournit pas."
        case .linkAmbiguous(let name, let paths): return "Le lien « \(name) » désigne plusieurs notes : \(paths.joined(separator: ", "))."
        case .signingProfileMissing: return "Aucun profil de signature dans l’app : réinstalle-la avec iloader."
        case .signingProfileUnreadable(let detail): return "Profil de signature illisible : \(detail)."
        case .remindersAccessDenied:
            return "Helpy n’a pas accès à Rappels : autorise-le dans Réglages → Confidentialité et sécurité → Rappels."
        case .remindersUnreadable: return "Rappels n’a pas rendu la liste « Helpy »."
        case .reminderListAmbiguous(let count): return "Rappels a \(count) listes « Helpy » : garde-n’en qu’une."
        case .reminderListUncreatable: return "Rappels n’a pas de compte où créer la liste « Helpy »."
        case .reminderMissing(let id): return "Le rappel \(id) a quitté la liste « Helpy » pendant la synchronisation."
        case .reminderMomentUnreadable(let moment): return "Helpy a donné un moment de rappel illisible : « \(moment) »."
        case .reminderDiffUnreadable(let detail): return "Réponse illisible de createReminderBridge.diff : \(detail)"
        case .urgentReminderLookedUp(let keys):
            return "Raccourcis a cherché un rappel urgent (\(keys)) : prends-les dans le résultat de « Synchroniser les rappels »."
        }
    }

    /// Full text for any error: ours read as sentences, system ones keep every detail.
    public static func describe(_ error: Error) -> String {
        (error as? HelpyError)?.message ?? String(describing: error)
    }
}
