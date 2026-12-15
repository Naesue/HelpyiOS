import HelpyCore
import Observation
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WidgetKit

@main
struct HelpyApp: App {
    var body: some Scene {
        WindowGroup {
            VaultScreen()
        }
    }
}

/// Where the vault folder is chosen once, and where taps can be tried without the widget.
struct VaultScreen: View {
    @State private var model = VaultScreenModel()
    @State private var isPicking = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Choisir le dossier du coffre Helpy") { isPicking = true }
                } footer: {
                    Text("Choisis le dossier de ton coffre Obsidian : celui qui contient le dossier _app.")
                }
                if !model.failures.isEmpty {
                    Section("Erreur") {
                        ForEach(Array(model.failures.enumerated()), id: \.offset) { _, message in
                            Text(message).foregroundStyle(.red)
                        }
                    }
                }
                Section("Habitudes du jour") {
                    ForEach(model.habits) { habit in HabitRow(habit: habit) { model.bump(habit) } }
                }
                Section("Signature") { SigningRow() }
            }
            .navigationTitle("Helpy")
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { model.choose($0) }
            .onChange(of: scenePhase, initial: true) {
                if scenePhase == .active {
                    model.reload()
                    model.syncReminders()
                }
            }
            .onOpenURL { model.forward($0) }
        }
    }
}

/// When the app stops opening, read from the profile iloader signed it with.
struct SigningRow: View {
    var body: some View {
        switch Result(catching: { try SigningProfile.embedded() }) {
        case .success(let profile):
            LabeledContent("Valable jusqu’au") {
                Text("\(profile.expirationDate.formatted(date: .long, time: .omitted)) · \(profile.daysLeft(from: Date())) j")
                    .foregroundStyle(profile.isExpiringSoon(at: Date()) ? .red : .secondary)
            }
        case .failure(let error):
            Text(HelpyError.describe(error)).foregroundStyle(.red)
        }
    }
}

struct HabitRow: View {
    let habit: HabitProgress
    let bump: () -> Void

    var body: some View {
        Button(action: bump) {
            HStack {
                Text(habit.definition.icon)
                Text(habit.displayName)
                Spacer()
                Text("\(habit.done.formatted())/\(habit.definition.count)").monospacedDigit()
            }
        }
    }
}

@Observable
final class VaultScreenModel {
    var habits: [HabitProgress] = []
    var failure: String?
    /// Kept apart, so a habit refresh never clears a sync's failure: the sync's own, or each task
    /// whose rappel Helpy cannot read while the others synced.
    var reminderFailures: [String] = []

    var failures: [String] { [failure].compactMap { $0 } + reminderFailures }

    func choose(_ picked: Result<URL, Error>) {
        refresh {
            try SharedContainer.current().rememberVault(picked.get())
            return try Self.currentProgress()
        }
    }

    func bump(_ habit: HabitProgress) {
        refresh { try SharedContainer.current().withVault { try $0.bump(habit.id) } }
    }

    func reload() {
        refresh(Self.currentProgress)
    }

    /// The « Helpy » list of Reminders follows Helpy's plan each time the app opens, its urgent
    /// rappels left to the Shortcut. The first time, iOS asks her for access to Reminders.
    func syncReminders() {
        Task { @MainActor in
            do {
                reminderFailures = try await PhoneReminders.sync(.appOpened).errors.map(\.why)
            } catch {
                reminderFailures = [HelpyError.describe(error)]
            }
        }
    }

    /// A task tile's link: Obsidian opens the task, since a widget cannot open `obsidian://` itself.
    func forward(_ link: URL) {
        do {
            UIApplication.shared.open(try ObsidianLink(forwardedBy: link).url)
        } catch {
            failure = HelpyError.describe(error)
        }
    }

    private static func currentProgress() throws -> [HabitProgress] {
        try SharedContainer.current().withVault { try $0.progress() }
    }

    /// Shows the habits `load` returns and redraws the widget; any failure is shown as is.
    private func refresh(_ load: () throws -> [HabitProgress]) {
        do {
            habits = try load()
            failure = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            failure = HelpyError.describe(error)
        }
    }
}
