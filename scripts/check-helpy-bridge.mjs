#!/usr/bin/env node
// Runs HelpyCore's HabitBridge script against a real Helpy checkout's CustomJS sources,
// the way the iPhone runs it in JavaScriptCore. It catches the breaks the Swift tests
// cannot see, since they use stand-in modules: a renamed registry entry, a new
// dependency the iPhone does not provide, a changed adapter port.
//
// Usage: node scripts/check-helpy-bridge.mjs [path/to/Helpy/vault]   (default ../Helpy/vault)
// Notes live in memory; the Helpy checkout is only read.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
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
