// The Cloudflare Worker: real storage (Durable Objects), real App Attest checks, the real Anthropic API and Google's
// image model, wired into `handle`. Settings come from wrangler.toml [vars]; the API keys and challenge secret are
// Worker secrets.
import Anthropic from "@anthropic-ai/sdk";
import { DurableObject } from "cloudflare:workers";
import rootPem from "./apple-app-attestation-root-ca.pem";
import { verifyAttestation, type AttestEnvironment, type AttestedKey } from "./attest";
import { ReceiptWaiters, type AttemptKind, type AttemptMarker, type AttemptStore } from "./attempt";
import { DeviceRules } from "./device";
import { handle, type Config, type Dependencies, type DeviceVerdict, type Proof, type StudioStart } from "./handler";
import {
  addTokens,
  reserveDailyTokens,
  returnDailyImage,
  settleDailyTokens,
  takeDailyImage,
  underDailyCap,
  type Allowance,
  type DailyImages,
  type DailyRecord,
  type DeviceRecord,
} from "./ledger";
import { judgeClient, withDeadline } from "./judge";
import { callGoogle } from "./studio";
import { callTryOn } from "./tryon";
import { countEvents, keepRecent, writeSnapshot, type Totals, type TotalsEvent } from "./totals";
import type { Feature } from "./validate";

export interface Env {
  ANTHROPIC_API_KEY: string;
  /** Google's Gemini API key, for studio photos and try-ons. */
  GOOGLE_API_KEY: string;
  /** Google's image model for studio photos, e.g. "gemini-nano-banana-2.1". */
  STUDIO_MODEL: string;
  /** Studio photos drawn per day across every device. */
  DAILY_IMAGE_CAP: string;
  /** Google's image model for try-ons, e.g. "gemini-nano-banana-3". */
  TRYON_MODEL: string;
  /** "true" turns the try-on routes on; anything else and they answer 404. */
  TRYON_ENABLED: string;
  /** Try-ons drawn per day across every device, counted apart from studio photos. */
  DAILY_TRYON_CAP: string;
  CHALLENGE_SECRET: string;
  /** Team ID and bundle ID, comma-separated when one Worker serves several builds. */
  APP_IDS: string;
  ATTEST_ENVIRONMENTS: string;
  ALLOWED_MODELS: string;
  /** JSON: uses per device per month, e.g. {"tag":200,"stylist":60,"bag":20,"studio":300,"tryon":30}. */
  ALLOWANCE: string;
  /** JSON allowance for devices without App Attest, or "" to require it (production). */
  UNATTESTED_ALLOWANCE: string;
  DAILY_TOKEN_CAP: string;
  /** "true" pauses every Claude call: the kill switch. */
  AI_PAUSED: string;
  /** Hours a studio photo or a try-on the phone didn't confirm is held for it. */
  STUDIO_HOLD_HOURS: string;
  /** The hold: studio photos and try-ons the phone didn't confirm, each deleted by KV itself when its time is up. */
  HELD: KVNamespace;
  /** The daily totals' snapshot, written by the hourly cron for `make usage` to read (key "totals"). */
  STATS: KVNamespace;
  DEVICES: DurableObjectNamespace<DeviceLedgerObject>;
  DAILY: DurableObjectNamespace<DailyLedgerObject>;
}

/** The server-side fallback beta the app opts into (see the app's ClaudeClient). */
const betas = ["server-side-fallback-2026-07-01"];

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    return handle(request, dependencies(env, ctx));
  },
  /** Hourly (wrangler.toml's cron): the daily totals, copied to Workers KV for `make usage`. No public endpoint. */
  async scheduled(controller: ScheduledController, env: Env): Promise<void> {
    await writeSnapshot(daily(env), env.STATS, new Date(controller.scheduledTime));
  },
} satisfies ExportedHandler<Env>;

function daily(env: Env): DurableObjectStub<DailyLedgerObject> {
  return env.DAILY.get(env.DAILY.idFromName("all-devices"));
}

function config(env: Env): Config {
  return {
    appIds: list(env.APP_IDS),
    attestEnvironments: list(env.ATTEST_ENVIRONMENTS) as AttestEnvironment[],
    allowedModels: list(env.ALLOWED_MODELS),
    allowance: JSON.parse(env.ALLOWANCE) as Allowance,
    unattestedAllowance: env.UNATTESTED_ALLOWANCE ? (JSON.parse(env.UNATTESTED_ALLOWANCE) as Allowance) : null,
    dailyTokenCap: Number(env.DAILY_TOKEN_CAP),
    paused: env.AI_PAUSED === "true",
    challengeSecret: env.CHALLENGE_SECRET,
    maxBodyBytes: 4_500_000,
    dailyImageCap: Number(env.DAILY_IMAGE_CAP),
    maxStudioBytes: 2_000_000,
    tryOnEnabled: env.TRYON_ENABLED === "true",
    dailyTryOnCap: Number(env.DAILY_TRYON_CAP),
  };
}

/** How long Google may take to draw one photo before the use is given back. A try-on's time is the handler's to say. */
const studioTimeoutMs = 60_000;

function dependencies(env: Env, ctx: ExecutionContext): Dependencies {
  const settings = config(env);
  const today = () => daily(env);
  return {
    config: settings,
    device: (name) => env.DEVICES.get(env.DEVICES.idFromName(name)),
    underDailyCap: () => today().underCap(settings.dailyTokenCap),
    addTokens: (tokens) => today().add(tokens),
    async verifyAttestation(keyId, attestation, challenge) {
      let lastError: unknown;
      for (const appId of settings.appIds) {
        try {
          return await verifyAttestation({
            keyId,
            attestation,
            challenge,
            appId,
            environments: settings.attestEnvironments,
            rootPem,
          });
        } catch (cause) {
          lastError = cause;
        }
      }
      throw lastError;
    },
    takeDailyImage: () => today().takeImage(settings.dailyImageCap),
    returnDailyImage: (day) => today().returnImage(day),
    tryOn: {
      call: (request, timeoutMs) =>
        callTryOn(request, {
          apiKey: env.GOOGLE_API_KEY,
          model: env.TRYON_MODEL,
          timeoutMs,
          fetch: (input, init) => fetch(input, init),
        }),
      takeDaily: () => today().takeTryOn(settings.dailyTryOnCap ?? 0),
      returnDaily: (day) => today().returnTryOn(day),
      reserveTokens: (tokens) => today().reserve(settings.dailyTokenCap, tokens),
      settleTokens: (day, reserved, used) => today().settle(day, reserved, used),
    },
    totals: { count: (day, events) => today().count(day, events) },
    callStudio: (request) =>
      callGoogle(request, {
        apiKey: env.GOOGLE_API_KEY,
        model: env.STUDIO_MODEL,
        timeoutMs: studioTimeoutMs,
        // A wrapper, not `fetch` itself: the Workers runtime refuses `fetch` called with another `this`.
        fetch: (input, init) => fetch(input, init),
      }),
    async callJudge(body, timeoutMs) {
      // No retry and no logging (see judgeClient); the deadline runs until the reply is read.
      const client = judgeClient(env.ANTHROPIC_API_KEY);
      const params = { ...body, betas } as unknown as Anthropic.Beta.Messages.MessageCreateParamsNonStreaming;
      const message = await withDeadline(
        (signal) => client.beta.messages.create(params, { signal, maxRetries: 0 }),
        timeoutMs,
      );
      return { message, tokens: message.usage.input_tokens + message.usage.output_tokens };
    },
    now: () => Date.now(),
    attempts: {
      hold: {
        put: (key, value, ttlSeconds) => env.HELD.put(key, value, { expirationTtl: ttlSeconds }),
        get: (key) => env.HELD.get(key),
        delete: (key) => env.HELD.delete(key),
      },
      holdHours: Number(env.STUDIO_HOLD_HOURS),
      waitUntil: (work) => ctx.waitUntil(work),
    },
    async callClaude(body) {
      const client = new Anthropic({ apiKey: env.ANTHROPIC_API_KEY, maxRetries: 1 });
      try {
        const params = { ...body, betas } as unknown as Anthropic.Beta.Messages.MessageCreateParamsNonStreaming;
        const message = await client.beta.messages.create(params);
        return { status: 200, body: message, tokens: message.usage.input_tokens + message.usage.output_tokens };
      } catch (cause) {
        if (cause instanceof Anthropic.APIError && typeof cause.status === "number") {
          return { status: cause.status, body: cause.error ?? { type: "error", error: { type: "api_error" } }, tokens: 0 };
        }
        throw cause;
      }
    },
  };
}

function list(value: string): string[] {
  return value
    .split(",")
    .map((part) => part.trim())
    .filter(Boolean);
}

/**
 * Where an attempt's marker is kept in the device's storage, before its name: a studio photo's is its UUID, a
 * try-on's "tryon:" and its UUID (`attemptName`).
 */
const attemptPrefix = "attempt:";

/** One per device, named by its App Attest key ID (or install ID on Staging). */
export class DeviceLedgerObject extends DurableObject<Env> {
  /**
   * Requests waiting for the phone's receipt, in memory: a pending call and its timer keep the object in memory
   * (Cloudflare's Durable Object lifecycle). Lost if the object restarts; the waiting request then holds the drawing.
   */
  private readonly receipts = new ReceiptWaiters();

  private rules(): DeviceRules {
    const settings = config(this.env);
    const storage = this.ctx.storage;
    return new DeviceRules(
      { get: () => storage.get<DeviceRecord>("record"), put: (record) => storage.put("record", record) },
      settings.allowance,
      settings.unattestedAllowance,
      () => new Date(),
      { store: attemptStore(storage), receipts: this.receipts },
    );
  }

  register(key: AttestedKey): Promise<boolean> {
    return this.ctx.blockConcurrencyWhile(() => this.rules().register(key));
  }

  authorize(assertion: string, clientData: Uint8Array, feature: Feature, appIds: string[]): Promise<DeviceVerdict> {
    // Serialized, so two requests can't both pass with the same counter.
    return this.ctx.blockConcurrencyWhile(() => this.rules().authorize(assertion, clientData, feature, appIds));
  }

  authorizeUnattested(feature: Feature): Promise<DeviceVerdict> {
    return this.ctx.blockConcurrencyWhile(() => this.rules().authorizeUnattested(feature));
  }

  returnUse(feature: Feature, month: string): Promise<void> {
    return this.ctx.blockConcurrencyWhile(() => this.rules().returnUse(feature, month));
  }

  usage(proof: Proof): ReturnType<DeviceRules["usage"]> {
    // Serialized: the assertion's counter is checked and kept in the same step as the read.
    return this.ctx.blockConcurrencyWhile(() => this.rules().usage(proof));
  }

  beginStudio(proof: Proof, attempt: string, digest: string, mayDraw: boolean, kind: AttemptKind): Promise<StudioStart> {
    // Serialized: the counter, the marker and the use are decided together, so two asks for one attempt can't both
    // draw.
    return this.ctx.blockConcurrencyWhile(() => this.rules().beginStudio(proof, attempt, digest, mayDraw, kind));
  }

  abandonStudio(attempt: string, claim: string, kind: AttemptKind): Promise<boolean> {
    return this.ctx.blockConcurrencyWhile(() => this.rules().abandonStudio(attempt, claim, kind));
  }

  settleStudio(
    attempt: string,
    claim: string,
    from: "drawing" | "held",
    to: "held" | "done",
    kind: AttemptKind,
  ): Promise<boolean> {
    return this.ctx.blockConcurrencyWhile(() => this.rules().settleStudio(attempt, claim, from, to, kind));
  }

  receiveStudio(proof: Proof, attempt: string, kind: AttemptKind): ReturnType<DeviceRules["receiveStudio"]> {
    return this.ctx.blockConcurrencyWhile(() => this.rules().receiveStudio(proof, attempt, kind));
  }

  refuseTryOn(attempt: string, claim: string, proof: Proof["kind"]): ReturnType<DeviceRules["refuseTryOn"]> {
    // Serialized: the marker, the use and the month's refusals change together, so two refusals at once can't both
    // be the tenth.
    return this.ctx.blockConcurrencyWhile(() => this.rules().refuseTryOn(attempt, claim, proof));
  }

  markSeen(day: string): Promise<"new" | "returning" | null> {
    return this.ctx.blockConcurrencyWhile(() => this.rules().markSeen(day));
  }

  awaitReceipt(attempt: string, ms: number, kind: AttemptKind): Promise<boolean> {
    // Not serialized: it waits up to 25 s, and the receipt has to get in meanwhile.
    return this.rules().awaitReceipt(attempt, ms, kind);
  }

  async alarm(): Promise<void> {
    await this.ctx.blockConcurrencyWhile(() => this.rules().sweep());
  }
}

function attemptStore(storage: DurableObjectStorage): AttemptStore {
  const key = (attempt: string) => attemptPrefix + attempt;
  return {
    marker: (attempt) => storage.get<AttemptMarker>(key(attempt)),
    async write({ record, attempt, marker }) {
      // Issued with no await between them, so storage writes them together, atomically (write coalescing).
      const puts: Record<string, unknown> = {};
      if (record) puts.record = record;
      if (marker) puts[key(attempt)] = marker;
      const writes: Promise<unknown>[] = [];
      if (Object.keys(puts).length > 0) writes.push(storage.put(puts));
      if (!marker) writes.push(storage.delete(key(attempt)));
      await Promise.all(writes);
    },
    async markers() {
      const listed = await storage.list<AttemptMarker>({ prefix: attemptPrefix });
      return [...listed].map(([name, marker]): [string, AttemptMarker] => [name.slice(attemptPrefix.length), marker]);
    },
    async remove(attempts) {
      // At most 128 keys per delete.
      for (let start = 0; start < attempts.length; start += 128) {
        await storage.delete(attempts.slice(start, start + 128).map(key));
      }
    },
    async armAlarm(at) {
      const current = await storage.getAlarm();
      if (current === null || current > at) await storage.setAlarm(at);
    },
  };
}

/**
 * One for everyone: tokens spent today against the daily cap, and studio photos and try-ons drawn today, each against
 * its own.
 */
export class DailyLedgerObject extends DurableObject<Env> {
  async underCap(cap: number): Promise<boolean> {
    return underDailyCap(await this.ctx.storage.get<DailyRecord>("today"), cap, new Date());
  }

  /**
   * Serialized, so two try-ons can't both be given the last room for a check. The day the tokens were set aside on,
   * or null when they don't fit.
   */
  reserve(cap: number, tokens: number): Promise<string | null> {
    return this.ctx.blockConcurrencyWhile(async () => {
      const reserved = reserveDailyTokens(await this.ctx.storage.get<DailyRecord>("today"), cap, tokens, new Date());
      if (reserved) await this.ctx.storage.put("today", reserved);
      return reserved?.day ?? null;
    });
  }

  settle(day: string, reserved: number, used: number): Promise<void> {
    return this.ctx.blockConcurrencyWhile(async () => {
      const record = await this.ctx.storage.get<DailyRecord>("today");
      await this.ctx.storage.put("today", settleDailyTokens(record, day, reserved, used, new Date()));
    });
  }

  async add(tokens: number): Promise<void> {
    const storage = this.ctx.storage;
    await storage.put("today", addTokens(await storage.get<DailyRecord>("today"), tokens, new Date()));
  }

  takeImage(cap: number): Promise<string | null> {
    return this.take("images", cap);
  }

  returnImage(day: string): Promise<void> {
    return this.giveBack("images", day);
  }

  /** Try-ons have their own count, "tryons": a day of them leaves the day's studio photos as they are. */
  takeTryOn(cap: number): Promise<string | null> {
    return this.take("tryons", cap);
  }

  returnTryOn(day: string): Promise<void> {
    return this.giveBack("tryons", day);
  }

  /** Serialized, so two requests can't both take the last one of the day. The day it counted against, or null. */
  private take(count: "images" | "tryons", cap: number): Promise<string | null> {
    return this.ctx.blockConcurrencyWhile(async () => {
      const taken = takeDailyImage(await this.ctx.storage.get<DailyImages>(count), cap, new Date());
      if (taken) await this.ctx.storage.put(count, taken);
      return taken?.day ?? null;
    });
  }

  private giveBack(count: "images" | "tryons", day: string): Promise<void> {
    return this.ctx.blockConcurrencyWhile(async () => {
      const returned = returnDailyImage(await this.ctx.storage.get<DailyImages>(count), day);
      if (returned) await this.ctx.storage.put(count, returned);
    });
  }

  /**
   * Adds to the usage totals (totals.ts), under the day the caller decided. Kept apart from "today", "images" and
   * "tryons": the caps read only those.
   */
  count(day: string, events: TotalsEvent[]): Promise<void> {
    return this.ctx.blockConcurrencyWhile(async () => {
      await this.ctx.storage.put("totals", countEvents(await this.ctx.storage.get<Totals>("totals"), day, events));
    });
  }

  /** The totals without days past keeping, which are dropped from storage too. */
  snapshot(today: string): Promise<Totals> {
    return this.ctx.blockConcurrencyWhile(async () => {
      const kept = keepRecent(await this.ctx.storage.get<Totals>("totals"), today);
      await this.ctx.storage.put("totals", kept);
      return kept;
    });
  }
}
