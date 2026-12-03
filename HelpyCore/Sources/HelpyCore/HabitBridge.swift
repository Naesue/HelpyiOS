/// The script that boots Helpy's own `HabitIncrementAction` from the vault's sources.
///
/// It hands the boot every bridge shares (`HelpyContainer`) the `shared` and `habit` registries,
/// the name it asks for, and the iPhone's adapter (`HabitHost`) where Obsidian's would go, so it
/// knows the registries and the names, never how Helpy builds a service or computes a habit.
/// `scripts/check-helpy-bridge.mjs` runs it against a Helpy checkout.
enum HabitBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootHabitAction(host) {
      const REGISTRY_PATHS = ["_app/CustomJS/src/system/shared.registry.js", "_app/CustomJS/src/domain/habit/habit.registry.js"];
      // Same port as Helpy's services/adapters/obsidian/Habit.js; a "file" is its vault path.
      const ports = {
        obsidianHabitAdapter: {
          getHabits: () => JSON.parse(host.sidecar).habits.definitions,
          getFile: (path) => (host.exists(path) ? path : null),
          readValues: (path) => host.habitValues(path),
          readValue: (path, name) => host.habitValues(path)[name] || 0,
          writeValue: (path, name, value) => host.writeHabit(path, name, value),
        },
      };
      // Helpy's loader reads its files through Obsidian's adapter.
      const app = { vault: { adapter: { read: (path) => host.read(path) } } };
      const container = await bootHelpyContainer(app, { names: ["habitIncrementAction"], registryPaths: REGISTRY_PATHS, ports, loggerUtils: null });
      return container.get("habitIncrementAction");
    })
    // BRIDGE_END
    """#
}
