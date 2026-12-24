import type { Config } from "./config.ts";
import type { FaroNote } from "./turns.ts";

/** Starts Faro's routine. A 200 means the run started, not that it finished. */
export async function notifyFaro(config: Config, note: FaroNote): Promise<void> {
  const response = await fetch(config.webhookUrl, {
    method: "POST",
    headers: { Authorization: `Bearer ${config.webhookKey}`, "Content-Type": "application/json" },
    body: JSON.stringify({ source: "garmin-watch", ...note }),
    signal: AbortSignal.timeout(20_000),
  });
  if (response.status !== 200) {
    throw new Error(`Faro's webhook returned ${response.status}: ${await response.text()}`);
  }
}
