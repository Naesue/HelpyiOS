import Foundation
import JavaScriptCore

/// The iPhone's side of Obsidian's `app` and `require("obsidian")`, so Helpy's own
/// `services/adapters/obsidian/Vault.js` runs unchanged over the vault's files. It sits below
/// every Helpy rule: it hands Helpy raw files and frontmatter, and Helpy decides what they mean.
///
/// The surface is what Helpy's task, chrono and index code reaches: any other member throws
/// naming itself. `Notice` is left
/// out on purpose: `NotificationService` builds DOM around each notice, and without the global
/// it takes its own path for a host with no notices, a line in Helpy's log. Frontmatter parses
/// with Helpy's own js-yaml, `HelpyIOSBridge.yaml`, which `TaskBridge` evaluates before Helpy's
/// code reads a note. `scripts/check-helpy-bridge.mjs` extracts the source between the markers.
struct ObsidianApp {
    static let source = #"""
    // OBSIDIAN_START
    (function obsidianApp(host) {
      const entries = new Map();
      const notesByName = new Map();
      const remembered = JSON.parse(host.rememberedFrontmatter);
      const handedOut = new Map();

      class TFile {
        constructor(path, stat) {
          this.path = path;
          this.name = path.slice(path.lastIndexOf("/") + 1);
          const dot = this.name.lastIndexOf(".");
          this.basename = dot > 0 ? this.name.slice(0, dot) : this.name;
          this.extension = dot > 0 ? this.name.slice(dot + 1) : "";
          this.stat = { mtime: stat.mtime, size: stat.size };
        }
      }

      class TFolder {
        constructor(path) {
          this.path = path;
          this.name = path.slice(path.lastIndexOf("/") + 1);
        }

        get children() {
          const { files, folders } = JSON.parse(host.list(this.path));
          return [...folders, ...files].map(entryAt).filter(Boolean);
        }
      }

      // Obsidian's API objects: a member Helpy reaches that the iPhone does not provide fails
      // naming itself. `then` stays undefined so an awaited object is not taken for a promise.
      function strict(name, members) {
        return new Proxy(members, {
          get(target, key) {
            if (key in target || typeof key === "symbol" || key === "then") return target[key];
            throw new Error(host.memberMissing(`${name}.${key}`));
          },
        });
      }

      const statOf = (path) => {
        const text = host.stat(path);
        return text == null ? null : JSON.parse(text);
      };

      // Obsidian's vault leaves dot files and folders out.
      const isHidden = (path) => path.split("/").some((part) => part.startsWith("."));

      function keep(entry) {
        entries.set(entry.path, entry);
        if (entry.extension === "md") {
          const name = entry.basename.toLowerCase();
          notesByName.set(name, [...(notesByName.get(name) ?? []), entry]);
        }
        return entry;
      }

      function forget(path) {
        const existing = entries.get(path);
        entries.delete(path);
        delete remembered[path];
        if (existing?.extension === "md") {
          const name = existing.basename.toLowerCase();
          const remaining = (notesByName.get(name) ?? []).filter((entry) => entry !== existing);
          if (remaining.length) notesByName.set(name, remaining);
          else notesByName.delete(name);
        }
      }

      function entryAt(path) {
        if (entries.has(path)) return entries.get(path);
        const stat = isHidden(path) ? null : statOf(path);
        return stat && keep(stat.folder ? new TFolder(path) : new TFile(path, stat));
      }

      // After a write the same TFile carries the new stat, as in Obsidian. Its parse is dropped
      // even when mtime and size came out unchanged.
      function refresh(path) {
        delete remembered[path];
        const known = entries.get(path);
        const stat = statOf(path);
        if (known instanceof TFile && stat) known.stat = { mtime: stat.mtime, size: stat.size };
        else if (!known) entryAt(path);
      }

      function write(path, text) {
        host.write(path, text);
        refresh(path);
      }

      const yaml = () => HelpyIOSBridge.yaml;

      // Between a first `---` line and the next one; dates stay text, as in Obsidian's cache,
      // because the core schema has no timestamp type.
      function parse(text) {
        const lines = text.split("\n");
        const end = lines[0] === "---" ? lines.indexOf("---", 1) : -1;
        if (end < 0) return undefined;
        return yaml().load(lines.slice(1, end).join("\n"), { schema: yaml().CORE_SCHEMA }) ?? undefined;
      }

      // Obsidian's cache holds no frontmatter for a note whose YAML does not parse (a template, a
      // duplicated key: seen on Obsidian 1.15.1), and Helpy's code reads such a note that way.
      function cachedParse(text) {
        try {
          return parse(text);
        } catch (error) {
          if (error instanceof yaml().YAMLException) return undefined;
          throw error;
        }
      }

      function parseForWrite(text, path) {
        try {
          return parse(text) ?? {};
        } catch (error) {
          if (error instanceof yaml().YAMLException) throw new Error(host.frontmatterUnreadable(path, error.message));
          throw error;
        }
      }

      const MISSING = Symbol("missing");

      // A note keeps its parse while its mtime and size hold. Helpy gets a copy, so nothing it
      // changes in memory reaches what is kept for the next boot. A note deleted on disk since
      // boot leaves the shim instead of failing the vault scan, matching Obsidian's metadata cache.
      function frontmatterOf(file) {
        const { mtime, size } = file.stat;
        let known = remembered[file.path];
        if (!known || known.mtime !== mtime || known.size !== size) {
          const text = host.readIfPresent(file.path);
          if (text == null) {
            forget(file.path);
            return MISSING;
          }
          known = remembered[file.path] = { mtime, size, frontmatter: cachedParse(text) };
        }
        if (!handedOut.has(known)) handedOut.set(known, copy(known.frontmatter));
        return handedOut.get(known);
      }

      const copy = (value) => (value === undefined ? undefined : JSON.parse(JSON.stringify(value)));

      function getFileCache(file) {
        if (!file || !entries.has(file.path)) return null;
        if (file.extension !== "md") return {};
        const frontmatter = frontmatterOf(file);
        if (frontmatter === MISSING) return null;
        return frontmatter === undefined ? {} : { frontmatter };
      }

      // A bare name or a path's tail, matched without case as Obsidian does; several notes
      // fail loud instead of guessing which one Obsidian would pick.
      function getFirstLinkpathDest(linkpath) {
        const wanted = linkpath.toLowerCase().replace(/\.md$/, "");
        const name = wanted.slice(wanted.lastIndexOf("/") + 1);
        const notes = (notesByName.get(name) ?? []).filter((note) => `/${note.path.toLowerCase()}`.endsWith(`/${wanted}.md`));
        if (notes.length > 1) throw new Error(host.linkAmbiguous(linkpath, notes.map((note) => note.path).sort()));
        return notes[0] ?? null;
      }

      // Each changed key goes to `Frontmatter`, which rewrites only its line.
      async function processFrontMatter(file, fn) {
        const text = host.read(file.path);
        const after = parseForWrite(text, file.path);
        fn(after);
        const changes = changedKeys(parseForWrite(text, file.path), after);
        if (changes.length) host.setFrontmatter(file.path, JSON.stringify(changes));
        refresh(file.path);
      }

      function changedKeys(before, after) {
        const keys = new Set([...Object.keys(before), ...Object.keys(after)]);
        return [...keys]
          .filter((key) => !(key in before) || !(key in after) || JSON.stringify(before[key]) !== JSON.stringify(after[key]))
          .map((key) => change(key, after));
      }

      // A list of one-line values (a recurring task's `complete_instances`) goes whole; a map
      // or a list holding one stays `other`, which the iPhone refuses.
      function change(key, after) {
        if (!(key in after)) return { key, kind: "remove" };
        const value = after[key];
        const items = Array.isArray(value) ? value.map(scalar) : null;
        if (items?.every(Boolean)) return { key, kind: "list", items };
        return { key, ...(scalar(value) ?? { kind: "other" }) };
      }

      function scalar(value) {
        if (value === null) return { kind: "null" };
        if (typeof value === "string") return { kind: "text", text: value };
        if (typeof value === "boolean" || Number.isFinite(value)) return { kind: "literal", text: String(value) };
        return null;
      }

      // Kept: the parses of notes still in the vault.
      function rememberedFrontmatter() {
        const kept = {};
        for (const [path, known] of Object.entries(remembered)) if (entries.get(path)?.extension === "md") kept[path] = known;
        return JSON.stringify(kept);
      }

      for (const [path, stat] of Object.entries(JSON.parse(host.markdownFiles()))) keep(new TFile(path, stat));

      // One boot per tap: nothing listens long enough for a vault event.
      const events = { on: () => ({}), offref: () => {} };
      const adapter = strict("app.vault.adapter", {
        read: async (path) => host.read(path),
        write: async (path, text) => write(path, text),
        exists: async (path) => statOf(path) !== null,
        list: async (path) => JSON.parse(host.list(path)),
      });
      const vault = strict("app.vault", {
        ...events,
        adapter,
        getAbstractFileByPath: entryAt,
        getMarkdownFiles: () => [...entries.values()].filter((entry) => entry.extension === "md"),
        read: async (file) => host.read(file.path),
        process: async (file, transform) => {
          const text = transform(host.read(file.path));
          write(file.path, text);
          return text;
        },
        createFolder: async (path) => {
          host.mkdir(path);
          return entryAt(path);
        },
      });
      const metadataCache = strict("app.metadataCache", { ...events, getFileCache, getFirstLinkpathDest });
      const fileManager = strict("app.fileManager", { processFrontMatter });
      const obsidian = strict("obsidian", { Platform: strict("obsidian.Platform", { isDesktopApp: false }), TFile, TFolder });

      return {
        app: strict("app", { vault, metadataCache, fileManager }),
        require: (name) => {
          if (name === "obsidian") return obsidian;
          throw new Error(host.memberMissing(`require("${name}")`));
        },
        rememberedFrontmatter,
      };
    })
    // OBSIDIAN_END
    """#

    /// `{app, require, rememberedFrontmatter}`.
    let shim: JSValue
    let cache: FrontmatterCache

    init(files: VaultFiles, cache: FrontmatterCache, in context: JSContext) throws {
        let host = try VaultHost(files: files, rememberedFrontmatter: cache.load())
        let factory: JSValue = context.evaluateScript(Self.source)
        try HelpyRuntime.rethrowException(in: context)
        let shim: JSValue = factory.call(withArguments: [host.object(in: context)])
        try HelpyRuntime.rethrowException(in: context)
        self.shim = shim
        self.cache = cache
    }

    /// Keeps this boot's parses for the next one; call it once Helpy's work is done.
    func rememberFrontmatter() throws {
        let json: JSValue = shim.invokeMethod("rememberedFrontmatter", withArguments: [])
        try HelpyRuntime.rethrowException(in: shim.context)
        try cache.save(json.toString())
    }
}
