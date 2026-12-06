# TimeBite Charm MCP

Standalone, single-user MCP server for the Charm custom-connector path. It has exactly three tools: `read_task_list_and_ring_progress`, `create_action`, and `start_or_pause_timer`.

It stores canonical Action JSON in memory and is deliberately **not synced** with iOS `LocalActivityStore`. A shared backend is post-window work.

## Run and verify

```sh
npm install
TIMEBITE_MCP_API_KEY='generate-a-long-random-value' npm start
```

The public connector URL must end in `/mcp`; expose it through an approved HTTPS host or temporary HTTPS tunnel. Configure that URL and the same Bearer API key in Muse’s in-app **Add custom connector** flow, then confirm it lists exactly the three tools. Do not use the directory-submission portal for the private custom connector.

`GET /health` is unauthenticated for host health checks. `/mcp` requires `Authorization: Bearer <TIMEBITE_MCP_API_KEY>`.
