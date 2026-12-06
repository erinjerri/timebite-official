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
      action.actualDuration = this.elapsed(action, now);
      action.executionState = "paused";
    } else {
      action.actualStart ??= timestamp;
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
    const start = action.actualStart ? new Date(action.actualStart).getTime() : now.getTime();
    return Math.max(0, Math.round((now.getTime() - start) / 1000) + (action.actualDuration ?? 0));
  }

  private ring(now: Date): RingProgress {
    const { start, noon, end } = dayBounds(now);
    let amSeconds = 0;
    let pmSeconds = 0;
    for (const action of this.actions) {
      if (!action.actualStart) continue;
      const actionStart = new Date(action.actualStart);
      const actionEnd = action.executionState === "running" ? now : new Date(action.updatedAt);
      const rangeStart = Math.max(actionStart.getTime(), start.getTime());
      const rangeEnd = Math.min(actionEnd.getTime(), end.getTime());
      if (rangeEnd <= rangeStart) continue;
      const amEnd = Math.min(rangeEnd, noon.getTime());
      amSeconds += Math.max(0, amEnd - rangeStart) / 1000;
      pmSeconds += Math.max(0, rangeEnd - Math.max(rangeStart, noon.getTime())) / 1000;
    }
    return { amSeconds, pmSeconds, totalSeconds: amSeconds + pmSeconds, daySeconds: 86_400 };
  }
}
