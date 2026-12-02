import Foundation

/// Every failure the app or widget can hit, worded for the person reading the red tile.
public enum HelpyError: LocalizedError, Equatable {
    case appGroupUnavailable(String)
    case vaultNotChosen
    case vaultAccessDenied(String)
    case notHelpyVault(String)
    case unsupportedSidecarSchema(Int)
    case journalConfigUnreadable(String)
    case unknownFrequency(String)
    case invalidDayStartHour(Int)
    case unknownHabit(String)
    case automaticHabit(String)
    case dailyNoteMissing(String)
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
        case .journalConfigUnreadable(let detail): return "journal.config.js illisible : \(detail)."
        case .unknownFrequency(let raw): return "Habitude : fréquence inconnue « \(raw) »."
        case .invalidDayStartHour(let hour): return "Habitude : day_start_hour invalide « \(hour) »."
        case .unknownHabit(let name): return "Habitude inconnue : \(name)."
        case .automaticHabit(let name): return "« \(name) » est automatique : elle se remplit depuis Anki."
        case .dailyNoteMissing(let path): return "Note du jour introuvable : \(path)."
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
