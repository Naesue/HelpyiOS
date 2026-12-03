import Foundation

/// Every failure the app or widget can hit, worded for the person reading the red tile.
public enum HelpyError: LocalizedError, Equatable {
    case appGroupUnavailable(String)
    case vaultNotChosen
    case vaultAccessDenied(String)
    case notHelpyVault(String)
    case unsupportedSidecarSchema(Int)
    case dayNotPublished
    case dayWrittenByOlderHelpy(written: Int?, needed: Int)
    case dayRowMissing(String)
    /// A task item of her day without the importance Helpy publishes on every one.
    case dayImportanceMissing(String)
    case chronoNotComputed(String)
    /// Helpy's refresh published another date than the device's.
    case dayNotToday(published: String, device: String)
    case importanceOutsidePalette(name: String, level: Int)
    case eventColourUnreadable(name: String, value: String?)
    case indexDateUnreadable(field: String, value: String)
    /// An error from Helpy's own code (`HelpyRuntime`), carrying Helpy's message as is.
    case helpyCodeFailed(String)
    /// The same, as it reaches her, with the date of the Helpy build that failed (`HelpyBuild`).
    case helpyCodeFailedInBuild(String, built: String)
    case helpyCodeFailedInUnknownBuild(String, detail: String)
    case buildDateUnreadable(String)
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
    case pillTierUnknown(String)
    case symbolUnknown(String)
    case faceUnreadable(path: String, detail: String)
    case tapQueueUnavailable(String)
    case signingProfileMissing
    case signingProfileUnreadable(String)

    public var errorDescription: String? { message }

    public var message: String {
        switch self {
        case .appGroupUnavailable(let id): return "Stockage partagé indisponible (\(id)) : réinstalle l’app avec iloader."
        case .vaultNotChosen: return "Ouvre l’app Helpy et choisis le dossier du coffre."
        case .vaultAccessDenied(let path): return "Accès refusé au coffre (\(path)) : choisis à nouveau le dossier dans l’app."
        case .notHelpyVault(let path): return "Ce dossier n’est pas le coffre Helpy : \(path) introuvable."
        case .unsupportedSidecarSchema(let schema): return "tasks-index.json : schéma \(schema) inconnu (attendu 2)."
        case .dayNotPublished: return "Helpy n’a pas encore publié la journée : ouvre Obsidian sur l’iPhone."
        case .dayWrittenByOlderHelpy(let written, let needed):
            return "tasks-index.json vient d’un Helpy plus ancien (version \(written.map(String.init) ?? "absente"), l’app lit la \(needed)) : ouvre Obsidian sur l’iPhone pour le republier."
        case .dayRowMissing(let path): return "La journée de Helpy cite \(path), absent de tasks-index.json."
        case .dayImportanceMissing(let path):
            return "La journée de Helpy ne donne pas l’importance de \(path) : ouvre Obsidian sur l’iPhone pour qu’il la republie."
        case .chronoNotComputed(let name): return "Helpy n’a pas encore compté le chrono de « \(name) » : ouvre Obsidian sur l’iPhone."
        case .dayNotToday(let published, let device):
            return "Helpy a republié la journée du \(published) au lieu de celle du \(device)."
        case .importanceOutsidePalette(let name, let level): return "« \(name) » a l’importance \(level), hors de la palette de Helpy (0 à 4)."
        case .pillTierUnknown(let tier): return "Helpy colore une pastille « \(tier) », une teinte que l’app ne connaît pas : mets l’app à jour."
        case .symbolUnknown(let name): return "Helpy dessine l’icône « \(name) », que cet iPhone ne connaît pas."
        case .faceUnreadable(let path, let detail): return "Visage de Helpy illisible (\(path)) : \(detail)."
        case .tapQueueUnavailable(let detail): return "Impossible d’attendre la fin du tap précédent : \(detail)."
        case .eventColourUnreadable(let name, let value):
            return "L’évènement « \(name) » n’a pas de couleur d’agenda lisible (_calendarColor : \(value ?? "absent"))."
        case .indexDateUnreadable(let field, let value): return "tasks-index.json : date illisible dans \(field) : « \(value) »."
        case .helpyCodeFailed(let message): return message
        case .helpyCodeFailedInBuild(let message, let built):
            return "\(message) · Code de Helpy sur cet iPhone : \(built). S’il est ancien, ouvre Obsidian pour le synchroniser."
        case .helpyCodeFailedInUnknownBuild(let message, let detail):
            return "\(message) · Date du code de Helpy sur cet iPhone inconnue : \(HelpyBuild.manifestPath) illisible (\(detail))."
        case .buildDateUnreadable(let value): return "« generated » n’est pas une date : « \(value) »"
        case .helpyCodePending: return "Le code de Helpy n’a pas répondu : sa promesse est restée en attente."
        case .indexNotRewritten: return "Helpy refuse d’écrire tasks-index.json sur cet appareil : sidecarIndex.refresh() a rendu null."
        case .missingProgress(let name): return "Helpy n’a pas compté « \(name) »."
        case .habitValueNotInteger(let name, let value): return "Helpy veut écrire « \(value) » pour « \(name) » : pas un nombre entier."
        case .missingFrontmatter(let path): return "Pas de propriétés YAML dans \(path)."
        case .unsupportedHabitsBlock(let line): return "Bloc habits: non pris en charge : « \(line) »."
        case .nonNumericHabit(let name): return "La valeur de « \(name) » n’est pas un nombre."
        case .frontmatterShapeUnknown(let path, let key):
            return "\(path) : « \(key) » n’est ni une valeur sur une ligne ni une liste de textes un par ligne, l’iPhone ne le modifie pas."
        case .frontmatterUnreadable(let path, let detail): return "Propriétés YAML illisibles dans \(path) : \(detail)"
        case .obsidianMemberMissing(let name): return "Le code de Helpy demande « \(name) » à Obsidian, et l’iPhone ne le fournit pas."
        case .linkAmbiguous(let name, let paths): return "Le lien « \(name) » désigne plusieurs notes : \(paths.joined(separator: ", "))."
        case .signingProfileMissing: return "Aucun profil de signature dans l’app : réinstalle-la avec iloader."
        case .signingProfileUnreadable(let detail): return "Profil de signature illisible : \(detail)."
        }
    }

    /// Full text for any error: ours read as sentences, system ones keep every detail.
    public static func describe(_ error: Error) -> String {
        (error as? HelpyError)?.message ?? String(describing: error)
    }
}
