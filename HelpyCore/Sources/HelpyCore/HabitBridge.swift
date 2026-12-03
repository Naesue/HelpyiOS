/// The script that boots Helpy's own `HabitIncrementAction` from the vault's sources.
///
/// Helpy's `ComponentLoader` evaluates each file, Helpy's `shared` and `habit` registries
/// name the files and their dependencies, and Helpy's code does every computation. The
/// script only puts the iPhone's adapter (`HabitHost`) where Obsidian's would go, so it
/// knows registry names, never Helpy's rules or file layout beyond the two registries.
/// `scripts/check-helpy-bridge.mjs` runs it against a Helpy checkout.
enum HabitBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootHabitAction(host) {
      const LOADER_PATH = "_app/CustomJS/src/system/ComponentLoader.js";
      const REGISTRY_PATHS = [
        "_app/CustomJS/src/system/shared.registry.js",
        "_app/CustomJS/src/domain/habit/habit.registry.js",
      ];
      // HabitRules reaches DateArithmetic through window.customJS instead of declaring it.
      const GLOBALS = ["dateArithmetic"];
      const REFERENCE_TYPES = ["static", "class", "exports"];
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

      async function registryEntries(loader) {
        const entries = new Map();
        for (const path of REGISTRY_PATHS) {
          for (const entry of (await loader.load(path, "CONFIG_EXPORTS")).REGISTRY) entries.set(entry.name, entry);
        }
        return entries;
      }

      // Builds an entry as Helpy's DependencyContainer does, for the types the habit graph uses.
      async function resolve(name, loader, entries) {
        if (name in ports) return ports[name];
        const entry = entries.get(name);
        if (!entry) throw new Error(`« ${name} » absent des registres ${REGISTRY_PATHS.join(", ")}`);
        const loadDeps = await resolveEach(entry.loadDeps ?? [], loader, entries);
        const Component = await loader.load(entry.path, entry.className, loadDeps);
        if (REFERENCE_TYPES.includes(entry.type)) return Component;
        if (entry.type !== "instance") throw new Error(`« ${name} » : type ${entry.type} non pris en charge sur l’iPhone`);
        return new Component(...Object.values(await resolveEach(entry.dependencies, loader, entries)));
      }

      async function resolveEach(names, loader, entries) {
        const resolved = {};
        for (const name of names) resolved[name] = await resolve(name, loader, entries);
        return resolved;
      }

      globalThis.window = globalThis;
      window.customJS = {};
      globalThis.app = { vault: { adapter: { read: (path) => host.read(path) } } };
      const loader = bootLoader(host.read(LOADER_PATH));
      const entries = await registryEntries(loader);
      for (const name of GLOBALS) window.customJS[name] = await resolve(name, loader, entries);
      return resolve("habitIncrementAction", loader, entries);
    })
    // BRIDGE_END
    """#
}
