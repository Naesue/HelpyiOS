import HelpyCore
import Observation
import os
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
            .onOpenURL { model.openFromTile($0) }
            .fullScreenCover(isPresented: $model.isChoosing) { ChooseTaskScreen { model.isChoosing = false } }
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
    /// « Choisir une tâche » is open, from the small tile's « Choisir ».
    var isChoosing = false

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

    private static func currentProgress() throws -> [HabitProgress] {
        try SharedContainer.current().withVault { try $0.progress() }
    }

    /// A tile's link. A widget `Link` or `widgetURL` opens this app whatever its scheme: « Choisir »
    /// opens the app's list, and an `obsidian://` one goes straight on to Obsidian; a link Obsidian
    /// does not open shows here.
    func openFromTile(_ url: URL) {
        HelpyLog.app.log("tile link \(url.absoluteString, privacy: .public)")
        if url == AppLink.chooseTask { return isChoosing = true }
        guard url.scheme == "obsidian" else { return show("Lien de widget inconnu : \(url.absoluteString)") }
        UIApplication.shared.open(url) { [weak self] isOpened in
            if !isOpened { self?.show("Obsidian n’a pas ouvert \(url.absoluteString)") }
        }
    }

    /// Shows the habits `load` returns and redraws the widget; any failure is shown as is.
    private func refresh(_ load: () throws -> [HabitProgress]) {
        do {
            habits = try load()
            failure = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            show(HelpyError.describe(error))
        }
    }

    private func show(_ message: String) {
        HelpyLog.app.error("\(message, privacy: .public)")
        failure = message
    }
}
