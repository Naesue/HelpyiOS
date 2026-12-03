/// The script that boots Helpy's own `HabitIncrementAction` from the vault's sources.
///
/// Helpy's `ComponentLoader` evaluates each file, and Helpy's `DependencyContainer` reads the
/// `shared` and `habit` registries and builds what the action needs (`bootstrapFor`). The
/// script only hands the container the iPhone's adapter (`HabitHost`) where Obsidian's would
/// go, so it knows the system file paths, the two registries and the names, never how Helpy
/// builds a service or computes a habit. `scripts/check-helpy-bridge.mjs` runs it against a
/// Helpy checkout.
enum HabitBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootHabitAction(host) {
      const SYSTEM = "_app/CustomJS/src/system";
      const REGISTRY_PATHS = [`${SYSTEM}/shared.registry.js`, "_app/CustomJS/src/domain/habit/habit.registry.js"];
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

      // Same evaluation as Helpy's BootContainer.
      function bootLoader(source) {
        const cleaned = source.replace(/\/\/ EXPORTS_START[\s\S]*?\/\/ EXPORTS_END/g, "");
        const ComponentLoader = new Function(`${cleaned}; return ComponentLoader;`)();
        return new ComponentLoader();
      }

      globalThis.window = globalThis;
      window.customJS = {};
      globalThis.app = { vault: { adapter: { read: (path) => host.read(path) } } };
      const loader = bootLoader(host.read(`${SYSTEM}/ComponentLoader.js`));
      const ServiceRegistry = await loader.load(`${SYSTEM}/ServiceRegistry.js`, "ServiceRegistry");
      const DependencyContainer = await loader.load(`${SYSTEM}/DependencyContainer.js`, "DependencyContainer");
      const container = new DependencyContainer(loader, null, new ServiceRegistry());
      await container.bootstrapFor(["habitIncrementAction"], REGISTRY_PATHS, ports);
      // Exposed as Helpy's Index exposes them: HabitRules reaches dateArithmetic through window.customJS.
      for (const name of container.getExposedServiceNames()) window.customJS[name] = container.get(name);
      return container.get("habitIncrementAction");
    })
    // BRIDGE_END
    """#
}
