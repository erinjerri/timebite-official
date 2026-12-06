import { randomUUID } from "node:crypto";

export type ExecutionState = "notStarted" | "running" | "paused" | "completed";
export type ActionStatus = "planned" | "active" | "completed";

// This mirrors schemas/action.schema.json. The server is intentionally a
// separate single-user store until a shared backend is designed.
export interface CanonicalAction {
  id: string;
  title: string;
  notes: null;
  goalID: null;
  projectID: null;
  plannedStart: null;
  actualStart: string | null;
  actualEnd: string | null;
  plannedDuration: number;
  actualDuration: number | null;
  executionState: ExecutionState;
  status: ActionStatus;
  createdAt: string;
  updatedAt: string;
}

export interface RingProgress {
  amSeconds: number;
  pmSeconds: number;
  totalSeconds: number;
  daySeconds: number;
}

const dayBounds = (now: Date) => {
  const start = new Date(now);
  start.setHours(0, 0, 0, 0);
  const noon = new Date(start);
  noon.setHours(12, 0, 0, 0);
  const end = new Date(start);
  end.setDate(end.getDate() + 1);
  return { start, noon, end };
};

export class TaskStore {
  private actions: CanonicalAction[] = [];
  private intervals = new Map<string, Array<{ start: Date; end?: Date }>>();

  list(now = new Date()) {
    return { actions: this.actions.map((action) => this.materialize(action, now)), ring: this.ring(now) };
  }

  create(title: string, plannedMinutes = 25, now = new Date()): CanonicalAction {
    const normalized = title.trim();
    if (!normalized) throw new Error("title must not be empty");
    if (!Number.isFinite(plannedMinutes) || plannedMinutes <= 0) throw new Error("plannedMinutes must be positive");
    const timestamp = now.toISOString();
    const action: CanonicalAction = {
      id: randomUUID(), title: normalized, notes: null, goalID: null, projectID: null,
      plannedStart: null, actualStart: null, actualEnd: null,
      plannedDuration: Math.round(plannedMinutes * 60), actualDuration: null,
      executionState: "notStarted", status: "planned", createdAt: timestamp, updatedAt: timestamp
    };
    this.actions.push(action);
    this.intervals.set(action.id, []);
    return action;
  }

  toggleTimer(actionID: string, now = new Date()): CanonicalAction {
    const action = this.actions.find((candidate) => candidate.id === actionID);
    if (!action) throw new Error("action not found");
    const active = this.actions.find((candidate) => candidate.executionState === "running" && candidate.id !== actionID);
    if (active) throw new Error("another action is already running");
    if (action.executionState === "completed") throw new Error("completed actions cannot be restarted");
    const timestamp = now.toISOString();
    if (action.executionState === "running") {
      const current = this.intervals.get(action.id)?.at(-1);
      if (current) current.end = now;
      action.actualDuration = this.elapsed(action, now);
      action.executionState = "paused";
    } else {
      action.actualStart ??= timestamp;
      this.intervals.get(action.id)?.push({ start: now });
      action.executionState = "running";
      action.status = "active";
    }
    action.updatedAt = timestamp;
    return this.materialize(action, now);
  }

  private materialize(action: CanonicalAction, now: Date): CanonicalAction {
    return { ...action, actualDuration: action.executionState === "running" ? this.elapsed(action, now) : action.actualDuration };
  }

  private elapsed(action: CanonicalAction, now: Date): number {
    return Math.max(0, Math.round((this.intervals.get(action.id) ?? []).reduce(
      (sum, interval) => sum + Math.max(0, (interval.end ?? now).getTime() - interval.start.getTime()), 0
    ) / 1000));
  }

  private ring(now: Date): RingProgress {
    const { start, noon, end } = dayBounds(now);
    let amSeconds = 0;
    let pmSeconds = 0;
    for (const intervals of this.intervals.values()) for (const interval of intervals) {
      const rangeStart = Math.max(interval.start.getTime(), start.getTime());
      const rangeEnd = Math.min((interval.end ?? now).getTime(), end.getTime());
      if (rangeEnd <= rangeStart) continue;
      const amEnd = Math.min(rangeEnd, noon.getTime());
      amSeconds += Math.max(0, amEnd - rangeStart) / 1000;
      pmSeconds += Math.max(0, rangeEnd - Math.max(rangeStart, noon.getTime())) / 1000;
    }
    return { amSeconds, pmSeconds, totalSeconds: amSeconds + pmSeconds, daySeconds: 86_400 };
  }
}
