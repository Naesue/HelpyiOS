#!/usr/bin/env node
// Runs HelpyCore's bridges against a real Helpy checkout's `_app/helpy-ios-bridge.js`, the way
// the iPhone runs them in JavaScriptCore. It catches the breaks the Swift tests cannot see,
// since they use a stand-in bundle: a renamed bridge function, a member of Obsidian's `app` the
// iPhone does not provide, a changed adapter port, a reach for window.customJS, which the
// iPhone never has. HabitBridge and TaskFieldBridge run as is; TaskBridge and ReminderBridge
// run over ObsidianApp's shim in a bare context (no console, timers, crypto or window, like
// JavaScriptCore).
// It also compiles the SCSS that Widget/Palette.swift mirrors and names every colour that
// drifted.
//
// Usage: node scripts/check-helpy-bridge.mjs [path/to/Helpy/vault]   (default ../Helpy/vault)
//        node --jitless scripts/check-helpy-bridge.mjs --timing [path/to/Helpy/vault]
//   --timing runs only the budget case: a boot, a start and a refresh over every note of
//   the vault, without a JIT, as an iOS widget extension runs them.
// Notes live in memory; the Helpy checkout is only read.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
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
const bootHabitAction = new Function(`return ${marked("HabitBridge.swift", "BRIDGE")}`)();
const bootTaskFieldRules = new Function(`return ${marked("TaskFieldBridge.swift", "BRIDGE")}`)();
const obsidianApp = marked("ObsidianApp.swift", "OBSIDIAN");
const obsidianBridge = marked("TaskBridge.swift", "BRIDGE");

const definitions = [
  { name: "reading", icon: "📖", count: 2, frequency: "daily" },
  { name: "stretch", icon: "🧘", count: 2, frequency: "weekly" },
  { name: "cards", icon: "🃏", count: 1, auto: true, day_start_hour: 4 },
  { name: "anki", icon: "🇰🇷", count: 1, auto: true, day_start_hour: 4 },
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
/// A note is its `habits:` map, handed to Helpy as frontmatter text, as HabitHost reads a note.
async function bootAt(now, notesByDay) {
  frozenNow = now;
  const notes = new Map();
  const host = {
    sidecar: JSON.stringify({ schema: 2, habits: { definitions, progress: {} } }),
    read: (path) => (notes.has(path) ? `---\n${jsyaml.dump({ habits: notes.get(path) })}---\n` : readFileSync(join(vault, path), "utf8")),
    exists: (path) => notes.has(path),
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
  windowReaches = [];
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

  read(path) {
    this.readPaths.add(path);
    if (this.written.has(path)) return this.written.get(path).text;
    assert.ok(this.isOnDisk(path), `${path}: no such file`);
    return readFileSync(join(vault, path), "utf8");
  }

  readIfPresent(path) {
    this.readPaths.add(path);
    if (this.written.has(path)) return this.written.get(path).text;
    if (!this.isOnDisk(path) || !existsSync(join(vault, path))) return null;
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
      for (const entry of readdirSync(join(vault, path), { withFileTypes: true })) children.set(path ? `${path}/${entry.name}` : entry.name, entry.isDirectory());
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
        if (entry.isDirectory()) walk(path);
        else if (path.endsWith(".md")) notes[path.normalize("NFC")] = this.statOf(path);
      }
    };
    for (const root of this.roots) walk(root);
    for (const path of this.written.keys()) if (path.endsWith(".md")) notes[path] = this.statOf(path);
    return JSON.stringify(notes);
  }

  /// Stands in for Frontmatter.swift (FrontmatterTests): one line per changed one-line key, a
  /// list of one-line values in place of the key's whole value, and any other value, or a
  /// one-line value over a list, a map or a block, refused as the iPhone refuses it.
  setFrontmatter(path, changes) {
    const lines = this.read(path).split("\n");
    assert.equal(lines[0], "---", `${path}: no frontmatter`);
    const isContinuation = (line) => /^([ \t]|-$|- )/.test(line);
    for (const { key, kind, text, items } of JSON.parse(changes)) {
      const end = lines.indexOf("---", 1);
      const at = lines.findIndex((line, i) => i > 0 && i < end && (line === `${key}:` || line.startsWith(`${key}: `)));
      // Past the value's list items and indented lines, short of the blank lines after them:
      // Frontmatter.valueEnd's rule (FrontmatterTests' list spread over blank lines).
      let valueEnd = at + 1;
      for (let next; at >= 0 && (next = lines.findIndex((line, i) => i >= valueEnd && i < end && line.trim())) >= 0 && isContinuation(lines[next]);) valueEnd = next + 1;
      const scalar = (item) => (item.kind === "null" ? "null" : item.kind === "text" ? JSON.stringify(item.text) : item.text);
      assert.ok(kind !== "other", `${path}: ${key} is a map or a list holding one, which the iPhone does not write`);
      if (kind === "list") {
        const value = at < 0 ? "" : lines[at].slice(key.length + 1).trim();
        const isClosedQuote = value.length > 1 && /^(".*"|'.*')$/.test(value);
        const isOneLine = valueEnd === at + 1 && (!/^["'|>[{&*!%@`]/.test(value) || isClosedQuote || /^\[.*\]$/.test(value));
        assert.ok(at < 0 || !value || isOneLine, `${path}: ${key} holds a shape a list cannot replace, which the iPhone refuses`);
        const written = items.length ? [`${key}:`, ...items.map((item) => `  - ${scalar(item)}`)] : [`${key}: []`];
        if (at < 0) lines.splice(end, 0, ...written);
        else lines.splice(at, valueEnd - at, ...written);
        continue;
      }
      const isOneLine = at < 0 || !(valueEnd > at + 1 || /^[|>[{&*!%@`]/.test(lines[at].slice(key.length + 1).trim()));
      assert.ok(isOneLine, `${path}: ${key} is not a one-line value, which the iPhone does not write`);
      const line = kind === "null" ? `${key}:` : `${key}: ${scalar({ kind, text })}`;
      if (kind === "remove") lines.splice(at, at < 0 ? 0 : 1);
      else if (at < 0) lines.splice(end, 0, line);
      else lines[at] = line;
    }
    this.write(path, lines.join("\n"));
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

const bundleSource = readFileSync(join(vault, "_app/helpy-ios-bridge.js"), "utf8");
const bundleLines = bundleSource.split("\n");

/// The bundle's text where its code reached for `window`, read off the getter's caller frame:
/// `window?.customJS…` for a member, `typeof window…` for a feature test.
function windowReachIn(stack) {
  const frame = stack.split("\n")[2].trim();
  const [, line, column] = frame.match(/<anonymous>:(\d+):(\d+)\)?$/) ?? [];
  return line ? bundleLines[line - 1].slice(column - 1, Number(column) + 40) : frame;
}

/// Boots one of Helpy's bridges as TaskBridge.boot does: ObsidianApp's shim over the vault,
/// then the bridge, in a context with none of Node's globals. `window` stays undefined, as in
/// JavaScriptCore, and each reach for it is kept in `memory.windowReaches`.
async function bootObsidianBridge(memory, bridgeName) {
  const sandbox = { Date };
  Object.defineProperty(sandbox, "window", {
    get() {
      memory.windowReaches.push(windowReachIn(new Error().stack));
      return undefined;
    },
  });
  const context = vm.createContext(sandbox);
  const shim = vm.runInContext(`(${obsidianApp})`, context)(memory);
  const bridge = await vm.runInContext(`(${obsidianBridge})`, context)(shim, memory.platform, bridgeName);
  return { context, shim, bridge };
}

/// One tap as TaskBridge.run makes it: a boot, the verb (none for a bare refresh), Helpy's
/// refresh, the parses kept for the next tap. Returns the day Helpy published.
async function tap(memory, verb, path) {
  const { shim, bridge } = await bootObsidianBridge(memory, "createTaskBridge");
  if (verb) await bridge[verb](path);
  assert.notEqual(await bridge.refresh(), null, "sidecarIndex.refresh() returned null");
  memory.rememberedFrontmatter = shim.rememberedFrontmatter();
  return JSON.parse(memory.read(INDEX)).day;
}

/// A module of the Helpy checkout's `src/`, the sources its bundle is built from.
const helpyModule = (path) => import(pathToFileURL(join(vault, "../src", path)).href);
const { TASKS_PATH, TIME_ENTRY_PATH } = await helpyModule("domains/task/task.config.js");
const { EVENTS_PATH } = await helpyModule("domains/calendar/calendar.config.js");
const { CURRENT_PATH } = (await helpyModule("shared/journal.config.js")).JOURNAL_CONFIG;
/// Where that checkout publishes its index: its own SidecarFile owns the path, so the check follows a move.
const { PATH: INDEX } = (await helpyModule("domains/sidecar/SidecarFile.js")).SidecarFile;
assert.equal(typeof INDEX, "string", "SidecarFile.PATH of the Helpy checkout is not a path");

/// The js-yaml Helpy's bundle carries, which ObsidianApp parses with.
const jsyaml = (() => {
  const context = vm.createContext({});
  vm.runInContext(bundleSource, context);
  return context.HelpyIOSBridge.yaml;
})();

const fieldsOf = (text) => jsyaml.load(text.slice(4, text.indexOf("\n---", 4)), { schema: jsyaml.CORE_SCHEMA });
const note = (fields) => `---\n${Object.entries(fields).map(([key, value]) => `${key}: ${JSON.stringify(value)}`).join("\n")}\n---\n`;
const localDate = (date) => [date.getFullYear(), date.getMonth() + 1, date.getDate()].map((part) => String(part).padStart(2, "0")).join("-");
/// The lists of `day` that name the path.
const listsHolding = (day, path) => Object.keys(day).filter((list) => day[list].some((item) => (item.path ?? item) === path));

const morning = new RealDate(2026, 11, 2, 10, 0);

/// Her day on the vault's own `_app/`: a task of hers and an agent's, both for today, an event,
/// and the habit definitions the index also publishes.
function dayVault() {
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

/// One sync's diff as ReminderBridge.diff asks for it: a boot, Helpy's diff of the phone's list
/// (JSON both ways, as in Swift), the parses kept for the next boot.
async function reminderDiff(memory, listed, seenUuids = []) {
  const { shim, bridge } = await bootObsidianBridge(memory, "createReminderBridge");
  const changes = JSON.parse(JSON.stringify(await bridge.diff(JSON.parse(JSON.stringify(listed)), "phone", JSON.parse(JSON.stringify(seenUuids)))));
  memory.rememberedFrontmatter = shim.rememberedFrontmatter();
  return changes;
}

const LOCAL_MOMENT = /^\d{4}-\d\d-\d\dT\d\d:\d\d$/;

/// Every field ReminderBridge.swift decodes, in the shape it decodes: a change is lost, or
/// fails the phone's sync, when Helpy renames or retypes one.
function assertPhoneDecodes(changes) {
  const lists = ["creates", "updates", "restamps", "removals", "completions", "urgentToCreate", "errors", "seenUuids"];
  assert.deepEqual(lists.filter((list) => !Array.isArray(changes[list])), [], `not lists in ${JSON.stringify(changes)}`);
  assert.ok(changes.seenUuids.every((uuid) => typeof uuid === "string"), `bad seenUuids: ${JSON.stringify(changes.seenUuids)}`);
  const wanted = [...changes.creates, ...changes.urgentToCreate, ...changes.updates.map((update) => update.reminder)];
  for (const reminder of wanted) {
    const shape = ["uuid", "path", "title", "date", "notes"].every((field) => typeof reminder[field] === "string")
      && (reminder.time === null || typeof reminder.time === "string")
      && Array.isArray(reminder.alarms) && reminder.alarms.every((alarm) => LOCAL_MOMENT.test(alarm));
    assert.ok(shape, `a reminder ReminderBridge.swift cannot read: ${JSON.stringify(reminder)}`);
  }
  for (const { id } of [...changes.updates, ...changes.removals]) assert.equal(typeof id, "string", "an update or removal without its id");
  for (const { uuid } of changes.removals) assert.equal(typeof uuid, "string", "a removal without its task's uuid");
  for (const restamp of changes.restamps) {
    const shape = ["id", "uuid", "slot", "notes"].every((field) => typeof restamp[field] === "string");
    assert.ok(shape, `a restamp ReminderBridge.swift cannot read: ${JSON.stringify(restamp)}`);
  }
  for (const { path } of changes.completions) assert.equal(typeof path, "string", "a completion without its path");
  for (const error of changes.errors) {
    const shape = ["uuid", "path", "why"].every((field) => typeof error[field] === "string");
    assert.ok(shape, `an error ReminderBridge.swift cannot read: ${JSON.stringify(error)}`);
  }
}

const rappel = (offset, isUrgent = false) => ({ type: "relative", relatedTo: "scheduled", offset, ...(isUrgent ? { urgent: true } : {}) });

// Every value Widget/Palette.swift mirrors, by its Swift name: the Helpy module under
// `.obsidian/sass/settings/` that declares it, and the Sass expression that reads it there.
const IMPORTANCE_SLOTS = ["base", "accent", "face"];
const PALETTE_SOURCES = {
  ...Object.fromEntries([0, 1, 2, 3, 4, 5].map((i) => [`Palette.tones[${i}]`, ["colors-palette", `map.get($habit-tones, ${i})`]])),
  ...Object.fromEntries([0, 1, 2, 3, 4].flatMap((level) => IMPORTANCE_SLOTS.map((slot) =>
    [`Palette.importance[${level}].${slot}`, ["colors-importance", `map.get($importance-palette, ${level}, ${slot})`]]))),
  "Palette.paper": ["colors-semantic", "light-dark($helpy-paper-light, $helpy-paper-dark)"],
  "Palette.ink": ["colors-semantic", "light-dark($helpy-ink-light, $helpy-ink-dark)"],
  "Palette.titleInk": ["tokens-figma.generated", "$neutrals-grey-500"],
  "Palette.mutedInk": ["colors-semantic", "$helpy-ink-muted-light"],
  "Palette.hairline": ["colors-semantic", "light-dark($helpy-line-light, $helpy-line-dark)"],
  "Palette.nowLine": ["colors-semantic", "$helpy-rose"],
  "Palette.OverduePill.from": ["colors-palette", "map.get($pill-variants, overdue, from)"],
  "Palette.OverduePill.to": ["colors-palette", "map.get($pill-variants, overdue, to)"],
  "Palette.OverduePill.soften": ["colors-palette", "$pill-tone-soften"],
  "Palette.OverduePill.angle": ["colors-palette", "$tone-angle"],
  "Palette.OverduePill.endAt": ["colors-palette", "$tone-end-at"],
  "Palette.OverduePill.ink": ["colors-palette", "$tone-ink"],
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
    assert.deepEqual(await action.getProgress(), { reading: 1, stretch: 2, cards: 0, anki: 0 });
  },
  "Anki's study record counts as the half it means": async () => {
    const { action } = await bootAt(wednesdayNight, { 0: { anki: { version: 1, reviewCount: 581, remainingCount: 24 } } });
    assert.equal((await action.getProgress()).anki, 0.5);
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
  "a tap asks Helpy which habit it fills itself": async () => {
    const { action } = await bootAt(wednesdayNight, {});
    assert.equal(await action.isAutomatic("cards"), true);
    assert.equal(await action.isAutomatic("reading"), false);
    await assert.rejects(action.isAutomatic("yoga"), /inconnue/);
  },
  "automatic, unknown and note-less bumps are refused": async () => {
    const { action } = await bootAt(wednesdayNight, {});
    await assert.rejects(action.increment("cards"), /automatique/);
    await assert.rejects(action.increment("yoga"), /inconnue/);
    await assert.rejects(action.increment("reading"), /Note du jour introuvable/);
  },
  "a tile's tint is Helpy's importance, a note without one included": async () => {
    const fields = await bootTaskFieldRules({ read: (path) => readFileSync(join(vault, path), "utf8") });
    assert.equal(await fields.importance(JSON.stringify({ importance: 3 })), 3);
    const missing = await fields.importance("{}");
    assert.ok(Number.isInteger(missing) && missing >= 0 && missing <= 4, `a note without importance: ${missing}, outside Palette.importance`);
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
  "a done on a recurring task adds the instance to its list and moves it out of her day": async () => {
    const day = dayVault();
    frozenNow = morning;
    const today = localDate(morning);
    const recurring = `${TASKS_PATH}/recurring-task.md`;
    day.memory.add(recurring, [
      "---", `scheduled: ${today}`, "recurrence: DTSTART:20260327;FREQ=DAILY;INTERVAL=3", "recurrence_anchor: completion",
      "complete_instances:", "  - 2026-03-17", "  - 2026-12-04", "type: task", "skipped_instances:", "  - 2026-11-26",
      "status: todo", "importance: 3", "name: Laver cheveux", "tags: []", "---", "",
    ].join("\n"));
    const after = await tap(day.memory, "complete", recurring);
    const fields = day.fields(recurring);
    assert.deepEqual([...fields.complete_instances], ["2026-03-17", "2026-12-04", today]);
    assert.deepEqual([...fields.skipped_instances], ["2026-11-26"]);
    assert.ok(fields.scheduled > today, `scheduled ${fields.scheduled}`);
    assert.deepEqual(listsHolding(after, recurring), []);
  },
  "a refresh past midnight publishes the new day, the task left undone late": async () => {
    const day = dayVault();
    frozenNow = morning;
    await tap(day.memory);
    frozenNow = new RealDate(2026, 11, 3, 0, 1);
    const after = await tap(day.memory);
    assert.equal(JSON.parse(day.memory.read(INDEX)).today, localDate(frozenNow));
    assert.ok(listsHolding(after, day.herTask).includes("late"), `her task: ${listsHolding(after, day.herTask)}`);
  },
  "a spanning task of hers is in continue, the list HelpyDay reads": async () => {
    const day = dayVault();
    frozenNow = morning;
    const spanning = `${TASKS_PATH}/spanning-task.md`;
    day.memory.add(spanning, note({
      type: "task", name: "Ranger", status: "todo", importance: 2,
      scheduled: localDate(new RealDate(2026, 11, 1)), due: localDate(new RealDate(2026, 11, 5)),
    }));
    const lists = listsHolding(await tap(day.memory), spanning);
    assert.ok(lists.includes("continue") && !lists.includes("noHour") && !lists.includes("late"), `lists: ${lists}`);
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
  "the bridge never reaches window.customJS": async () => {
    const day = dayVault();
    frozenNow = morning;
    for (const verb of [undefined, "start", "stop", "complete"]) await tap(day.memory, verb, day.herTask);
    assert.deepEqual(day.memory.windowReaches.filter((text) => /^window\s*\??\.\s*customJS/.test(text)), [], "window.customJS reached");
    assert.deepEqual([...day.memory.readPaths].filter((path) => path.startsWith("_app/helpy-plugin/") || path.startsWith("_app/datacore-build/")), [], "service code read (_app/helpy-plugin/ or _app/datacore-build/)");
  },
  "the reminder diff gives the phone one reminder per task, the Shortcut its urgent rappels, a tick its task": async () => {
    frozenNow = morning;
    const today = localDate(morning);
    const task = `${TASKS_PATH}/rappel-task.md`;
    const memory = new MemoryVault(["_app"], {
      [task]: note({
        type: "task", name: "Écrire", status: "todo", scheduled: `${today}T14:00`, dateModified: "2026-12-02T08:00:00.000Z",
        reminders: [rappel("PT0M"), rappel("-PT15M"), rappel("-PT1H", true)],
      }),
    });
    const empty = await reminderDiff(memory, []);
    assertPhoneDecodes(empty);
    assert.deepEqual(empty.creates.map(({ path, title, date, time, alarms }) => ({ path, title, date, time, alarms })), [
      { path: task, title: "Écrire", date: today, time: "14:00", alarms: [`${today}T13:45`, `${today}T14:00`] },
    ]);
    assert.deepEqual(empty.urgentToCreate.map(({ date, time }) => ({ date, time })), [{ date: today, time: "13:00" }]);
    const ticked = await reminderDiff(memory, [
      { id: "ticked", notes: empty.creates[0].notes, isCompleted: true },
      { id: "pc-only", notes: "helpy:made-on-pc:normal:0:00000000", isCompleted: false },
      { id: "deleted-here", notes: "helpy:deleted-on-phone:normal:0:00000000", isCompleted: false },
    ], ["deleted-on-phone"]);
    assertPhoneDecodes(ticked);
    assert.deepEqual(ticked.completions.map(({ path }) => path), [task]);
    assert.deepEqual(ticked.removals, [{ id: "deleted-here", uuid: "deleted-on-phone", slot: "normal" }]);
    assert.deepEqual(ticked.seenUuids, ["deleted-on-phone", "rappel-task"]);
    assert.deepEqual(memory.windowReaches.filter((text) => /^window\s*\??\.\s*customJS/.test(text)), [], "window.customJS reached");
  },
  "a task edit that leaves its rappels alone restamps its reminder in place, her notes kept": async () => {
    frozenNow = morning;
    const today = localDate(morning);
    const task = `${TASKS_PATH}/rappel restamp task.md`;
    const fields = { type: "task", name: "Écrire", status: "todo", scheduled: `${today}T14:00`, reminders: [rappel("-PT15M")] };
    const memory = new MemoryVault(["_app"], { [task]: note({ ...fields, dateModified: "2026-12-02T08:00:00.000Z" }) });
    const [created] = (await reminderDiff(memory, [])).creates;
    memory.add(task, note({ ...fields, dateModified: "2026-12-02T09:00:00.000Z" }));
    const listed = { id: "r1", notes: `Apporter le stylo\n${created.notes}`, isCompleted: false };
    const changes = await reminderDiff(memory, [listed]);
    assertPhoneDecodes(changes);
    const keyLine = `helpy:rappel restamp task:normal:${RealDate.parse("2026-12-02T09:00:00.000Z")}:${created.notes.split(":").at(-1)}`;
    assert.deepEqual(changes.restamps, [{ id: "r1", uuid: "rappel restamp task", slot: "normal", notes: `Apporter le stylo\n${keyLine}` }]);
    const others = ["creates", "updates", "removals", "urgentToCreate", "completions", "errors"].filter((list) => changes[list].length);
    assert.deepEqual(others, [], "a restamp came with other changes");
  },
  "an unreadable rappel is an error the phone reads, its reminder left alone, every other task still rings": async () => {
    frozenNow = morning;
    const today = localDate(morning);
    const readable = `${TASKS_PATH}/rappel-task.md`;
    const unreadable = `${TASKS_PATH}/unreadable-rappel-task.md`;
    const memory = new MemoryVault(["_app"], {
      [readable]: note({ type: "task", name: "Écrire", status: "todo", scheduled: `${today}T14:00`, dateModified: "2026-12-02T08:00:00.000Z", reminders: [rappel("-PT15M")] }),
      [unreadable]: note({ type: "task", name: "Relire", status: "todo", scheduled: `${today}T16:00`, dateModified: "2026-12-02T08:00:00.000Z", reminders: [rappel("demain")] }),
    });
    const keyed = { id: "unreadable-keyed", notes: `Relire\nhelpy:unreadable-rappel-task:normal:${RealDate.parse("2026-12-01T08:00:00.000Z")}:0000abcd`, isCompleted: false };
    const changes = await reminderDiff(memory, [keyed]);
    assertPhoneDecodes(changes);
    assert.deepEqual(changes.errors.map(({ uuid, path }) => ({ uuid, path })), [{ uuid: "unreadable-rappel-task", path: unreadable }]);
    assert.match(changes.errors[0].why, /demain/);
    const touched = [
      ...["creates", "urgentToCreate", "completions"].flatMap((list) => changes[list].map(({ uuid }) => [list, uuid])),
      ...changes.updates.map(({ id, reminder }) => ["updates", id, reminder.uuid]),
      ...changes.removals.map(({ id, uuid }) => ["removals", id, uuid]),
    ].filter((entry) => entry.includes(keyed.id) || entry.includes("unreadable-rappel-task"));
    assert.deepEqual(touched, [], "the unreadable task's reminder was changed");
    assert.deepEqual(changes.creates.map(({ path, time, alarms }) => ({ path, time, alarms })), [{ path: readable, time: "14:00", alarms: [`${today}T13:45`] }]);
  },
  "a task note deleted between boot and reminder diff leaves the scan without failing": async () => {
    frozenNow = morning;
    const today = localDate(morning);
    const kept = `${TASKS_PATH}/kept-task.md`;
    const vanished = `${TASKS_PATH}/vanished-task.md`;
    const memory = new MemoryVault(["_app"], {
      [kept]: note({ type: "task", name: "Écrire", status: "todo", scheduled: `${today}T14:00`, dateModified: "2026-12-02T08:00:00.000Z", reminders: [rappel("-PT15M")] }),
      [vanished]: note({ type: "task", name: "Supprimée", status: "todo", scheduled: `${today}T15:00`, dateModified: "2026-12-02T08:00:00.000Z", reminders: [rappel("-PT15M")] }),
    });
    const { shim, bridge } = await bootObsidianBridge(memory, "createReminderBridge");
    memory.written.delete(vanished);
    const changes = JSON.parse(JSON.stringify(await bridge.diff([], "phone", [])));
    assertPhoneDecodes(changes);
    assert.deepEqual(changes.creates.map(({ path }) => path), [kept]);
    assert.deepEqual(changes.seenUuids, ["kept-task"]);
    assert.equal(vanished in JSON.parse(shim.rememberedFrontmatter()), false, "vanished note kept in frontmatter cache");
  },
  "the reminder diff reads every task note of the vault": async () => {
    frozenNow = new RealDate();
    const changes = await reminderDiff(new MemoryVault([TASKS_PATH, "_app"]), []);
    assertPhoneDecodes(changes);
    return `${changes.creates.length} reminders, ${changes.urgentToCreate.length} urgent`;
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

// A tap must fit in an iOS widget extension, whose JavaScriptCore has no JIT.
const JITLESS_BUDGET_MS = 5000;
const timingCases = {
  "a boot, a start and a refresh over every note, without a JIT": async () => {
    assert.ok(process.execArgv.includes("--jitless"), "--timing measures what the iPhone runs: node --jitless scripts/check-helpy-bridge.mjs --timing");
    frozenNow = new RealDate();
    const probe = `${TASKS_PATH}/00000000-bridge-timing-probe.md`;
    const startedAt = performance.now();
    const memory = new MemoryVault([""], { [probe]: note({ type: "task", name: "Sonde du pont", status: "todo", scheduled: localDate(frozenNow) }) });
    const { bridge } = await bootObsidianBridge(memory, "createTaskBridge");
    await bridge.start(probe);
    assert.notEqual(await bridge.refresh(), null, "sidecarIndex.refresh() returned null");
    const ms = Math.round(performance.now() - startedAt);
    assert.ok(ms < JITLESS_BUDGET_MS, `${ms} ms, over the ${JITLESS_BUDGET_MS} ms budget`);
    return `${ms} ms, budget ${JITLESS_BUDGET_MS} ms`;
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
