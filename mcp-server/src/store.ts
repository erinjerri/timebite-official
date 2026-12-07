import { randomUUID } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";

export type ExecutionState = "notStarted" | "running" | "paused" | "completed";
export type ActionStatus = "inbox" | "planned" | "active" | "completed" | "cancelled";

// Mirrors schemas/action.schema.json. Backends must preserve this wire shape.
export interface CanonicalAction {
  id: string; title: string; notes: null; goalID: null; projectID: null;
  plannedStart: null; actualStart: string | null; actualEnd: string | null;
  plannedDuration: number; actualDuration: number | null;
  executionState: ExecutionState; status: ActionStatus; createdAt: string; updatedAt: string;
}
export interface RingProgress { amSeconds: number; pmSeconds: number; totalSeconds: number; daySeconds: number; }
type Interval = { start: string; end?: string };
type PersistedState = { version: 1; actions: CanonicalAction[]; intervals: Record<string, Interval[]> };

/** Boundary for the eventual shared $0 backend; canonical JSON is unchanged. */
export interface TaskStoreBackend { load(): PersistedState; save(state: PersistedState): void; }

/** Default development backend. Set TIMEBITE_STORE_FILE to make it durable. */
export class JsonFileBackend implements TaskStoreBackend {
  constructor(private readonly path?: string) {}
  load(): PersistedState {
    if (!this.path || !existsSync(this.path)) return { version: 1, actions: [], intervals: {} };
    const parsed = JSON.parse(readFileSync(this.path, "utf8")) as PersistedState;
    if (parsed.version !== 1 || !Array.isArray(parsed.actions) || !parsed.intervals) throw new Error("invalid TimeBite store");
    return parsed;
  }
  save(state: PersistedState) {
    if (!this.path) return;
    mkdirSync(dirname(this.path), { recursive: true });
    const temporary = `${this.path}.tmp`;
    writeFileSync(temporary, JSON.stringify(state, null, 2), { mode: 0o600 });
    renameSync(temporary, this.path);
  }
}

const dayBounds = (now: Date) => { const start = new Date(now); start.setHours(0, 0, 0, 0); const noon = new Date(start); noon.setHours(12, 0, 0, 0); const end = new Date(start); end.setDate(end.getDate() + 1); return { start, noon, end }; };

export class TaskStore {
  private state: PersistedState;
  constructor(private readonly backend: TaskStoreBackend = new JsonFileBackend(process.env.TIMEBITE_STORE_FILE)) { this.state = backend.load(); }
  list(now = new Date()) { return { actions: this.state.actions.map((action) => this.materialize(action, now)), ring: this.ring(now) }; }
  create(title: string, plannedMinutes = 25, now = new Date()): CanonicalAction {
    const normalized = title.trim(); if (!normalized) throw new Error("title must not be empty"); if (!Number.isFinite(plannedMinutes) || plannedMinutes <= 0) throw new Error("plannedMinutes must be positive");
    const timestamp = now.toISOString(); const action: CanonicalAction = { id: randomUUID(), title: normalized, notes: null, goalID: null, projectID: null, plannedStart: null, actualStart: null, actualEnd: null, plannedDuration: Math.round(plannedMinutes * 60), actualDuration: null, executionState: "notStarted", status: "planned", createdAt: timestamp, updatedAt: timestamp };
    this.state.actions.push(action); this.state.intervals[action.id] = []; this.persist(); return action;
  }
  toggleTimer(actionID: string, now = new Date()): CanonicalAction {
    const action = this.action(actionID); const active = this.state.actions.find((candidate) => candidate.executionState === "running" && candidate.id !== actionID); if (active) throw new Error("another action is already running"); if (action.executionState === "completed") throw new Error("completed actions cannot be restarted");
    const timestamp = now.toISOString(); const intervals = this.state.intervals[action.id] ?? (this.state.intervals[action.id] = []);
    if (action.executionState === "running") { const current = intervals.at(-1); if (current) current.end = timestamp; action.actualDuration = this.elapsed(action, now); action.executionState = "paused"; } else { action.actualStart ??= timestamp; intervals.push({ start: timestamp }); action.executionState = "running"; action.status = "active"; }
    action.updatedAt = timestamp; this.persist(); return this.materialize(action, now);
  }
  complete(actionID: string, now = new Date()): CanonicalAction {
    const action = this.action(actionID); if (action.executionState === "completed") return action;
    if (action.executionState === "running") { const current = this.state.intervals[action.id]?.at(-1); if (current) current.end = now.toISOString(); }
    action.actualDuration = this.elapsed(action, now); action.actualEnd = now.toISOString(); action.executionState = "completed"; action.status = "completed"; action.updatedAt = now.toISOString(); this.persist(); return action;
  }
  private action(id: string) { const result = this.state.actions.find((candidate) => candidate.id === id); if (!result) throw new Error("action not found"); return result; }
  private persist() { this.backend.save(this.state); }
  private materialize(action: CanonicalAction, now: Date): CanonicalAction { return { ...action, actualDuration: action.executionState === "running" ? this.elapsed(action, now) : action.actualDuration }; }
  private elapsed(action: CanonicalAction, now: Date) { return Math.max(0, Math.round((this.state.intervals[action.id] ?? []).reduce((sum, interval) => sum + Math.max(0, new Date(interval.end ?? now).getTime() - new Date(interval.start).getTime()), 0) / 1000)); }
  private ring(now: Date): RingProgress { const { start, noon, end } = dayBounds(now); let amSeconds = 0; let pmSeconds = 0; for (const intervals of Object.values(this.state.intervals)) for (const interval of intervals) { const rangeStart = Math.max(new Date(interval.start).getTime(), start.getTime()); const rangeEnd = Math.min(new Date(interval.end ?? now).getTime(), end.getTime()); if (rangeEnd <= rangeStart) continue; const amEnd = Math.min(rangeEnd, noon.getTime()); amSeconds += Math.max(0, amEnd - rangeStart) / 1000; pmSeconds += Math.max(0, rangeEnd - Math.max(rangeStart, noon.getTime())) / 1000; } return { amSeconds, pmSeconds, totalSeconds: amSeconds + pmSeconds, daySeconds: 86_400 }; }
}
