import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/streamableHttp.js";
import { z } from "zod";
import { TaskStore } from "./store.js";

const apiKey = process.env.TIMEBITE_MCP_API_KEY;
if (!apiKey) throw new Error("TIMEBITE_MCP_API_KEY is required");
const store = new TaskStore();

function app() {
  const server = new McpServer({ name: "timebite-charm", version: "0.1.0" });
  server.tool("read_task_list_and_ring_progress", "Read canonical actions plus AM, PM, and Total activity-ring seconds.", {}, async () => {
    const result = store.list();
    return { content: [{ type: "text", text: JSON.stringify(result) }] };
  });
  server.tool("create_action", "Create a planned action in canonical TimeBite JSON.", {
    title: z.string().min(1), plannedMinutes: z.number().positive().optional()
  }, async ({ title, plannedMinutes }) => {
    const action = store.create(title, plannedMinutes);
    return { content: [{ type: "text", text: JSON.stringify(action) }] };
  });
  server.tool("start_or_pause_timer", "Start a paused/planned action or pause a running action.", {
    actionID: z.string().uuid()
  }, async ({ actionID }) => {
    const action = store.toggleTimer(actionID);
    return { content: [{ type: "text", text: JSON.stringify(action) }] };
  });
  return server;
}

async function body(request: IncomingMessage): Promise<unknown> {
  const chunks: Buffer[] = [];
  for await (const chunk of request) chunks.push(Buffer.from(chunk));
  return chunks.length ? JSON.parse(Buffer.concat(chunks).toString("utf8")) : undefined;
}

async function handle(request: IncomingMessage, response: ServerResponse) {
  if (request.url === "/health") { response.writeHead(200).end("ok"); return; }
  if (request.url !== "/mcp") { response.writeHead(404).end("Not found"); return; }
  if (request.headers.authorization !== `Bearer ${apiKey}`) { response.writeHead(401).end("Unauthorized"); return; }
  const transport = new StreamableHTTPServerTransport({ sessionIdGenerator: undefined });
  const server = app();
  await server.connect(transport);
  await transport.handleRequest(request, response, await body(request));
}

const port = Number(process.env.PORT ?? 8787);
createServer((request, response) => { void handle(request, response).catch((error: Error) => response.writeHead(500).end(error.message)); })
  .listen(port, () => console.log(`TimeBite Charm MCP listening on :${port}/mcp`));
