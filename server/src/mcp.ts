import { LIMITS, TurnError, type Turns } from "./turns.ts";

/**
 * The connector Faro uses to answer a call: a stateless MCP server with one tool.
 * It answers each JSON-RPC message with plain JSON, which Streamable HTTP allows.
 */
const PROTOCOLS = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"];

const REPLY_TOOL = {
  name: "reply_to_watch",
  title: "Reply to the watch",
  description:
    "Answers the user's live call from their Garmin watch. The reply is read aloud on the watch, " +
    "so write short, plain spoken sentences with no markdown, links or lists. " +
    "Call it exactly once for each webhook run whose kind is \"call\".",
  inputSchema: {
    type: "object",
    properties: {
      turn_id: { type: "string", description: "The turn_id from the webhook body." },
      text: {
        type: "string",
        maxLength: LIMITS.replyCharacters,
        description: "What to say, in the language the user spoke.",
      },
      language: {
        type: "string",
        description: "Language of the text in lowercase English, such as english or spanish. Omit for the default.",
      },
    },
    required: ["turn_id", "text"],
    additionalProperties: false,
  },
  annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false },
};

interface Request {
  id?: string | number | null;
  method?: unknown;
  params?: Record<string, unknown>;
}

/** Returns the JSON-RPC response, or null for a notification. */
export function handleMcp(message: unknown, turns: Turns): object | null {
  if (typeof message !== "object" || message === null || Array.isArray(message)) {
    return failure(null, -32600, "Send one JSON-RPC message");
  }
  const { id, method, params = {} } = message as Request;
  if (typeof method !== "string") return failure(id ?? null, -32600, "Missing method");
  if (id === undefined || id === null) return null;

  switch (method) {
    case "initialize": {
      const wanted = String(params.protocolVersion);
      return success(id, {
        protocolVersion: PROTOCOLS.includes(wanted) ? wanted : PROTOCOLS[0],
        capabilities: { tools: {} },
        serverInfo: { name: "faro-watch", version: "1.0.0" },
      });
    }
    case "ping":
      return success(id, {});
    case "tools/list":
      return success(id, { tools: [REPLY_TOOL] });
    case "tools/call":
      return callTool(id, params, turns);
    default:
      return failure(id, -32601, `Unknown method ${method}`);
  }
}

function callTool(id: string | number, params: Record<string, unknown>, turns: Turns): object {
  if (params.name !== REPLY_TOOL.name) return failure(id, -32602, "Unknown tool");
  const { turn_id: turnId, text, language } = (params.arguments ?? {}) as Record<string, unknown>;
  if (typeof turnId !== "string" || typeof text !== "string") {
    return toolResult(id, "turn_id and text are required strings", true);
  }
  try {
    turns.answer(turnId, text, typeof language === "string" && language ? language.toLowerCase() : undefined);
    return toolResult(id, "Sent to the watch.", false);
  } catch (error) {
    if (error instanceof TurnError) return toolResult(id, error.message, true);
    throw error;
  }
}

const success = (id: string | number, result: object) => ({ jsonrpc: "2.0", id, result });

const failure = (id: string | number | null, code: number, message: string) => ({
  jsonrpc: "2.0",
  id,
  error: { code, message },
});

const toolResult = (id: string | number, text: string, isError: boolean) =>
  success(id, { content: [{ type: "text", text }], isError });
