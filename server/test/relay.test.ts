import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { after, before, beforeEach, test } from "node:test";
import { speak, transcribe } from "../src/assemblyai.ts";
import { loadConfig, type Config } from "../src/config.ts";
import { notifyFaro } from "../src/faro.ts";
import { createRelay } from "../src/http.ts";
import { LIMITS, Turns } from "../src/turns.ts";

const WATCH = "w".repeat(32);
const MCP = "m".repeat(32);

interface Seen {
  path: string;
  headers: Record<string, unknown>;
  body: Buffer;
}

// Stands in for AssemblyAI and Grok Bot, so the real clients run against real HTTP.
const seen: Seen[] = [];
let heardText = "";
let webhookStatus = 200;
let speechStatus = 200;
let upstream: Server;
let relay: Server;
let base = "";
let config: Config;

const tone = (format: string[]) =>
  execFileSync("ffmpeg", ["-loglevel", "error", "-f", "lavfi", "-i", "sine=frequency=440:duration=6", "-ar", "16000", "-ac", "1", ...format, "pipe:1"]);
const wav = tone(["-f", "wav"]);
const recording = tone(["-c:a", "libopus", "-b:a", "24k", "-f", "ogg"]);

const listen = (server: Server) =>
  new Promise<string>((resolve) => {
    server.listen(0, "127.0.0.1", () => resolve(`http://127.0.0.1:${(server.address() as AddressInfo).port}`));
  });

before(async () => {
  upstream = createServer(async (request, response) => {
    const pieces: Buffer[] = [];
    for await (const piece of request) pieces.push(piece as Buffer);
    seen.push({ path: request.url ?? "", headers: request.headers, body: Buffer.concat(pieces) });
    if (request.url === "/transcribe") {
      response.setHeader("Content-Type", "application/json").end(JSON.stringify({ text: heardText }));
    } else if (request.url === "/speech") {
      response.writeHead(speechStatus).end(speechStatus === 200 ? wav : "no");
    } else {
      response.writeHead(webhookStatus).end("{}");
    }
  });
  const url = await listen(upstream);
  config = loadConfig({
    ASSEMBLYAI_API_KEY: "assembly-key",
    ASSEMBLYAI_TRANSCRIBE_URL: `${url}/transcribe`,
    ASSEMBLYAI_SPEECH_URL: `${url}/speech`,
    FARO_WEBHOOK_URL: `${url}/webhook`,
    FARO_WEBHOOK_KEY: "faro-key",
    WATCH_TOKEN: WATCH,
    MCP_TOKEN: MCP,
    SPOKEN_LANGUAGES: "en,es",
  });
});

beforeEach(async () => {
  seen.length = 0;
  heardText = "What's on my calendar?";
  webhookStatus = 200;
  speechStatus = 200;
  await startRelay(5000);
});

after(() => {
  relay.close();
  upstream.close();
});

async function startRelay(replyTimeoutMs: number) {
  relay?.close();
  const turns = new Turns(
    {
      transcribe: (audio) => transcribe(config, audio),
      notifyFaro: (note) => notifyFaro(config, note),
      speak: (text, language) => speak(config, text, language),
    },
    replyTimeoutMs,
    () => {},
  );
  relay = createRelay(turns, { watch: WATCH, mcp: MCP });
  base = await listen(relay);
}

const watch = (path: string, init: RequestInit = {}) =>
  fetch(base + path, { ...init, headers: { Authorization: `Bearer ${WATCH}`, ...init.headers } });

const mcp = async (method: string, params: object = {}) => {
  const response = await fetch(`${base}/mcp`, {
    method: "POST",
    headers: { Authorization: `Bearer ${MCP}`, "Content-Type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params }),
  });
  return (await response.json()) as any;
};

const reply = (turnId: string, text: string, language?: string) =>
  mcp("tools/call", { name: "reply_to_watch", arguments: { turn_id: turnId, text, language } });

let nextId = 0;
async function record(kind: "message" | "call", call = "", skip = -1, audio = recording): Promise<string> {
  const id = `turn-0000000000-${nextId++}`;
  const size = 4096;
  const count = Math.ceil(audio.length / size);
  for (let index = 0; index < count; index++) {
    if (index === skip) continue;
    const body = new Uint8Array(audio.subarray(index * size, (index + 1) * size));
    assert.equal((await watch(`/v1/turns/${id}/chunks/${index}`, { method: "POST", body })).status, 200);
  }
  const finished = await watch(`/v1/turns/${id}/finish`, {
    method: "POST",
    body: JSON.stringify({ kind, chunks: count, call }),
  });
  assert.equal(finished.status, 200);
  return id;
}

/** Polls the way the watch does, until the turn leaves the states listed. */
async function settle(id: string, passing = ["uploading", "working"]): Promise<any> {
  let state = "";
  for (let attempt = 0; attempt < 20; attempt++) {
    const view = (await (await watch(`/v1/turns/${id}?seen=${state}&wait=2`)).json()) as any;
    if (!passing.includes(view.state)) return view;
    state = view.state;
  }
  throw new Error(`still ${state}`);
}

const webhookBodies = () =>
  seen.filter((request) => request.path === "/webhook").map((request) => JSON.parse(request.body.toString()));

test("a voice message reaches Faro as text and expects no reply", async () => {
  const id = await record("message");
  const view = await settle(id);
  assert.equal(view.state, "sent");
  assert.equal(view.heard, "What's on my calendar?");

  const upload = seen.find((request) => request.path === "/transcribe")!;
  assert.equal(upload.headers.authorization, "assembly-key");
  assert.equal(upload.headers["x-aai-model"], "universal-3-6-pro");
  assert.ok(upload.body.includes(recording), "the recording arrives whole and in order");
  assert.ok(upload.body.includes('{"language_codes":["en","es"]}'));

  const webhook = seen.find((request) => request.path === "/webhook")!;
  assert.equal(webhook.headers.authorization, "Bearer faro-key");
  assert.deepEqual(webhookBodies(), [
    { source: "garmin-watch", kind: "message", turn_id: id, said: "What's on my calendar?", conversation: [] },
  ]);

  const late = await reply(id, "Hello");
  assert.equal(late.result.isError, true);
});

test("a WAV recording is converted before it is transcribed", async () => {
  assert.equal((await settle(await record("message", "", -1, wav))).state, "sent");
  const upload = seen.find((request) => request.path === "/transcribe")!.body;
  assert.ok(upload.includes("OggS"));
  assert.ok(!upload.includes("RIFF"));
});

test("a call turn plays Faro's reply and later turns carry the conversation", async () => {
  const first = await record("call", "call-1");
  assert.equal((await settle(first)).state, "waiting");
  assert.equal((await reply(first, "Two meetings today.")).result.isError, false);

  const view = await settle(first, ["working", "waiting"]);
  assert.equal(view.state, "ready");
  assert.equal(view.reply, "Two meetings today.");
  assert.ok(view.parts >= 1);

  const parts: Buffer[] = [];
  for (let part = 0; part < view.parts; part++) {
    const response = await watch(`/v1/turns/${first}/speech/${part}`);
    const body = Buffer.from(await response.arrayBuffer());
    assert.equal(response.headers.get("content-type"), "application/octet-stream");
    assert.equal(Number(response.headers.get("content-length")), body.length);
    assert.ok(body.length <= LIMITS.partBytes);
    parts.push(body);
  }
  const speech = Buffer.concat(parts);
  assert.equal(speech.subarray(0, 4).toString(), "OggS");
  const decoded = execFileSync("ffmpeg", ["-loglevel", "error", "-i", "pipe:0", "-ar", "16000", "-ac", "1", "-f", "s16le", "pipe:1"], { input: speech });
  const seconds = decoded.length / 32000;
  assert.ok(Math.abs(seconds - 6) < 0.2, `speech decodes to its full length, got ${seconds}s`);
  assert.ok(speech.length / seconds < 3000, "speech stays small enough for Bluetooth");

  heardText = "Move the second one.";
  const second = await record("call", "call-1");
  await settle(second);
  assert.deepEqual(webhookBodies()[1].conversation, [
    { user: "What's on my calendar?", faro: "Two meetings today." },
  ]);

  const other = await record("call", "call-2");
  await settle(other);
  assert.deepEqual(webhookBodies()[2].conversation, []);
});

test("a call waits for Faro and then gives up", async () => {
  await startRelay(150);
  const id = await record("call", "call-1");
  const view = await settle(id, ["uploading", "working", "waiting"]);
  assert.equal(view.state, "failed");
  assert.equal(view.error, "Faro didn't answer in time");
  assert.match((await reply(id, "Sorry, late")).result.content[0].text, /no longer waiting/);
});

test("a turn takes one reply, and it must be short enough to say", async () => {
  const id = await record("call", "call-1");
  await settle(id);
  assert.equal((await reply(id, "a".repeat(LIMITS.replyCharacters + 1))).result.isError, true);
  assert.equal((await reply(id, "  ")).result.isError, true);
  assert.equal((await reply(id, "Yes.")).result.isError, false);
  assert.equal((await reply(id, "And again.")).result.isError, true);
});

test("the reply still arrives as text when speech fails", async () => {
  speechStatus = 500;
  const id = await record("call", "call-1");
  await settle(id);
  await reply(id, "Read me.");
  const view = await settle(id, ["working", "waiting"]);
  assert.deepEqual([view.state, view.reply, view.parts], ["ready", "Read me.", 0]);
});

test("Faro can answer in another language", async () => {
  const id = await record("call", "call-1");
  await settle(id);
  await reply(id, "Hola.", "Spanish");
  await settle(id, ["working", "waiting"]);
  const request = JSON.parse(seen.find((item) => item.path === "/speech")!.body.toString());
  assert.equal(request.language, "spanish");
  assert.equal(request.text, "Hola.");
});

test("failures say what went wrong", async () => {
  heardText = "";
  assert.equal((await settle(await record("message"))).error, "Didn't catch that");
  heardText = "Hi";
  webhookStatus = 429;
  assert.equal((await settle(await record("message"))).error, "Couldn't reach Faro");
  assert.equal((await settle(await record("message", "", 1))).error, "Recording arrived incomplete");
});

test("every route needs its own token", async () => {
  const id = "turn-0000000000-x";
  const bad = { headers: { Authorization: `Bearer ${MCP}` } };
  assert.equal((await fetch(`${base}/v1/turns/${id}`)).status, 401);
  assert.equal((await fetch(`${base}/v1/turns/${id}`, bad)).status, 401);
  assert.equal((await watch("/mcp", { method: "POST", body: "{}" })).status, 401);
  assert.equal((await fetch(`${base}/health`)).status, 200);
});

test("bad input is refused", async () => {
  const id = "turn-0000000000-y";
  assert.equal((await watch(`/v1/turns/${id}`)).status, 400);
  assert.equal((await watch(`/v1/turns/${id}/chunks/0`, { method: "POST" })).status, 400);
  const big = new Uint8Array(LIMITS.chunkBytes + 1);
  assert.equal((await watch(`/v1/turns/${id}/chunks/0`, { method: "POST", body: big })).status, 400);
  assert.equal((await watch(`/v1/turns/short/chunks/0`, { method: "POST" })).status, 404);
});

test("the connector speaks MCP", async () => {
  const start = await mcp("initialize", { protocolVersion: "2025-06-18" });
  assert.equal(start.result.protocolVersion, "2025-06-18");
  assert.ok(start.result.capabilities.tools);
  assert.deepEqual((await mcp("tools/list")).result.tools.map((tool: any) => tool.name), ["reply_to_watch"]);
  assert.equal((await mcp("nope")).error.code, -32601);
  const note = await fetch(`${base}/mcp`, {
    method: "POST",
    headers: { Authorization: `Bearer ${MCP}` },
    body: JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }),
  });
  assert.equal(note.status, 202);
});

test("missing or weak settings stop the server from starting", () => {
  assert.throws(() => loadConfig({}), /ASSEMBLYAI_API_KEY.*MCP_TOKEN/);
  const settings = { ASSEMBLYAI_API_KEY: "a", FARO_WEBHOOK_URL: "u", FARO_WEBHOOK_KEY: "k", WATCH_TOKEN: "short", MCP_TOKEN: MCP };
  assert.throws(() => loadConfig(settings), /WATCH_TOKEN must be at least 32/);
});
