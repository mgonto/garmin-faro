export interface Config {
  assemblyKey: string;
  transcribeUrl: string;
  speechUrl: string;
  webhookUrl: string;
  webhookKey: string;
  watchToken: string;
  mcpToken: string;
  port: number;
  spokenLanguages: string[];
  replyLanguage: string;
  replyVoice: string;
  replyTimeoutMs: number;
}

const REQUIRED = [
  "ASSEMBLYAI_API_KEY",
  "FARO_WEBHOOK_URL",
  "FARO_WEBHOOK_KEY",
  "WATCH_TOKEN",
  "MCP_TOKEN",
];

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const read = (name: string, fallback = "") => env[name]?.trim() || fallback;

  const missing = REQUIRED.filter((name) => !read(name));
  if (missing.length > 0) {
    throw new Error(`Missing settings: ${missing.join(", ")}. See .env.example.`);
  }
  for (const name of ["WATCH_TOKEN", "MCP_TOKEN"]) {
    if (read(name).length < 32) throw new Error(`${name} must be at least 32 characters.`);
  }

  return {
    assemblyKey: read("ASSEMBLYAI_API_KEY"),
    transcribeUrl: read("ASSEMBLYAI_TRANSCRIBE_URL", "https://sync.assemblyai.com/v1/transcribe"),
    speechUrl: read("ASSEMBLYAI_SPEECH_URL", "https://tts.us.assemblyai.com/v1/speech"),
    webhookUrl: read("FARO_WEBHOOK_URL"),
    webhookKey: read("FARO_WEBHOOK_KEY"),
    watchToken: read("WATCH_TOKEN"),
    mcpToken: read("MCP_TOKEN"),
    port: Number(read("PORT", "8787")),
    spokenLanguages: read("SPOKEN_LANGUAGES").split(",").map((code) => code.trim()).filter(Boolean),
    replyLanguage: read("REPLY_LANGUAGE", "english"),
    replyVoice: read("REPLY_VOICE"),
    replyTimeoutMs: Number(read("REPLY_TIMEOUT_SECONDS", "180")) * 1000,
  };
}
