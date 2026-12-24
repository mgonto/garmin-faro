import { spawn } from "node:child_process";
import type { Config } from "./config.ts";

/** Transcribes a recording from the watch: Ogg/Opus, or WAV from a watch that can't record Opus. */
export async function transcribe(config: Config, recording: Buffer): Promise<string> {
  // A WAV sent while recording has no valid length in its header, so it is re-encoded first.
  const isWav = recording.subarray(0, 4).toString("latin1") === "RIFF";
  const audio = isWav ? await encodeOpus(recording) : recording;

  const form = new FormData();
  if (config.spokenLanguages.length > 0) {
    const options = JSON.stringify({ language_codes: config.spokenLanguages });
    form.append("config", new Blob([options], { type: "application/json" }));
  }
  form.append("audio", new Blob([new Uint8Array(audio)], { type: "audio/ogg" }), "watch.ogg");

  const response = await fetch(config.transcribeUrl, {
    method: "POST",
    headers: { Authorization: config.assemblyKey, "X-AAI-Model": "universal-3-6-pro" },
    body: form,
    signal: AbortSignal.timeout(35_000),
  });
  if (!response.ok) {
    throw new Error(`AssemblyAI transcription returned ${response.status}: ${await response.text()}`);
  }
  const result = (await response.json()) as { text?: string };
  return (result.text ?? "").trim();
}

/** Speaks text and returns it as Ogg/Opus, small enough for the watch's Bluetooth link. */
export async function speak(config: Config, text: string, language?: string): Promise<Buffer> {
  const response = await fetch(config.speechUrl, {
    method: "POST",
    headers: { Authorization: config.assemblyKey, "Content-Type": "application/json" },
    body: JSON.stringify({
      text,
      language: language ?? config.replyLanguage,
      // The chosen voice goes with the default language; others use their own default voice.
      ...(config.replyVoice && !language ? { voice_id: config.replyVoice } : {}),
      container: "wav",
      encoding: "pcm_s16le",
      sample_rate: 16000,
      stream: false,
    }),
    signal: AbortSignal.timeout(60_000),
  });
  if (!response.ok) {
    throw new Error(`AssemblyAI speech returned ${response.status}: ${await response.text()}`);
  }
  return encodeOpus(Buffer.from(await response.arrayBuffer()));
}

/** Converts WAV to mono 16 kHz Ogg/Opus at about 2 KB per second. */
export function encodeOpus(wav: Buffer): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const ffmpeg = spawn("ffmpeg", [
      "-hide_banner", "-loglevel", "error",
      "-i", "pipe:0",
      "-ac", "1", "-ar", "16000",
      "-c:a", "libopus", "-b:a", "16k", "-application", "voip",
      "-f", "ogg", "pipe:1",
    ]);
    const output: Buffer[] = [];
    let errors = "";
    ffmpeg.stdout.on("data", (data: Buffer) => output.push(data));
    ffmpeg.stderr.on("data", (data: Buffer) => { errors += data.toString(); });
    ffmpeg.stdin.on("error", () => {}); // the exit code reports the real problem
    ffmpeg.on("error", reject);
    ffmpeg.on("close", (code) => {
      if (code === 0) resolve(Buffer.concat(output));
      else reject(new Error(`ffmpeg failed (${code}): ${errors.trim()}`));
    });
    ffmpeg.stdin.end(wav);
  });
}
