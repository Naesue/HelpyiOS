#!/usr/bin/env node
// Runs HelpyCore's HabitBridge script against a real Helpy checkout's CustomJS sources,
// the way the iPhone runs it in JavaScriptCore. It catches the breaks the Swift tests
// cannot see, since they use stand-in modules: a renamed registry entry, a new
// dependency the iPhone does not provide, a changed adapter port. It also compiles
// the SCSS that Widget/Palette.swift mirrors and names every colour that drifted.
//
// Usage: node scripts/check-helpy-bridge.mjs [path/to/Helpy/vault]   (default ../Helpy/vault)
// Notes live in memory; the Helpy checkout is only read.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const repo = join(dirname(fileURLToPath(import.meta.url)), "..");
const vault = resolve(process.argv[2] ?? join(repo, "../Helpy/vault"));
const swift = readFileSync(join(repo, "HelpyCore/Sources/HelpyCore/HabitBridge.swift"), "utf8");
const bridge = swift.match(/\/\/ BRIDGE_START\n([\s\S]*?)\n\s*\/\/ BRIDGE_END/)[1];
const bootHabitAction = new Function(`return ${bridge}`)();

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

let failures = 0;
for (const [name, run] of Object.entries(cases)) {
  try {
    await run();
    console.log(`✓ ${name}`);
  } catch (error) {
    failures += 1;
    console.log(`✗ ${name}\n  ${error.message}`);
  }
}
console.log(`${Object.keys(cases).length - failures}/${Object.keys(cases).length} against ${vault}`);
process.exit(failures ? 1 : 0);
