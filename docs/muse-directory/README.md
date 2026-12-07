# TimeBite Muse Directory MVP

This folder is the directory-submission package. It is intentionally not a submission: Erin performs all directory, business-verification, and data-questionnaire steps.

## What is implemented

- MCP tool metadata and API-key authentication in `mcp-server/src/server.ts`.
- Four minimal tools: read list/ring, create action, start/pause timer, and complete action.
- A durable JSON development store behind `TaskStoreBackend` in `mcp-server/src/store.ts`.
- Review-only seed data in `test-account.json`; it is never product data.

## Required decisions before a public submission

1. Auth: retain API key or approve OAuth PKCE.
2. Product website URL.
3. Company/legal name.
4. Whether edit/delete is part of the MVP.
5. $0 shared-store host and its operational owner.
6. Dogfood approval before test-account credentials/data are exposed.

The endpoint and shared store are currently blocked by a Cloudflare DNS domain and by decision 5. Do not point the existing Quick Tunnel connector away from its working URL until the named tunnel endpoint is verified.

## Review operator checklist

1. Deploy with `TIMEBITE_MCP_API_KEY` supplied only by secret storage and a persistent `TIMEBITE_STORE_FILE` volume for dogfood.
2. Verify `GET /health`, then authenticate to `/mcp` over HTTPS.
3. Load the test-only data after dogfood approval, then run the prompt sequence in [example-prompts.md](example-prompts.md).
4. Confirm an action created in MCP appears in the selected shared-store/iOS adapter before declaring sync.

No stable endpoint, website URL, legal name, OAuth client, or public test account is invented in this package.
