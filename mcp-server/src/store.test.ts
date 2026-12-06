import assert from "node:assert/strict";
import test from "node:test";
import { TaskStore } from "./store.js";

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
