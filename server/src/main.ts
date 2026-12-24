import { speak, transcribe } from "./assemblyai.ts";
import { loadConfig } from "./config.ts";
import { notifyFaro } from "./faro.ts";
import { createRelay } from "./http.ts";
import { Turns } from "./turns.ts";

const config = loadConfig();

const turns = new Turns(
  {
    transcribe: (audio) => transcribe(config, audio),
    notifyFaro: (note) => notifyFaro(config, note),
    speak: (text, language) => speak(config, text, language),
  },
  config.replyTimeoutMs,
);

createRelay(turns, { watch: config.watchToken, mcp: config.mcpToken }).listen(config.port, () => {
  console.log(`Relay listening on port ${config.port}`);
});
