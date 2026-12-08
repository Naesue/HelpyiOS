/// The script that boots Helpy's own `HabitIncrementAction` from the vault's
/// `_app/helpy-ios-bridge.js`, the bundle Helpy builds for JavaScriptCore.
///
/// It evaluates the bundle and asks `HelpyIOSBridge.createHabitBridge` for the action over the
/// iPhone's adapter (`HabitHost`), where Obsidian's would go. It knows the bundle's path and
/// the function's name, never how Helpy builds the action or computes a habit.
/// `scripts/check-helpy-bridge.mjs` runs it against a Helpy checkout.
enum HabitBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootHabitAction(host) {
      // As a script, so the bundle's `var HelpyIOSBridge` is a global.
      (0, eval)(host.read("_app/helpy-ios-bridge.js"));
      return HelpyIOSBridge.createHabitBridge(host);
    })
    // BRIDGE_END
    """#
}
