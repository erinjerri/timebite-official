export type Period = "AM" | "PM" | "Total";

export interface DisplayActivitySnapshot {
  actions: readonly { id: string; title: string; executionState: string }[];
  ring: Record<Period, { capturedSeconds: number; budgetSeconds: number }>;
}

export interface DisplaySession {
  render(snapshot: DisplayActivitySnapshot): void;
  onCreateAction(handler: (title: string) => void): void;
  onToggleTimer(handler: (actionID: string) => void): void;
}

export const displayEnabled = () => process.env.TIMEBITE_DISPLAY_ENABLED === "true";

export class MockDisplaySession implements DisplaySession {
  lastRendered: DisplayActivitySnapshot | undefined;
  createHandler: ((title: string) => void) | undefined;
  toggleHandler: ((actionID: string) => void) | undefined;
  render(snapshot: DisplayActivitySnapshot) { this.lastRendered = snapshot; }
  onCreateAction(handler: (title: string) => void) { this.createHandler = handler; }
  onToggleTimer(handler: (actionID: string) => void) { this.toggleHandler = handler; }
}
