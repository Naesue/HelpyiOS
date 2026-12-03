#!/usr/bin/env node
// Runs HelpyCore's bridges against a real Helpy checkout's CustomJS sources, the way the
// iPhone runs them in JavaScriptCore. It catches the breaks the Swift tests cannot see,
// since they use stand-in modules: a renamed registry entry, a new dependency the iPhone
// does not provide, a changed adapter port, a service Helpy reaches through
// window.customJS without declaring it. Each bridge boots over the boot they share
// (HelpyContainer); HabitBridge runs as is, TaskBridge over ObsidianApp's shim in a bare
// context (no console, timers or crypto, like JavaScriptCore).
// It also compiles the SCSS that Widget/Palette.swift mirrors and names every colour that
// drifted.
//
// Usage: node scripts/check-helpy-bridge.mjs [path/to/Helpy/vault]   (default ../Helpy/vault)
//        node --jitless scripts/check-helpy-bridge.mjs --timing [path/to/Helpy/vault]
//   --timing runs only the budget case: a boot, a start and a refresh over every note of
//   the vault, without a JIT, as an iOS widget extension runs them, timed, and the V8 heap they
//   grow as a proxy for the extension's memory (add --expose-gc to collect the baseline first).
// Notes live in memory; the Helpy checkout is only read.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const repo = join(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const isTiming = args.includes("--timing");
const vault = resolve(args.find((arg) => !arg.startsWith("--")) ?? join(repo, "../Helpy/vault"));

/// The JavaScript a HelpyCore file keeps between `// <marker>_START` and `// <marker>_END`.
function marked(file, marker) {
  const swift = readFileSync(join(repo, "HelpyCore/Sources/HelpyCore", file), "utf8");
  return swift.match(new RegExp(`// ${marker}_START\\n([\\s\\S]*?)\\n\\s*// ${marker}_END`))[1];
}
const helpyContainer = marked("HelpyContainer.swift", "CONTAINER");
/// A bridge for this realm, over the shared boot as HelpyRuntime evaluates it first.
const bridgeOver = (file) => new Function(`${helpyContainer}\nreturn ${marked(file, "BRIDGE")}`)();
const bootHabitAction = bridgeOver("HabitBridge.swift");
const obsidianApp = marked("ObsidianApp.swift", "OBSIDIAN");
const taskBridge = marked("TaskBridge.swift", "BRIDGE");

const definitions = [
  { name: "reading", icon: "📖", count: 2, frequency: "daily" },
  { name: "stretch", icon: "🧘", count: 2, frequency: "weekly" },
  { name: "cards", icon: "🃏", count: 1, auto: true, day_start_hour: 4 },
];

// Helpy's Clock reads `new Date()`; freeze it so each case runs at a known instant.
const RealDate = Date;
let frozenNow;
globalThis.Date = class extends RealDate {
  constructor(...args) {
    super(...(args.length ? args : [frozenNow]));
  }
  static now() {
    return frozenNow.getTime();
  }
};

/// Boots Helpy's action at `now` with notes keyed by days relative to it, and paths from Helpy's own rules.
async function bootAt(now, notesByDay) {
  frozenNow = now;
  const notes = new Map();
  const host = {
    sidecar: JSON.stringify({ schema: 2, habits: { definitions, progress: {} } }),
    read: (path) => readFileSync(join(vault, path), "utf8"),
    exists: (path) => notes.has(path),
    habitValues: (path) => ({ ...notes.get(path) }),
    writeHabit: (path, name, value) => {
      assert.ok(Number.isInteger(value), `${name}: ${value} is not a whole number`);
      notes.get(path)[name] = value;
    },
  };
  const action = await bootHabitAction(host);
  const pathOf = (offset) => action.Rules.dailyNotePath(action.config, new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset, 12));
  for (const [offset, habits] of Object.entries(notesByDay)) notes.set(pathOf(Number(offset)), habits);
  return { action, notes, todayPath: pathOf(0) };
}

const parentOf = (path) => (path.includes("/") ? path.slice(0, path.lastIndexOf("/")) : "");

/// The vault as VaultHost hands it to ObsidianApp: notes under `roots` read through from the
/// Helpy checkout, every note and folder a case or Helpy adds kept in memory.
class MemoryVault {
  rememberedFrontmatter = "{}";
  written = new Map();
  folders = new Set();
  readPaths = new Set();
  frontmatterChanges = [];
  mtime = RealDate.now();
  /// TaskBridge's `platform`: Swift's `UUID()` and unified log.
  platform = {
    randomUUID: () => randomUUID(),
    log: (level, name, text) => assert.ok(["debug", "info", "warn", "error"].includes(level), `log level ${level} (${name}: ${text})`),
  };

  constructor(roots, notes = {}) {
    this.roots = roots;
    for (const [path, text] of Object.entries(notes)) this.add(path, text);
  }

  /// A folder the vault already has, with its parents.
  addFolder(path) {
    for (let folder = path; folder && !this.folders.has(folder); folder = parentOf(folder)) this.folders.add(folder);
  }

  add(path, text) {
    this.addFolder(parentOf(path));
    this.written.set(path, { text, mtime: ++this.mtime });
  }

  isOnDisk(path) {
    return this.roots.some((root) => root === "" || path === root || path.startsWith(`${root}/`));
  }

  statOf(path) {
    const note = this.written.get(path);
    if (note) return { folder: false, mtime: note.mtime, size: Buffer.byteLength(note.text) };
    if (this.folders.has(path)) return { folder: true, mtime: 0, size: 0 };
    if (!this.isOnDisk(path) || !existsSync(join(vault, path))) return null;
    const stat = statSync(join(vault, path));
    return { folder: stat.isDirectory(), mtime: Math.floor(stat.mtimeMs), size: stat.size };
  }

  /// A folder on disk, as `statOf` follows it: a Helpy worktree links MAIN's live note folders,
  /// which a Dirent sees as links, not folders.
  static isFolder(entry, path) {
    if (entry.isDirectory()) return true;
    return entry.isSymbolicLink() && existsSync(join(vault, path)) && statSync(join(vault, path)).isDirectory();
  }

  read(path) {
    this.readPaths.add(path);
    if (this.written.has(path)) return this.written.get(path).text;
    assert.ok(this.isOnDisk(path), `${path}: no such file`);
    return readFileSync(join(vault, path), "utf8");
  }

  write(path, text) {
    assert.ok(!parentOf(path) || this.statOf(parentOf(path))?.folder, `${path}: no folder ${parentOf(path)}`);
    this.written.set(path, { text, mtime: ++this.mtime });
  }

  stat(path) {
    const stat = this.statOf(path);
    return stat && JSON.stringify(stat);
  }

  list(path) {
    assert.ok(this.statOf(path)?.folder, `${path}: no such folder`);
    const children = new Map();
    if (this.isOnDisk(path) && existsSync(join(vault, path))) {
      for (const entry of readdirSync(join(vault, path), { withFileTypes: true })) {
        const child = path ? `${path}/${entry.name}` : entry.name;
        children.set(child, MemoryVault.isFolder(entry, child));
      }
    }
    for (const folder of this.folders) if (parentOf(folder) === path) children.set(folder, true);
    for (const note of this.written.keys()) if (parentOf(note) === path) children.set(note, false);
    const entries = [...children];
    return JSON.stringify({ files: entries.filter(([, isFolder]) => !isFolder).map(([child]) => child), folders: entries.filter(([, isFolder]) => isFolder).map(([child]) => child) });
  }

  mkdir(path) {
    assert.ok(!this.statOf(path) && (!parentOf(path) || this.statOf(parentOf(path))?.folder), `${path}: cannot be created`);
    this.folders.add(path);
  }

  markdownFiles() {
    const notes = {};
    const walk = (folder) => {
      for (const entry of readdirSync(join(vault, folder), { withFileTypes: true })) {
        const path = folder ? `${folder}/${entry.name}` : entry.name;
        if (entry.name.startsWith(".")) continue;
        if (MemoryVault.isFolder(entry, path)) walk(path);
        else if (path.endsWith(".md")) notes[path.normalize("NFC")] = this.statOf(path);
      }
    };
    for (const root of this.roots) walk(root);
    for (const path of this.written.keys()) if (path.endsWith(".md")) notes[path] = this.statOf(path);
    return JSON.stringify(notes);
  }

  /// Records each changed key in the note, only of a kind FrontmatterChange.edit turns into an
  /// edit, and keeps every change in `frontmatterChanges`. How Frontmatter.swift writes the
  /// lines, and which lines it refuses, is FrontmatterTests'.
  setFrontmatter(path, changes) {
    const text = this.read(path);
    const fields = fieldsOf(text);
    for (const change of JSON.parse(changes)) {
      this.frontmatterChanges.push({ path, ...change });
      if (change.kind === "remove") delete fields[change.key];
      else {
        assert.ok(Object.hasOwn(FRONTMATTER_VALUES, change.kind), `${path}: ${change.key} is a ${change.kind} value, which Frontmatter.swift does not write`);
        fields[change.key] = FRONTMATTER_VALUES[change.kind](change);
      }
    }
    this.write(path, note(fields) + text.slice(text.indexOf("\n---", 4) + 5));
  }

  memberMissing(name) {
    return `the iPhone's Obsidian has no ${name}`;
  }

  linkAmbiguous(name, paths) {
    return `${name} names several notes: ${paths.join(", ")}`;
  }

  frontmatterUnreadable(path, detail) {
    return `${path}: unreadable YAML: ${detail}`;
  }
}

/// Boots TaskBridge as TaskBridge.init does: ObsidianApp's shim over the vault, then the shared
/// boot and the bridge, in a context with none of Node's globals.
async function bootTasks(memory) {
  const context = vm.createContext({ Date });
  const shim = vm.runInContext(`(${obsidianApp})`, context)(memory);
  vm.runInContext(helpyContainer, context);
  const bridge = await vm.runInContext(`(${taskBridge})`, context)(shim, memory.platform);
  return { context, shim, bridge };
}

const INDEX = "_app/tasks-index.json";

/// One tap as TaskBridge.run makes it: a boot, the verb (none for a bare refresh), Helpy's
/// refresh, the parses kept for the next tap. Returns the day Helpy published.
async function tap(memory, verb, path) {
  const { shim, bridge } = await bootTasks(memory);
  if (verb) await bridge[verb](path);
  assert.notEqual(await bridge.refresh(), null, "sidecarIndex.refresh() returned null");
  memory.rememberedFrontmatter = shim.rememberedFrontmatter();
  return JSON.parse(memory.read(INDEX)).day;
}

/// A Helpy CustomJS file's exports, evaluated as Helpy's ComponentLoader does.
function helpyExports(path) {
  const code = readFileSync(join(vault, "_app/CustomJS/src", path), "utf8").replace(/\/\/ EXPORTS_START[\s\S]*?\/\/ EXPORTS_END/g, "");
  return new Function(`const exports = {}; ${code} return exports;`)();
}

const jsyaml = (() => {
  const module = { exports: {} };
  new Function("module", "exports", readFileSync(join(vault, "_app/shared/external/js-yaml/dist/js-yaml.min.js"), "utf8"))(module, module.exports);
  return module.exports;
})();

const fieldsOf = (text) => jsyaml.load(text.slice(4, text.indexOf("\n---", 4)), { schema: jsyaml.CORE_SCHEMA });
const note = (fields) => `---\n${Object.entries(fields).map(([key, value]) => `${key}: ${JSON.stringify(value)}`).join("\n")}\n---\n`;
/// The value each kind of change FrontmatterChange (VaultHost.swift) writes sets; `other` it refuses.
const FRONTMATTER_VALUES = {
  text: ({ text }) => text,
  literal: ({ text }) => JSON.parse(text),
  null: () => null,
  list: ({ key, items }) => {
    assert.ok(Array.isArray(items) && items.every((item) => typeof item === "string"), `${key}: ${JSON.stringify(items)} is not a list of texts`);
    return items;
  },
};
const localDate = (date) => [date.getFullYear(), date.getMonth() + 1, date.getDate()].map((part) => String(part).padStart(2, "0")).join("-");
/// The lists of `day` that name the path.
const listsHolding = (day, path) => Object.keys(day).filter((list) => day[list].some((item) => (item.path ?? item) === path));

const morning = new RealDate(2026, 11, 2, 10, 0);

/// Her day on the vault's own `_app/`: a task of hers and an agent's, both for today, an event,
/// and the habit definitions the index also publishes.
function dayVault() {
  const { TASKS_PATH, TIME_ENTRY_PATH } = helpyExports("domain/task/task.config.js");
  const { EVENTS_PATH } = helpyExports("domain/calendar/calendar.config.js");
  const { CURRENT_PATH } = helpyExports("shared/config/journal.config.js");
  const today = localDate(morning);
  const herTask = `${TASKS_PATH}/her-task.md`;
  const agentTask = `${TASKS_PATH}/agent-task.md`;
  const memory = new MemoryVault(["_app"], {
    [herTask]: note({ type: "task", name: "Écrire", status: "todo", importance: 3, scheduled: today }),
    [agentTask]: note({ type: "task", name: "Relire", status: "todo", importance: 4, scheduled: today, agentEffort: "medium" }),
    [`${EVENTS_PATH}/dentiste.md`]: note({ type: "event", title: "Dentiste", start: `${today}T14:00`, end: `${today}T15:00`, allDay: false }),
    [CURRENT_PATH]: note({ habits: definitions.slice(0, 1) }),
  });
  memory.addFolder(TIME_ENTRY_PATH);
  const timeEntries = () => [...memory.written].filter(([path]) => parentOf(path) === TIME_ENTRY_PATH).map(([, { text }]) => fieldsOf(text));
  return { memory, herTask, agentTask, timeEntries, fields: (path) => fieldsOf(memory.read(path)) };
}

/// Every name a registry of the checkout exposes on window.customJS.
function exposedNames() {
  const registries = readdirSync(join(vault, "_app/CustomJS/src"), { recursive: true }).filter((path) => path.endsWith(".registry.js"));
  return new Set(registries.flatMap((path) => helpyExports(path).REGISTRY.filter((entry) => entry.expose).map((entry) => entry.name)));
}

// Every value Widget/Palette.swift mirrors, by its Swift name: the Helpy module under
// `.obsidian/sass/settings/` that declares it, and the Sass expression that reads it there.
// Palette.swift's label for each `$importance-palette` key it mirrors.
const IMPORTANCE_SLOTS = { base: "base", accent: "accent", face: "face", side: "side-b" };
const PALETTE_SOURCES = {
  ...Object.fromEntries([0, 1, 2, 3, 4, 5].map((i) => [`Palette.tones[${i}]`, ["colors-palette", `map.get($habit-tones, ${i})`]])),
  ...Object.fromEntries([0, 1, 2, 3, 4].flatMap((level) => Object.entries(IMPORTANCE_SLOTS).map(([label, slot]) =>
    [`Palette.importance[${level}].${label}`, ["colors-importance", `map.get($importance-palette, ${level}, ${slot})`]]))),
  "Palette.paper": ["colors-semantic", "light-dark($helpy-paper-light, $helpy-paper-dark)"],
  "Palette.ink": ["colors-semantic", "light-dark($helpy-ink-light, $helpy-ink-dark)"],
  "Palette.titleInk": ["tokens-figma.generated", "$neutrals-grey-500"],
  "Palette.mutedInk": ["colors-semantic", "light-dark($helpy-ink-muted-light, $helpy-ink-muted-dark)"],
  "Palette.hairline": ["colors-semantic", "light-dark($helpy-line-light, $helpy-line-dark)"],
  "Palette.nowLine": ["colors-semantic", "$helpy-rose"],
  "Palette.done": ["colors-semantic", "$helpy-teal"],
  "Palette.onDone": ["tokens-figma.generated", "$neutrals-light-100"],
  ...Object.fromEntries(["overdue", "fresh", "cool", "frost"].map((tier) =>
    [`Palette.Pill.${tier}`, ["colors-palette", `map.get($pill-variants, ${tier}, from) map.get($pill-variants, ${tier}, to)`]])),
  "Palette.AddButton.paint": ["colors-lavis", "$nav-add-paint"],
  "Palette.AddButton.paintDeep": ["colors-lavis", "$nav-add-paint-deep"],
  "Palette.AddButton.angle": ["colors-lavis", "$nav-add-angle"],
  "Palette.AddButton.pool": ["colors-lavis", "$nav-add-pool"],
  "Palette.AddButton.poolStrength": ["colors-lavis", "$wash-pool"],
  "Palette.AddButton.poolWidth": ["colors-lavis", "math.div($wash-pool-width, 1px)"],
  "Palette.AddButton.ink": ["colors-semantic", "$accent-highlight-text"],
  "Palette.Pill.soften": ["colors-palette", "$pill-tone-soften"],
  "Palette.Pill.angle": ["colors-palette", "$tone-angle"],
  "Palette.Pill.endAt": ["colors-palette", "$tone-end-at"],
  "Palette.Pill.ink": ["colors-palette", "$tone-ink"],
  "Palette.Choose.bandPaint": ["colors-lavis", "$note-now-paint"],
  "Palette.Choose.bandPale": ["colors-lavis", "$note-now-pale"],
  // The light half is the AnuPpuccin theme's red, which Helpy keeps (`$helpy-error-dark`'s note).
  "Palette.Choose.lateInk": ["colors-semantic", "light-dark(#a55095, $helpy-error-dark)"],
  "Palette.Choose.rankBadge": ["tokens-figma.generated", "$neutrals-grey-300"],
  "Palette.Choose.rankRule": ["tokens-figma.generated", "$neutrals-light-500"],
};
// Palette.swift's own colours, which copy nothing from Helpy.
const PALETTE_OWN = ["Palette.background", "Palette.failure"];

/// Every value Palette.swift declares, by qualified name: a colour as its hexes (light, then
/// dark), a number as itself. A list item takes its index, and its labelled fields their label.
function swiftPalette(source) {
  const values = new Map();
  const scopes = [];
  let depth = 0;
  let list = null;
  const qualified = (name) => [...scopes.map((scope) => scope.name), name].join(".");
  const hexes = (text) => [...text.matchAll(/0x([0-9A-Fa-f]{6})\b/g)].map(([, hex]) => `#${hex.toLowerCase()}`);
  for (const line of source.split("\n")) {
    const declaration = line.match(/static let (\w+)(?::[^=]*)? = (.+)$/);
    if (list && /^\s*\]/.test(line)) list = null;
    else if (list && line.includes("0x")) {
      const fields = [...line.matchAll(/(\w+): 0x([0-9A-Fa-f]{6})\b/g)].filter(([, label]) => !["hex", "light", "dark"].includes(label));
      if (fields.length) for (const [, label, hex] of fields) values.set(`${list.name}[${list.index}].${label}`, [`#${hex.toLowerCase()}`]);
      else values.set(`${list.name}[${list.index}]`, hexes(line));
      list.index += 1;
    } else if (declaration?.[2] === "[") list = { name: qualified(declaration[1]), index: 0 };
    else if (declaration) values.set(qualified(declaration[1]), /^[\d.]+$/.test(declaration[2]) ? Number(declaration[2]) : hexes(declaration[2]));
    depth += (line.match(/\{/g) ?? []).length - (line.match(/\}/g) ?? []).length;
    const type = line.match(/^\s*(?:enum|struct) (\w+)/);
    if (type) scopes.push({ name: type[1], depth });
    while (scopes.length && depth < scopes.at(-1).depth) scopes.pop();
  }
  return values;
}

/// A compiled CSS value in Palette.swift's terms. Sass writes a mixed colour as `rgb()` with
/// fractional channels, which the browser rounds.
function paletteValue(css) {
  const colours = [...css.matchAll(/#[0-9a-f]{6}\b|rgba?\(([^)]*)\)/gi)].map(([match, channels]) => {
    if (!channels) return match.toLowerCase();
    const [r, g, b, alpha] = channels.split(",").map(Number.parseFloat);
    const hex = `#${[r, g, b].map((channel) => Math.round(channel).toString(16).padStart(2, "0")).join("")}`;
    return alpha === undefined || alpha === 1 ? hex : `${hex} at ${alpha}`;
  });
  if (colours.length) return colours;
  const number = css.match(/^(-?[\d.]+)(%|deg)?$/);
  assert.ok(number, `unreadable Sass value ${css}`);
  return number[2] === "%" ? Number(number[1]) / 100 : Number(number[1]);
}

/// Compiles every PALETTE_SOURCES expression with the Helpy checkout's own Sass.
function helpyPalette() {
  const sass = createRequire(join(vault, "../package.json"))("sass");
  const entries = Object.entries(PALETTE_SOURCES);
  const modules = [...new Set(entries.map(([, [module]]) => module))];
  const sheet = [
    `@use "sass:map";`,
    `@use "sass:math";`,
    ...modules.map((module, i) => `@use "settings/${module}" as m${i};`),
    ":root {",
    ...entries.map(([, [module, expression]], i) => `--mirror-${i}: #{${expression.replace(/\$/g, () => `m${modules.indexOf(module)}.$`)}};`),
    "}",
  ].join("\n");
  const { css } = sass.compileString(sheet, { loadPaths: [join(vault, ".obsidian/sass")] });
  return new Map(entries.map(([name], i) => [name, paletteValue(css.match(new RegExp(`--mirror-${i}:\\s*([^;]+);`))[1].replace(/\s+/g, " ").trim())]));
}

const wednesdayNight = new RealDate(2026, 11, 2, 23, 30);
const cases = {
  "daily counts today, weekly sums Monday to today": async () => {
    const { action } = await bootAt(wednesdayNight, { 0: { reading: 1, stretch: 1 }, [-2]: { reading: 2, stretch: 1 } });
    assert.deepEqual(await action.getProgress(), { reading: 1, stretch: 2, cards: 0 });
  },
  "a late day start reads yesterday's note before its hour": async () => {
    const { action } = await bootAt(new RealDate(2026, 11, 2, 2, 0), { [-1]: { cards: 1 }, 0: {} });
    assert.equal((await action.getProgress()).cards, 1);
  },
  "a daily bump wraps at the goal": async () => {
    const { action, notes, todayPath } = await bootAt(wednesdayNight, { 0: { reading: 2 } });
    await action.increment("reading");
    assert.equal(notes.get(todayPath).reading, 0);
    await action.increment("reading");
    assert.equal(notes.get(todayPath).reading, 1);
  },
  "a weekly bump toggles today": async () => {
    const { action, notes, todayPath } = await bootAt(wednesdayNight, { 0: {} });
    await action.increment("stretch");
    assert.equal(notes.get(todayPath).stretch, 1);
    await action.increment("stretch");
    assert.equal(notes.get(todayPath).stretch, 0);
  },
  "automatic, unknown and note-less bumps are refused": async () => {
    const { action } = await bootAt(wednesdayNight, {});
    await assert.rejects(action.increment("cards"), /automatique/);
    await assert.rejects(action.increment("yoga"), /inconnue/);
    await assert.rejects(action.increment("reading"), /Note du jour introuvable/);
  },
  "a start opens Helpy's chrono and moves her task from next to running": async () => {
    const day = dayVault();
    frozenNow = morning;
    const before = await tap(day.memory);
    assert.ok(listsHolding(before, day.herTask).includes("next") && !listsHolding(before, day.herTask).includes("running"), `before: ${listsHolding(before, day.herTask)}`);
    const after = await tap(day.memory, "start", day.herTask);
    assert.equal(day.fields(day.herTask).status, "doing");
    assert.deepEqual(day.timeEntries().map((entry) => entry.prevStatus), ["todo"]);
    assert.ok(listsHolding(after, day.herTask).includes("running") && !listsHolding(after, day.herTask).includes("next"), `after: ${listsHolding(after, day.herTask)}`);
  },
  "a stop closes the entry and puts her task back in next": async () => {
    const day = dayVault();
    frozenNow = morning;
    await tap(day.memory, "start", day.herTask);
    frozenNow = new RealDate(morning.getTime() + 25 * 60_000);
    const after = await tap(day.memory, "stop", day.herTask);
    const [entry] = day.timeEntries();
    assert.ok(entry.end && entry.duration, `entry: end ${entry.end}, duration ${entry.duration}`);
    assert.equal(day.fields(day.herTask).status, "todo");
    assert.ok(listsHolding(after, day.herTask).includes("next") && !listsHolding(after, day.herTask).includes("running"), `after: ${listsHolding(after, day.herTask)}`);
  },
  "a done completes her running task and takes it out of her day": async () => {
    const day = dayVault();
    frozenNow = morning;
    await tap(day.memory, "start", day.herTask);
    frozenNow = new RealDate(morning.getTime() + 25 * 60_000);
    const after = await tap(day.memory, "complete", day.herTask);
    const { status, completedDate } = day.fields(day.herTask);
    assert.ok(status === "done" && completedDate, `status ${status}, completedDate ${completedDate}`);
    assert.deepEqual(listsHolding(after, day.herTask), []);
  },
  "a done on her running weekly task rolls it to next week, never done": async () => {
    const day = dayVault();
    const weekly = `${parentOf(day.herTask)}/weekly-task.md`;
    const today = localDate(morning);
    day.memory.add(weekly, note({
      type: "task", name: "Lessive", status: "todo", importance: 4, scheduled: today,
      recurrence: "FREQ=WEEKLY;BYDAY=WE", recurrence_anchor: "scheduled", complete_instances: "2026-11-25",
    }));
    frozenNow = morning;
    await tap(day.memory, "start", weekly);
    frozenNow = new RealDate(morning.getTime() + 25 * 60_000);
    const after = await tap(day.memory, "complete", weekly);
    const { status, scheduled, complete_instances: instances } = day.fields(weekly);
    assert.equal(status, "todo");
    assert.equal(scheduled, localDate(new RealDate(morning.getFullYear(), morning.getMonth(), morning.getDate() + 7)));
    assert.deepEqual(instances, ["2026-11-25", today]);
    const done = day.memory.frontmatterChanges.filter((change) => change.path === weekly && change.key === "status" && change.text === "done");
    assert.deepEqual(done, [], "status went done");
    const entries = day.timeEntries();
    assert.ok(entries.length === 1 && entries[0].end, `its chrono: ${JSON.stringify(entries)}`);
    assert.deepEqual(listsHolding(after, weekly), []);
  },
  "a task she set doing by hand stands still in her « en cours », starts once, then is refused": async () => {
    const day = dayVault();
    const lessive = `${parentOf(day.herTask)}/lessive.md`;
    day.memory.add(lessive, note({ type: "task", name: "Lessive", status: "doing", scheduled: localDate(morning) }));
    frozenNow = morning;
    const enCoursItem = (published) => published.enCours.find((item) => item.path === lessive);
    const before = await tap(day.memory);
    const standing = enCoursItem(before);
    assert.ok(standing && !standing.isChronoOpen && standing.workedMinutes === null, `before: ${JSON.stringify(standing)}`);
    assert.ok(Number.isInteger(standing.importance) && standing.importance >= 0 && standing.importance <= 4,
      `a note without importance tints at ${standing.importance}, outside Palette.importance`);
    assert.ok(!before.running.includes(lessive), `before, running: ${before.running}`);
    const after = await tap(day.memory, "start", lessive);
    assert.ok(enCoursItem(after)?.isChronoOpen && after.running.includes(lessive), `after: ${JSON.stringify(enCoursItem(after))}, running ${after.running}`);
    await assert.rejects(tap(day.memory, "start", lessive), /déjà en cours/);
  },
  "a refresh alone republishes her day after midnight": async () => {
    const day = dayVault();
    const publishedToday = () => JSON.parse(day.memory.read(INDEX)).today;
    const yesterday = new RealDate(morning.getTime() - 24 * 60 * 60_000);
    frozenNow = yesterday;
    await tap(day.memory);
    assert.equal(publishedToday(), localDate(yesterday));
    frozenNow = morning;
    const after = await tap(day.memory);
    assert.equal(publishedToday(), localDate(morning));
    assert.ok(listsHolding(after, day.herTask).includes("next"), `her task: ${listsHolding(after, day.herTask)}`);
  },
  "an agent task is never in her day, even with its chrono running": async () => {
    const day = dayVault();
    frozenNow = morning;
    for (const verb of [undefined, "start"]) {
      const after = await tap(day.memory, verb, day.agentTask);
      assert.deepEqual(listsHolding(after, day.agentTask), [], `after ${verb ?? "a refresh"}`);
      assert.ok(listsHolding(after, day.herTask).includes("next"), `her task after ${verb ?? "a refresh"}: ${listsHolding(after, day.herTask)}`);
    }
  },
  "every service Helpy's booted code reaches through window.customJS is booted": async () => {
    const day = dayVault();
    frozenNow = morning;
    const { context } = await bootTasks(day.memory);
    const booted = new Set(Object.getOwnPropertyNames(context.customJS));
    const exposed = exposedNames();
    const missing = new Set();
    for (const path of day.memory.readPaths) {
      if (!path.startsWith("_app/CustomJS/src/") || !path.endsWith(".js") || path.endsWith(".registry.js")) continue;
      const code = readFileSync(join(vault, path), "utf8").replace(/\/\*[\s\S]*?\*\/|\/\/.*$/gm, "");
      // `customJS.name`, or Formatting's `#service("name")` over `customJS?.[name]`.
      for (const [, member, service] of code.matchAll(/customJS\??\.(\w+)|#service\("(\w+)"\)/g)) {
        const name = member ?? service;
        if (exposed.has(name) && !booted.has(name)) missing.add(`${name} (${path})`);
      }
    }
    assert.ok(missing.size === 0, `Helpy's registries do not plan, for TaskBridge's two services: ${[...missing].join(", ")}`);
  },
  "Palette.swift matches Helpy's SCSS": async () => {
    const swift = swiftPalette(readFileSync(join(repo, "Widget/Palette.swift"), "utf8"));
    const helpy = helpyPalette();
    const drift = [];
    for (const [name, [module, expression]] of Object.entries(PALETTE_SOURCES)) {
      if (!swift.has(name)) drift.push(`${name}: not in Palette.swift`);
      else if (JSON.stringify(swift.get(name)) !== JSON.stringify(helpy.get(name))) {
        drift.push(`${name}: Palette.swift ${swift.get(name)}, Helpy ${helpy.get(name)} (_${module}.scss: ${expression})`);
      }
    }
    for (const name of swift.keys()) {
      if (!(name in PALETTE_SOURCES) && !PALETTE_OWN.includes(name)) drift.push(`${name}: no Helpy source in PALETTE_SOURCES`);
    }
    assert.ok(drift.length === 0, drift.join("\n  "));
  },
};

// A tap must fit in an iOS widget extension, whose JavaScriptCore has no JIT, and whose memory
// iOS caps at about 30 MB for the whole extension: over it, iOS kills the extension, which then
// writes no failure banner.
const JITLESS_BUDGET_MS = 5000;
const HEAP_BUDGET_MB = 30;

/// A MemoryVault that notes the V8 heap at each read and stat, so a tap's highest point is seen.
class HeapSampledVault extends MemoryVault {
  peakHeap = 0;

  read(path) {
    this.#sample();
    return super.read(path);
  }

  stat(path) {
    this.#sample();
    return super.stat(path);
  }

  #sample() {
    this.peakHeap = Math.max(this.peakHeap, process.memoryUsage().heapUsed);
  }
}

/// Every note of the vault, and a task of today to start.
function probeVault(Vault) {
  const probe = `${helpyExports("domain/task/task.config.js").TASKS_PATH}/00000000-bridge-timing-probe.md`;
  const memory = new Vault([""], { [probe]: note({ type: "task", name: "Sonde du pont", status: "todo", scheduled: localDate(frozenNow) }) });
  return { memory, probe };
}

/// A boot, a start and a refresh, as one tap runs them.
async function tapProbe({ memory, probe }) {
  const { bridge } = await bootTasks(memory);
  await bridge.start(probe);
  assert.notEqual(await bridge.refresh(), null, "sidecarIndex.refresh() returned null");
  return memory;
}

/// How far a tap grows V8's heap above where it starts, in MB. JavaScriptCore's footprint is not
/// V8's, so this is a proxy for the extension's memory, never its measure.
async function heapGrowthMB() {
  globalThis.gc?.();
  const before = process.memoryUsage().heapUsed;
  const { peakHeap } = await tapProbe(probeVault(HeapSampledVault));
  return (Math.max(peakHeap, process.memoryUsage().heapUsed) - before) / 2 ** 20;
}

const timingCases = {
  "a boot, a start and a refresh over every note, without a JIT, in the extension's memory": async () => {
    assert.ok(process.execArgv.includes("--jitless"), "--timing measures what the iPhone runs: node --jitless scripts/check-helpy-bridge.mjs --timing");
    frozenNow = new RealDate();
    const startedAt = performance.now();
    const memory = await tapProbe(probeVault(MemoryVault));
    const ms = Math.round(performance.now() - startedAt);
    const notes = Object.keys(JSON.parse(memory.markdownFiles())).length;
    const heapMB = await heapGrowthMB();
    const heap = `V8 heap +${heapMB.toFixed(1)} MB at its peak${globalThis.gc ? "" : " (no --expose-gc: the baseline was not collected first)"}, a proxy for JavaScriptCore's`;
    assert.ok(ms < JITLESS_BUDGET_MS, `${notes} notes: ${ms} ms, over the ${JITLESS_BUDGET_MS} ms budget`);
    assert.ok(heapMB < HEAP_BUDGET_MB, `${notes} notes: ${heap}, over the extension's ${HEAP_BUDGET_MB} MB`);
    return `${notes} notes, ${ms} ms (budget ${JITLESS_BUDGET_MS} ms); ${heap} (budget ${HEAP_BUDGET_MB} MB)`;
  },
};

const run = isTiming ? timingCases : cases;
let failures = 0;
for (const [name, check] of Object.entries(run)) {
  try {
    const detail = await check();
    console.log(`✓ ${name}${detail ? `: ${detail}` : ""}`);
  } catch (error) {
    failures += 1;
    console.log(`✗ ${name}\n  ${error.message}`);
  }
}
console.log(`${Object.keys(run).length - failures}/${Object.keys(run).length} against ${vault}`);
process.exit(failures ? 1 : 0);
