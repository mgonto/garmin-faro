import { createHash, timingSafeEqual } from "node:crypto";
import { createServer, type IncomingMessage, type Server, type ServerResponse } from "node:http";
import { handleMcp } from "./mcp.ts";
import { LIMITS, TurnError, type Turns } from "./turns.ts";

/** Longest time one status request is held open. Garmin's phone app drops slow requests. */
const MAX_WAIT_SECONDS = 15;

const TURN = /^\/v1\/turns\/([A-Za-z0-9-]{16,64})(?:\/(chunks|finish|speech)(?:\/(\d{1,4}))?)?$/;

export function createRelay(turns: Turns, tokens: { watch: string; mcp: string }): Server {
  return createServer((request, response) => {
    route(request, response, turns, tokens).catch((error) => {
      if (error instanceof TurnError) return sendJson(response, 400, { error: error.message });
      console.error(error);
      sendJson(response, 500, { error: "Internal error" });
    });
  });
}

async function route(
  request: IncomingMessage,
  response: ServerResponse,
  turns: Turns,
  tokens: { watch: string; mcp: string },
): Promise<void> {
  const url = new URL(request.url ?? "/", "http://relay");
  const method = request.method ?? "GET";

  if (url.pathname === "/health") return sendJson(response, 200, { ok: true });

  if (url.pathname === "/mcp") {
    if (!authorized(request, tokens.mcp)) return sendJson(response, 401, { error: "Unauthorized" });
    if (method !== "POST") return sendJson(response, 405, { error: "Use POST" });
    const answer = handleMcp(parseJson(await readBody(request, LIMITS.chunkBytes)), turns);
    if (answer) return sendJson(response, 200, answer);
    response.writeHead(202, { "Content-Length": 0 }).end();
    return;
  }

  const match = TURN.exec(url.pathname);
  if (!match) return sendJson(response, 404, { error: "Not found" });
  if (!authorized(request, tokens.watch)) return sendJson(response, 401, { error: "Unauthorized" });
  const [, id, action, number] = match as unknown as [string, string, string?, string?];

  if (method === "POST" && action === "chunks" && number !== undefined) {
    turns.addChunk(id, Number(number), await readBody(request, LIMITS.chunkBytes));
    return sendJson(response, 200, { ok: true });
  }
  if (method === "POST" && action === "finish") {
    const body = parseJson(await readBody(request, 4096)) as Record<string, unknown>;
    const chunks = Number(body?.chunks);
    if (!Number.isInteger(chunks) || chunks < 1 || chunks > 9999) throw new TurnError("Bad chunk count");
    if (body.kind !== "message" && body.kind !== "call") throw new TurnError("Bad kind");
    const callId = typeof body.call === "string" ? body.call.slice(0, 64) : "";
    return sendJson(response, 200, turns.finish(id, body.kind, chunks, callId));
  }
  if (method === "GET" && action === "speech" && number !== undefined) {
    return send(response, 200, "application/octet-stream", turns.speechPart(id, Number(number)));
  }
  if (method === "GET" && action === undefined) {
    const wait = Math.min(Math.max(Number(url.searchParams.get("wait")) || 0, 0), MAX_WAIT_SECONDS);
    return sendJson(response, 200, await turns.look(id, url.searchParams.get("seen") ?? "", wait * 1000));
  }
  sendJson(response, 404, { error: "Not found" });
}

function authorized(request: IncomingMessage, token: string): boolean {
  const hash = (value: string) => createHash("sha256").update(value).digest();
  return timingSafeEqual(hash(request.headers.authorization ?? ""), hash(`Bearer ${token}`));
}

async function readBody(request: IncomingMessage, limit: number): Promise<Buffer> {
  const pieces: Buffer[] = [];
  let size = 0;
  for await (const piece of request as AsyncIterable<Buffer>) {
    size += piece.length;
    if (size > limit) throw new TurnError("Body is too large");
    pieces.push(piece);
  }
  return Buffer.concat(pieces);
}

function parseJson(body: Buffer): unknown {
  try {
    return JSON.parse(body.toString("utf8"));
  } catch {
    throw new TurnError("Body is not valid JSON");
  }
}

const sendJson = (response: ServerResponse, status: number, body: object) =>
  send(response, status, "application/json", Buffer.from(JSON.stringify(body)));

/** Always sends a Content-Length: chunked responses reach some watches empty. */
function send(response: ServerResponse, status: number, type: string, body: Buffer): void {
  if (response.headersSent) return;
  response.writeHead(status, { "Content-Type": type, "Content-Length": body.length, "Cache-Control": "no-store" });
  response.end(body);
}
