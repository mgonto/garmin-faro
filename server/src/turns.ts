/** A message is one-way. A call turn waits for Faro to answer. */
export type Kind = "message" | "call";

export type State =
  | "uploading" // the watch is still sending audio
  | "working" // transcribing, or handing over to Faro
  | "waiting" // Faro has the turn and has not answered yet
  | "sent" // a message reached Faro; nothing more will happen
  | "ready" // Faro's reply can be shown and played
  | "failed";

export interface Exchange {
  user: string;
  faro: string;
}

export interface FaroNote {
  kind: Kind;
  turn_id: string;
  said: string;
  conversation: Exchange[];
}

export interface Services {
  transcribe(audio: Buffer): Promise<string>;
  notifyFaro(note: FaroNote): Promise<void>;
  speak(text: string, language?: string): Promise<Buffer>;
}

export interface TurnView {
  state: State;
  heard: string;
  reply: string;
  error: string;
  /** How many pieces of speech the watch should fetch. */
  parts: number;
}

/** A problem the caller can act on, as opposed to a bug. */
export class TurnError extends Error {}

export const LIMITS = {
  chunkBytes: 64 * 1024,
  turnBytes: 2 * 1024 * 1024,
  replyCharacters: 1500,
  /** The watch fetches speech in pieces because Garmin limits response sizes. */
  partBytes: 8 * 1024,
  openTurns: 50,
  rememberedExchanges: 10,
  keepMs: 30 * 60 * 1000,
};

const FINAL: ReadonlySet<State> = new Set(["sent", "ready", "failed"]);

class Turn {
  readonly createdAt = Date.now();
  readonly chunks = new Map<number, Buffer>();
  readonly id: string;
  state: State = "uploading";
  kind: Kind = "message";
  callId = "";
  heard = "";
  reply = "";
  error = "";
  speech: Buffer = Buffer.alloc(0);
  answered = false;
  timeout: NodeJS.Timeout | undefined;
  private listeners = new Set<() => void>();

  constructor(id: string) {
    this.id = id;
  }

  get bytes(): number {
    let total = 0;
    for (const chunk of this.chunks.values()) total += chunk.length;
    return total;
  }

  /** Moves to a new state, unless the turn already ended. */
  move(state: State): void {
    if (FINAL.has(this.state)) return;
    this.state = state;
    if (FINAL.has(state)) {
      clearTimeout(this.timeout);
      this.chunks.clear();
    }
    for (const listener of [...this.listeners]) listener();
  }

  fail(error: string): void {
    if (FINAL.has(this.state)) return;
    this.error = error;
    this.move("failed");
  }

  changed(waitMs: number): Promise<void> {
    return new Promise((resolve) => {
      const done = () => {
        clearTimeout(timer);
        this.listeners.delete(done);
        resolve();
      };
      const timer = setTimeout(done, waitMs);
      this.listeners.add(done);
    });
  }

  view(): TurnView {
    return {
      state: this.state,
      heard: this.heard,
      reply: this.reply,
      error: this.error,
      parts: Math.ceil(this.speech.length / LIMITS.partBytes),
    };
  }
}

export class Turns {
  private readonly turns = new Map<string, Turn>();
  private readonly calls = new Map<string, { exchanges: Exchange[]; usedAt: number }>();
  private readonly services: Services;
  private readonly replyTimeoutMs: number;
  private readonly log: (line: string) => void;

  constructor(services: Services, replyTimeoutMs: number, log: (line: string) => void = console.log) {
    this.services = services;
    this.replyTimeoutMs = replyTimeoutMs;
    this.log = log;
  }

  /** Stores one piece of a recording. Sending the same piece again is harmless. */
  addChunk(id: string, index: number, data: Buffer): void {
    this.forgetOld();
    let turn = this.turns.get(id);
    if (!turn) {
      if (this.turns.size >= LIMITS.openTurns) throw new TurnError("Too many open turns");
      turn = new Turn(id);
      this.turns.set(id, turn);
    }
    if (turn.state !== "uploading") throw new TurnError("This recording is already finished");
    if (data.length === 0 || data.length > LIMITS.chunkBytes) throw new TurnError("Bad chunk size");
    const replaced = turn.chunks.get(index)?.length ?? 0;
    if (turn.bytes - replaced + data.length > LIMITS.turnBytes) throw new TurnError("Recording is too long");
    turn.chunks.set(index, data);
  }

  /** Ends the recording and starts the hand-over to Faro. Calling it again is harmless. */
  finish(id: string, kind: Kind, chunkCount: number, callId: string): TurnView {
    const turn = this.get(id);
    if (turn.state !== "uploading") return turn.view();

    turn.kind = kind;
    turn.callId = callId;
    const pieces: Buffer[] = [];
    for (let index = 0; index < chunkCount; index++) {
      const piece = turn.chunks.get(index);
      if (!piece) {
        turn.fail("Recording arrived incomplete");
        return turn.view();
      }
      pieces.push(piece);
    }
    turn.move("working");
    void this.handOver(turn, Buffer.concat(pieces));
    return turn.view();
  }

  /** Returns the turn, waiting for a change when it is still in the state the watch last saw. */
  async look(id: string, seen: string, waitMs: number): Promise<TurnView> {
    const turn = this.get(id);
    if (turn.state === seen && !FINAL.has(turn.state)) await turn.changed(waitMs);
    return turn.view();
  }

  speechPart(id: string, part: number): Buffer {
    const { speech } = this.get(id);
    const start = part * LIMITS.partBytes;
    if (start >= speech.length) throw new TurnError("No such part");
    return speech.subarray(start, start + LIMITS.partBytes);
  }

  /** Called by Faro. Returns straight away; the speech is prepared in the background. */
  answer(id: string, text: string, language?: string): void {
    const turn = this.turns.get(id);
    const reply = text.trim();
    if (!turn || turn.kind !== "call") throw new TurnError("No open call turn has that turn_id");
    if (turn.answered) throw new TurnError("That turn already has a reply");
    if (turn.state !== "working" && turn.state !== "waiting") {
      throw new TurnError("The call is no longer waiting. Leave the answer in this chat instead");
    }
    if (!reply) throw new TurnError("The reply is empty");
    if (reply.length > LIMITS.replyCharacters) {
      throw new TurnError(`Keep the reply under ${LIMITS.replyCharacters} characters; it is read aloud`);
    }
    turn.answered = true;
    clearTimeout(turn.timeout);
    void this.prepareReply(turn, reply, language);
  }

  private async handOver(turn: Turn, audio: Buffer): Promise<void> {
    try {
      turn.heard = await this.services.transcribe(audio);
    } catch (error) {
      this.log(`turn ${turn.id}: ${String(error)}`);
      turn.fail("Couldn't transcribe that");
      return;
    }
    if (!turn.heard) {
      turn.fail("Didn't catch that");
      return;
    }

    try {
      await this.services.notifyFaro({
        kind: turn.kind,
        turn_id: turn.id,
        said: turn.heard,
        conversation: this.calls.get(turn.callId)?.exchanges ?? [],
      });
    } catch (error) {
      this.log(`turn ${turn.id}: ${String(error)}`);
      turn.fail("Couldn't reach Faro");
      return;
    }

    if (turn.kind === "message") {
      turn.move("sent");
    } else if (!turn.answered) {
      turn.timeout = setTimeout(() => turn.fail("Faro didn't answer in time"), this.replyTimeoutMs);
      turn.move("waiting");
    }
  }

  private async prepareReply(turn: Turn, reply: string, language?: string): Promise<void> {
    try {
      turn.speech = await this.services.speak(reply, language);
    } catch (error) {
      // The reply still shows as text on the watch.
      this.log(`turn ${turn.id}: ${String(error)}`);
    }
    turn.reply = reply;
    if (turn.callId) this.remember(turn.callId, { user: turn.heard, faro: reply });
    turn.move("ready");
  }

  private remember(callId: string, exchange: Exchange): void {
    const exchanges = [...(this.calls.get(callId)?.exchanges ?? []), exchange];
    this.calls.set(callId, {
      exchanges: exchanges.slice(-LIMITS.rememberedExchanges),
      usedAt: Date.now(),
    });
  }

  private get(id: string): Turn {
    const turn = this.turns.get(id);
    if (!turn) throw new TurnError("No such turn");
    return turn;
  }

  private forgetOld(): void {
    const cutoff = Date.now() - LIMITS.keepMs;
    for (const [id, turn] of this.turns) {
      if (turn.createdAt < cutoff) {
        turn.fail("Expired");
        this.turns.delete(id);
      }
    }
    for (const [id, call] of this.calls) if (call.usedAt < cutoff) this.calls.delete(id);
  }
}
