import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/streamableHttp.js";
import { z } from "zod";
import { TaskStore } from "./store.js";

const apiKey = process.env.TIMEBITE_MCP_API_KEY;
if (!apiKey) throw new Error("TIMEBITE_MCP_API_KEY is required");
const store = new TaskStore(); const actionID = z.string().uuid(); const classification = "Connector classification: ";
const text = (value: unknown) => ({ content: [{ type: "text" as const, text: JSON.stringify(value) }] });
function app() {
  const server = new McpServer({ name: "timebite-charm", version: "0.2.0" });
  server.tool("read_task_list_and_ring_progress", `${classification}Read. Read canonical actions plus AM, PM, and Total activity-ring seconds.`, {}, async () => text(store.list()));
  server.tool("create_action", `${classification}Write. Create a planned action in canonical TimeBite JSON.`, { title: z.string().trim().min(1).max(500), plannedMinutes: z.number().finite().positive().max(1_440).optional() }, async ({ title, plannedMinutes }) => text(store.create(title, plannedMinutes)));
  server.tool("start_or_pause_timer", `${classification}Sensitive-write. Start a paused/planned action or pause a running action.`, { actionID }, async ({ actionID }) => text(store.toggleTimer(actionID)));
  server.tool("complete_action", `${classification}Sensitive-write. Mark an action complete and stop its running timer, if any.`, { actionID }, async ({ actionID }) => text(store.complete(actionID)));
  return server;
}
async function body(request: IncomingMessage): Promise<unknown> { const chunks: Buffer[] = []; for await (const chunk of request) { chunks.push(Buffer.from(chunk)); if (Buffer.concat(chunks).length > 1_000_000) throw new Error("request body too large"); } try { return chunks.length ? JSON.parse(Buffer.concat(chunks).toString("utf8")) : undefined; } catch { throw new Error("invalid JSON request body"); } }
function reply(response: ServerResponse, status: number, message: string) { response.writeHead(status, { "content-type": "application/json", "cache-control": "no-store" }).end(JSON.stringify({ error: message })); }
async function handle(request: IncomingMessage, response: ServerResponse) {
  if (request.url === "/health") { response.writeHead(200, { "content-type": "application/json", "cache-control": "no-store" }).end(JSON.stringify({ status: "ok", service: "timebite-charm-mcp" })); return; }
  if (request.url !== "/mcp") return reply(response, 404, "not found"); if (request.method !== "POST") return reply(response, 405, "method not allowed"); if (request.headers.authorization !== `Bearer ${apiKey}`) return reply(response, 401, "unauthorized");
  const transport = new StreamableHTTPServerTransport({ sessionIdGenerator: undefined }); const server = app(); await server.connect(transport); await transport.handleRequest(request, response, await body(request));
}
const port = Number(process.env.PORT ?? 8787);
createServer((request, response) => { const timeout = setTimeout(() => !response.writableEnded && reply(response, 408, "request timeout"), 30_000); void handle(request, response).catch((error: unknown) => { const message = error instanceof Error ? error.message : "unexpected server error"; console.error(`MCP request failed: ${message}`); if (!response.writableEnded) reply(response, 400, message); }).finally(() => clearTimeout(timeout)); }).listen(port, () => console.log(`TimeBite Charm MCP listening on :${port}/mcp`));
