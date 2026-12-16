// Daily usage totals across every phone, for the owner's report (`make usage`): how many phones used the AI, what
// each feature served, and the tokens and images it took. Plain data and functions, so the Durable Object that keeps
// them stays thin. Nothing in them names a device.
import type { Feature } from "./validate";

/** Where Claude's tokens went: a feature, the studio judge, or try-on's check. */
export type TokenLine = Feature | "judge" | "tryon_judge";

export interface TokenCounts {
  input: number;
  output: number;
  cache_read: number;
  cache_write: number;
}

export interface DayTotals {
  /** Installs that used an AI feature that day. Summed over days, install-days, not installs. */
  phones: number;
  /** Of those, seen for the first time. */
  new_phones: number;
  /** Requests served: a use taken and not given back. */
  requests: Partial<Record<Feature, number>>;
  /** Claude's measured tokens, per line and per model that answered. */
  tokens: Partial<Record<TokenLine, Record<string, TokenCounts>>>;
  /** Studio drawings Google returned. */
  images: number;
  /** Held studio drawings the phone confirmed. */
  pickups: number;
  /**
   * Try-on pictures Google returned, the input tokens it counted for them, and held ones the phone confirmed. Kept
   * apart from studio's: they're another model at another price. Absent on a day with none, as on every day counted
   * before try-on, whose `images` and `pickups` are all studio's.
   */
  tryon_images?: number;
  tryon_input_tokens?: number;
  /** Google's thinking before it draws, billed apart from the input. */
  tryon_thought_tokens?: number;
  tryon_pickups?: number;
}

/** Per UTC day, "2026-12-10". */
export type Totals = Record<string, DayTotals>;

/** One model's share of a reply's usage. */
export interface ModelUsage extends TokenCounts {
  model: string;
}

export type TotalsEvent =
  | { kind: "request"; feature: Feature }
  | { kind: "tokens"; line: TokenLine; usage: ModelUsage }
  | { kind: "image" }
  | { kind: "pickup" }
  | { kind: "tryon_image"; inputTokens: number; thoughtTokens: number }
  /** Google answered a try-on with no picture, and still billed what it read and thought. */
  | { kind: "tryon_no_image"; inputTokens: number; thoughtTokens: number }
  | { kind: "tryon_pickup" }
  | { kind: "phone"; isNew: boolean };

/** Days kept: older ones are dropped when the snapshot is taken. */
export const totalsKeepDays = 90;

function emptyDay(): DayTotals {
  return { phones: 0, new_phones: 0, requests: {}, tokens: {}, images: 0, pickups: 0 };
}

/** `events` added to `day`'s totals; a day not seen yet starts empty. Returns new objects, never changing `totals`. */
export function countEvents(totals: Totals | undefined, day: string, events: TotalsEvent[]): Totals {
  const current = totals?.[day];
  const counted: DayTotals = current
    ? { ...current, requests: { ...current.requests }, tokens: copyTokens(current.tokens) }
    : emptyDay();
  for (const event of events) {
    switch (event.kind) {
      case "request":
        counted.requests[event.feature] = (counted.requests[event.feature] ?? 0) + 1;
        break;
      case "tokens": {
        const line = (counted.tokens[event.line] ??= {});
        const { model, ...usage } = event.usage;
        const sum = line[model] ?? { input: 0, output: 0, cache_read: 0, cache_write: 0 };
        line[model] = {
          input: sum.input + usage.input,
          output: sum.output + usage.output,
          cache_read: sum.cache_read + usage.cache_read,
          cache_write: sum.cache_write + usage.cache_write,
        };
        break;
      }
      case "image":
        counted.images += 1;
        break;
      case "pickup":
        counted.pickups += 1;
        break;
      case "tryon_image":
        counted.tryon_images = (counted.tryon_images ?? 0) + 1;
        counted.tryon_input_tokens = (counted.tryon_input_tokens ?? 0) + event.inputTokens;
        counted.tryon_thought_tokens = (counted.tryon_thought_tokens ?? 0) + event.thoughtTokens;
        break;
      case "tryon_no_image":
        counted.tryon_input_tokens = (counted.tryon_input_tokens ?? 0) + event.inputTokens;
        counted.tryon_thought_tokens = (counted.tryon_thought_tokens ?? 0) + event.thoughtTokens;
        break;
      case "tryon_pickup":
        counted.tryon_pickups = (counted.tryon_pickups ?? 0) + 1;
        break;
      case "phone":
        counted.phones += 1;
        if (event.isNew) counted.new_phones += 1;
        break;
    }
  }
  return { ...totals, [day]: counted };
}

function copyTokens(tokens: DayTotals["tokens"]): DayTotals["tokens"] {
  const copied: DayTotals["tokens"] = {};
  for (const [line, models] of Object.entries(tokens) as [TokenLine, Record<string, TokenCounts>][]) {
    copied[line] = { ...models };
  }
  return copied;
}

/** The last `days` days up to `today`, today included. */
export function keepRecent(totals: Totals | undefined, today: string, days = totalsKeepDays): Totals {
  const first = new Date(Date.parse(`${today}T00:00:00Z`) - (days - 1) * 86_400_000).toISOString().slice(0, 10);
  return Object.fromEntries(Object.entries(totals ?? {}).filter(([day]) => day >= first));
}

/**
 * What a Messages API reply used, per model that ran. With server-side fallback the top-level `usage` describes only
 * the attempt that produced the reply; `usage.iterations` records every attempt, a declined one included, under its
 * own model (platform.claude.com/docs/en/build-with-claude/refusals-and-fallback, "Billing and rate limits", read
 * 2026-12-10). So the attempts are counted when they're there, and the top level otherwise. An attempt declined
 * before any output is billed only in some refusal categories, so its tokens may be counted and not billed.
 * Compaction and advisor entries aren't attempts at the reply and aren't counted; the proxy asks for neither.
 */
export function usageOf(message: unknown): ModelUsage[] {
  if (!isObject(message) || !isObject(message.usage)) return [];
  const { usage } = message;
  const attempts = Array.isArray(usage.iterations)
    ? usage.iterations.filter(
        (entry): entry is Record<string, unknown> =>
          isObject(entry) && (entry.type === "message" || entry.type === "fallback_message") && typeof entry.model === "string",
      )
    : [];
  if (attempts.length > 0) return attempts.map((entry) => counts(entry, entry.model as string));
  return typeof message.model === "string" ? [counts(usage, message.model)] : [];
}

function counts(usage: Record<string, unknown>, model: string): ModelUsage {
  const count = (value: unknown) => (typeof value === "number" && Number.isFinite(value) && value > 0 ? value : 0);
  return {
    model,
    input: count(usage.input_tokens),
    output: count(usage.output_tokens),
    cache_read: count(usage.cache_read_input_tokens),
    cache_write: count(usage.cache_creation_input_tokens),
  };
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** What `make usage` reads from Workers KV. */
export interface Snapshot {
  written_at: string;
  days: Totals;
}

export const snapshotKey = "totals";

/**
 * The cron's work: the daily object drops days past keeping and hands over the rest, written here as one JSON value
 * with when it was written. Outside the object, so a slow KV write can't hold up the caps it keeps.
 */
export async function writeSnapshot(
  daily: { snapshot(today: string): Promise<Totals> },
  stats: { put(key: string, value: string): Promise<void> },
  now: Date,
): Promise<void> {
  const days = await daily.snapshot(now.toISOString().slice(0, 10));
  const snapshot: Snapshot = { written_at: now.toISOString(), days };
  await stats.put(snapshotKey, JSON.stringify(snapshot));
}
