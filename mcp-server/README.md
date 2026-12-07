# TimeBite Charm MCP

Standalone, single-user MCP server for the Charm custom-connector path. It has four typed tools: `read_task_list_and_ring_progress` (Read), `create_action` (Write), `start_or_pause_timer` (Sensitive-write), and `complete_action` (Sensitive-write).

Set `TIMEBITE_STORE_FILE` to persist its canonical Action JSON locally. This is a development backend, deliberately **not shared** with iOS `LocalActivityStore`. The `TaskStoreBackend` interface is the seam for the approved $0 shared backend; no backend or domain has been selected, so iOS sync has not been claimed or implemented.

## Run and verify

```sh
npm install
TIMEBITE_MCP_API_KEY='generate-a-long-random-value' TIMEBITE_STORE_FILE='./data/timebite-store.json' npm start
```

The public connector URL must end in `/mcp`; expose it through an approved HTTPS host or temporary HTTPS tunnel. Configure that URL and the same Bearer API key in Muse’s in-app **Add custom connector** flow, then confirm it lists exactly the three tools. Do not use the directory-submission portal for the private custom connector.

`GET /health` is unauthenticated for host health checks. `/mcp` accepts POST only and requires `Authorization: Bearer <TIMEBITE_MCP_API_KEY>`. Request bodies are limited to 1 MB and requests time out after 30 seconds. Never log or commit the bearer key.
