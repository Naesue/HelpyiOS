/// The boot every composition root shares (`HabitBridge`, `TaskBridge`, `TaskFieldBridge`), as
/// one global function, `bootHelpyContainer(app, plan)`. It puts `app` where Helpy's code reads
/// it, evaluates Helpy's `ComponentLoader` as Helpy's BootContainer does, and has Helpy's
/// `DependencyContainer.bootstrapFor` build what `plan.names` need from the registries the bridge
/// lists, with the ports it supplies. As Helpy's Index does, each service a registry marks
/// `expose` is on `window.customJS`, built on its first use. `HelpyRuntime` evaluates it before
/// a bridge; `scripts/check-helpy-bridge.mjs` extracts it from between its markers.
enum HelpyContainer {
    static let source = #"""
    // CONTAINER_START
    async function bootHelpyContainer(app, { names, registryPaths, ports, loggerUtils }) {
      const SYSTEM = "_app/CustomJS/src/system";
      globalThis.window = globalThis;
      window.customJS = {};
      globalThis.app = app;
      const loaderSource = await app.vault.adapter.read(`${SYSTEM}/ComponentLoader.js`);
      const cleaned = loaderSource.replace(/\/\/ EXPORTS_START[\s\S]*?\/\/ EXPORTS_END/g, "");
      const loader = new (new Function(`${cleaned}; return ComponentLoader;`)())();
      const ServiceRegistry = await loader.load(`${SYSTEM}/ServiceRegistry.js`, "ServiceRegistry");
      const DependencyContainer = await loader.load(`${SYSTEM}/DependencyContainer.js`, "DependencyContainer");
      const container = new DependencyContainer(loader, loggerUtils, new ServiceRegistry());
      await container.bootstrapFor(names, registryPaths, ports);
      for (const name of container.getExposedServiceNames()) {
        Object.defineProperty(window.customJS, name, { get: () => container.get(name), configurable: true });
      }
      return container;
    }
    // CONTAINER_END
    """#
}
