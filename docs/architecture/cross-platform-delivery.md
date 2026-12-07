# TimeBite Flow cross-platform delivery plan

Updated 2026-12-06. This is the execution boundary for the iOS/TestFlight release and subsequent companion work. It does not authorize secrets, public deployment, or hardware distribution.

## Product contract

The same canonical model powers every client:

```mermaid
flowchart LR
  CAPTURE["Typed / speech / paper capture"] --> DRAFT["Editable ActionDraft"]
  DRAFT --> CONFIRM["User review and confirmation"]
  CONFIRM --> CORE["TimeBiteCore\nGoal → Project → Action → ActivitySession"]
  CORE --> RINGS["Daily AM / PM / total projections"]
  CORE --> IOS["iPhone authority"]
  IOS --> WATCH["Apple Watch: projection + commands"]
  IOS --> MAC["Mac: local workspace / companion mode"]
  IOS --> M5["M5Stack: narrow state projection + acknowledged controls"]
  IOS -. permission-gated .-> META["Meta DAT adapter: capture / audio / display"]
  DRAFT -. benchmarked adapter .-> MODELS["Local and remote STT / OCR / VLM providers"]
  IOS -. optional authenticated connector .-> CHARM["Muse Charm MCP connector"]
```

Rules:

- A recognizer or model can create only an editable draft. It cannot start, complete, or credit a timer.
- iPhone remains the execution authority in v1. Watch, Mac, M5Stack, Charm, and glasses receive minimal projections and submit bounded commands.
- Each timer command has an ID, expected revision, expiry, and visible applied/rejected/pending state.
- HealthKit and Calendar contribute source-labeled occupancy summaries. They do not prove task completion.
- Raw planner images, Health samples, Calendar titles, model credentials, and bearer tokens never enter companion projections.

## Release sequence

| Stage | Scope | Evidence required before proceeding |
|---|---|---|
| 0 — TestFlight | iPhone and embedded Watch; typed actions, timer, optional Health/Calendar, local OCR/speech capture | Signed upload, real iPhone smoke test, paired Watch smoke test, accurate TestFlight notes |
| 1 — Dogfood | Mac companion mode over trusted local relay | Phone-owned versus Mac-local state is unmistakable; stale/reconnect cases pass |
| 2 — M5Stack | Read-only projection, then acknowledged timer controls | Firmware repository builds; Wi-Fi loss, stale state, duplicate commands, reboot, and iPhone background behavior are tested |
| 3 — Meta glasses | Isolated DAT target and explicit photo/audio capture proof of concept | Developer Mode, Meta credentials, capability check, consent, disconnect, and editable draft path pass on hardware |
| 4 — Charm | Authenticated MCP connector with user-confirmed actions | Connector auth, replay handling, permission scope, audit event, and failure-safe behavior verified |
| 5 — Evaluation | Consented STT/OCR/VLM comparison harness | Held-out corpus, provider data policy, local baseline, quality/latency/cost report |
| 6 — Product expansion | Goals/projects/action hierarchy, Kanban, GROW, printable planner | Persistence migration and native accessibility acceptance criteria pass |

## M5Stack contract

The M5Stack firmware remains a separate repository. If it is added here, use a Git submodule rather than copying firmware into the Apple app repository.

First screen fields: current action title, elapsed time, AM/PM/total, source-labeled aggregate totals, last update time, and stale indicator. First controls: start, pause, resume, complete. All commands use the existing `CompanionCommand` shape and wait for an authoritative response from iPhone.

Do not add motion, arbitrary model output, raw media, or cloud credentials to the firmware scope.

## Capture and evaluation

Create a versioned, consented corpus before comparing Apple on-device recognition with any hosted provider. Split held-out data by person, document, and session. Record: transcript/text error, normalized title/date/duration accuracy, schema-valid draft rate, user edit rate, p50/p95 preview latency, and cost per accepted draft. Keep the manual/local flow as the baseline and preserve it whenever cloud inference fails.

## Test matrix

| Layer | Minimum evidence |
|---|---|
| Unit | Action/session transitions, revisions, deduplication, draft validation, ring aggregation |
| Integration | WatchConnectivity, relay auth, OCR/speech draft creation, provider adapters |
| Smoke | Create → start → pause → resume → complete; compare final state on every connected client |
| Physical | permissions, disconnect, background/relaunch, midnight rollover, Wi-Fi loss, denied capture |

## Printable planner v1

The first printed form must include a visible version label, date, fixed task rows, duration syntax examples, high-contrast field labels, and a clear boundary between planned and completed work. OCR output always opens an editable review; it never imports or starts a task silently.
