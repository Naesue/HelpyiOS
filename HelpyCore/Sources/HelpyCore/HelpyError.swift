import Foundation

/// Every failure the app or widget can hit, worded for the person reading the red tile.
public enum HelpyError: LocalizedError, Equatable {
    case appGroupUnavailable(String)
    case vaultNotChosen
    case vaultAccessDenied(String)
    case notHelpyVault(String)
    case unsupportedSidecarSchema(Int)
    /// An error from Helpy's own code (`HelpyRuntime`), carrying Helpy's message as is.
    case helpyCodeFailed(String)
    case helpyCodePending
    case missingProgress(String)
    case habitValueNotInteger(name: String, value: String)
    case missingFrontmatter(String)
    case unsupportedHabitsBlock(String)
    case nonNumericHabit(String)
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
        case .helpyCodeFailed(let message): return message
        case .helpyCodePending: return "Le code de Helpy n’a pas répondu : sa promesse est restée en attente."
        case .missingProgress(let name): return "Helpy n’a pas compté « \(name) »."
        case .habitValueNotInteger(let name, let value): return "Helpy veut écrire « \(value) » pour « \(name) » : pas un nombre entier."
        case .missingFrontmatter(let path): return "Pas de propriétés YAML dans \(path)."
        case .unsupportedHabitsBlock(let line): return "Bloc habits: non pris en charge : « \(line) »."
        case .nonNumericHabit(let name): return "La valeur de « \(name) » n’est pas un nombre."
        case .signingProfileMissing: return "Aucun profil de signature dans l’app : réinstalle-la avec iloader."
        case .signingProfileUnreadable(let detail): return "Profil de signature illisible : \(detail)."
        }
    }

    /// Full text for any error: ours read as sentences, system ones keep every detail.
    public static func describe(_ error: Error) -> String {
        (error as? HelpyError)?.message ?? String(describing: error)
    }
}
