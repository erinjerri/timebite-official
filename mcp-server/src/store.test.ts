import assert from "node:assert/strict";
import test from "node:test";
import { mkdtempSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { JsonFileBackend, TaskStore } from "./store.js";

test("creates canonical actions and toggles a single active timer", () => {
  const store = new TaskStore();
  const now = new Date("2026-12-05T09:00:00.000Z");
  const action = store.create("Voice task", 30, now);
  assert.equal(action.executionState, "notStarted");
  assert.equal(action.status, "planned");
  const running = store.toggleTimer(action.id, new Date("2026-12-05T09:01:00.000Z"));
  assert.equal(running.executionState, "running");
  const paused = store.toggleTimer(action.id, new Date("2026-12-05T09:02:00.000Z"));
  assert.equal(paused.executionState, "paused");
  assert.equal(paused.actualDuration, 60);
  assert.equal(store.list(now).ring.totalSeconds, 60);
  const resumed = store.toggleTimer(action.id, new Date("2026-12-05T09:12:00.000Z"));
  assert.equal(resumed.actualDuration, 60);
  const pausedAgain = store.toggleTimer(action.id, new Date("2026-12-05T09:13:00.000Z"));
  assert.equal(pausedAgain.actualDuration, 120);
  assert.equal(store.list(new Date("2026-12-05T09:14:00.000Z")).ring.totalSeconds, 120);
});

test("completion closes a running timer and survives the file backend", () => {
  const directory = mkdtempSync(join(tmpdir(), "timebite-store-"));
  const path = join(directory, "state.json");
  const first = new TaskStore(new JsonFileBackend(path));
  const action = first.create("Review directory", 20, new Date("2026-12-05T13:00:00.000Z"));
  first.toggleTimer(action.id, new Date("2026-12-05T13:01:00.000Z"));
  const complete = first.complete(action.id, new Date("2026-12-05T13:03:00.000Z"));
  assert.equal(complete.executionState, "completed");
  assert.equal(complete.status, "completed");
  assert.equal(complete.actualDuration, 120);
  assert.equal(new TaskStore(new JsonFileBackend(path)).list().actions[0].status, "completed");
  assert.equal(JSON.parse(readFileSync(path, "utf8")).version, 1);
});
