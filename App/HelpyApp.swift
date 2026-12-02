import HelpyCore
import Observation
import SwiftUI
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
                if let failure = model.failure {
                    Section("Erreur") { Text(failure).foregroundStyle(.red) }
                }
                Section("Habitudes du jour") {
                    ForEach(model.habits) { habit in HabitRow(habit: habit) { model.bump(habit) } }
                }
                Section("Signature") { SigningRow() }
            }
            .navigationTitle("Helpy")
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { model.choose($0) }
            .onChange(of: scenePhase, initial: true) { if scenePhase == .active { model.reload() } }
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
                Text("\(habit.done)/\(habit.definition.count)").monospacedDigit()
            }
        }
    }
}

@Observable
final class VaultScreenModel {
    var habits: [HabitProgress] = []
    var failure: String?

    func choose(_ picked: Result<URL, Error>) {
        refresh { try SharedContainer.current().rememberVault(picked.get()) }
    }

    func bump(_ habit: HabitProgress) {
        refresh { _ = try SharedContainer.current().withVault { try $0.bump(habit.id, at: Date()) } }
    }

    func reload() {
        refresh {}
    }

    /// Runs the action, then rereads the vault and redraws the widget; any failure is shown as is.
    private func refresh(after action: () throws -> Void) {
        do {
            try action()
            habits = try SharedContainer.current().withVault { try $0.progress(at: Date()) }
            failure = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            failure = HelpyError.describe(error)
        }
    }
}
