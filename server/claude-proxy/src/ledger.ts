// What each device has used this month, and what all devices have used today. Plain data and functions, so the
// Durable Objects that hold them stay thin and the rules are testable.
import type { AttestedKey } from "./attest";
import type { Feature } from "./validate";

/** Monthly uses per feature, as set in `wrangler.toml`. A feature missing from it has none (see `usesAllowed`). */
export type Allowance = Partial<Record<Feature, number>>;

export interface DeviceRecord {
  key?: AttestedKey;
  /** The highest counter accepted so far (0 after attestation). */
  counter: number;
  /** Counters below `counter`, within the window, already accepted: each request is served once. */
  recent?: number[];
  /** "2026-11": uses reset when the month changes (UTC). */
  month: string;
  used: Partial<Record<Feature, number>>;
  /**
   * Try-ons the check refused in `month` whose use was given back (see `giveBackRefusal`). Absent until the first,
   * and on records from before refusals were given back.
   */
  refusals?: number;
  /** The last UTC day the device used the AI, for the daily totals' count of phones. Absent until it first does. */
  seenDay?: string;
}

export function newDevice(now: Date): DeviceRecord {
  return { counter: 0, month: monthOf(now), used: {} };
}

/**
 * How far behind the newest accepted counter a request may still arrive. The device numbers its signatures in
 * order, but requests sent together (photos tagged a few at a time) reach the proxy in any order.
 */
export const COUNTER_WINDOW = 64;

/** Accepts an assertion's counter once, returning the updated record, or null for a replay or a stale counter. */
export function acceptCounter(record: DeviceRecord, counter: number): DeviceRecord | null {
  const recent = record.recent ?? [];
  if (counter > record.counter) {
    const floor = counter - COUNTER_WINDOW;
    return { ...record, counter, recent: [...recent, record.counter].filter((seen) => seen > floor && seen > 0) };
  }
  const stale = counter <= 0 || counter <= record.counter - COUNTER_WINDOW;
  if (stale || counter === record.counter || recent.includes(counter)) return null;
  return { ...record, recent: [...recent, counter] };
}

export function monthOf(date: Date): string {
  return date.toISOString().slice(0, 7);
}

export function dayOf(date: Date): string {
  return date.toISOString().slice(0, 10);
}

/** Takes one use of `feature` if the allowance has room, and says how many are left. */
export function takeUse(
  record: DeviceRecord,
  feature: Feature,
  allowance: Allowance,
  now: Date,
): { record: DeviceRecord; remaining: number } | null {
  const current = record.month === monthOf(now) ? record : newMonth(record, now);
  const used = current.used[feature] ?? 0;
  const allowed = usesAllowed(allowance, feature);
  if (used >= allowed) return null;
  return {
    record: { ...current, used: { ...current.used, [feature]: used + 1 } },
    remaining: allowed - used - 1,
  };
}

/** The record at its first use of a new month: nothing used, and no refusal given back yet. */
function newMonth(record: DeviceRecord, now: Date): DeviceRecord {
  const { refusals: _lastMonths, ...kept } = record;
  return { ...kept, month: monthOf(now), used: {} };
}

/**
 * How many try-ons the check refuses in a month have their use given back, per install or key (the ledger's
 * identity: an install ID on staging, an App Attest key on production). Past it a refused picture counts like a
 * shown one: Google is paid for each, and an install whose pictures are refused again and again mustn't draw without
 * end.
 */
export const refusalsGivenBack = 10;

/**
 * A try-on the check refused: its use goes back and the month's refusals count one more, while the month has fewer
 * than `refusalsGivenBack`. `month` is the month the use was taken in. Once the record has moved to a later month
 * that use went with the old month's count, so nothing is given back and nothing counted: the new month's uses and
 * its ten are for try-ons taken since.
 */
export function giveBackRefusal(record: DeviceRecord, month: string | undefined): { record: DeviceRecord; givenBack: boolean } {
  const refusals = record.refusals ?? 0;
  const used = record.used.tryon ?? 0;
  if ((month !== undefined && record.month !== month) || refusals >= refusalsGivenBack || used === 0) {
    return { record, givenBack: false };
  }
  return { record: { ...record, used: { ...record.used, tryon: used - 1 }, refusals: refusals + 1 }, givenBack: true };
}

/** How many uses of `feature` the device has left this month. */
export function usesLeft(record: DeviceRecord, feature: Feature, allowance: Allowance, now: Date): number {
  const used = record.month === monthOf(now) ? (record.used[feature] ?? 0) : 0;
  return Math.max(0, usesAllowed(allowance, feature) - used);
}

/** The start of the month after `now`'s, in UTC: when every monthly allowance starts again. */
function nextMonthStart(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1));
}

/** Every feature a device has a monthly allowance for, in the order the usage route lists them. */
export const monthlyFeatures: readonly Feature[] = ["tag", "stylist", "bag", "chat", "studio", "tryon"];

export interface FeatureUsage {
  used: number;
  allowed: number;
  /** Never below 0, also when the allowance was lowered below what was already used. */
  remaining: number;
}

/** What a device has used this month, read without taking anything (the usage route). */
export interface MonthlyUsage {
  asOf: Date;
  resetsAt: Date;
  features: Record<Feature, FeatureUsage>;
  refusals: { used: number; allowed: number };
}

/**
 * The record's counts as they stand at `now`. A record from an earlier month counts as nothing used and nothing given
 * back: the ledger moves to a new month only at its first use (`takeUse`), and a read mustn't wait for one.
 */
export function monthlyUsage(record: DeviceRecord, allowance: Allowance, now: Date): MonthlyUsage {
  const isThisMonth = record.month === monthOf(now);
  const features = Object.fromEntries(
    monthlyFeatures.map((feature): [Feature, FeatureUsage] => {
      const used = isThisMonth ? (record.used[feature] ?? 0) : 0;
      const allowed = usesAllowed(allowance, feature);
      return [feature, { used, allowed, remaining: Math.max(0, allowed - used) }];
    }),
  ) as Record<Feature, FeatureUsage>;
  return {
    asOf: now,
    resetsAt: nextMonthStart(now),
    features,
    refusals: { used: isThisMonth ? (record.refusals ?? 0) : 0, allowed: refusalsGivenBack },
  };
}

/**
 * A feature's monthly uses. The allowance is parsed from settings JSON, so a value can be missing (a feature added
 * to the app before the settings) or not a count at all: either gives 0 uses, never unlimited.
 */
function usesAllowed(allowance: Allowance, feature: Feature): number {
  const value: unknown = allowance[feature];
  return Number.isInteger(value) && (value as number) >= 0 ? (value as number) : 0;
}

/**
 * Gives a use back when Claude or Google failed, so a server error doesn't cost the user. With `month`, the month the
 * use was taken in, only to that month: a drawing started a minute before the month turned fails in the next one,
 * whose count is for uses taken since.
 */
export function returnUse(record: DeviceRecord, feature: Feature, month?: string): DeviceRecord {
  if (month !== undefined && record.month !== month) return record;
  const used = record.used[feature] ?? 0;
  return used > 0 ? { ...record, used: { ...record.used, [feature]: used - 1 } } : record;
}

export interface DailyRecord {
  day: string;
  tokens: number;
}

/** Whether today's spend across every device is still under the cap. */
export function underDailyCap(record: DailyRecord | undefined, cap: number, now: Date): boolean {
  return !record || record.day !== dayOf(now) || record.tokens < cap;
}

/**
 * Sets `tokens` of today's budget aside for a call that is about to be paid for some other way first (a try-on's
 * check, after Google has drawn): counted at once, so two requests can't both be promised the same room. Null, with
 * nothing counted, when today's spend and `tokens` don't both fit under the cap.
 */
export function reserveDailyTokens(
  record: DailyRecord | undefined,
  cap: number,
  tokens: number,
  now: Date,
): DailyRecord | null {
  const today = dayOf(now);
  const spent = record?.day === today ? record.tokens : 0;
  return spent + tokens < cap ? { day: today, tokens: spent + tokens } : null;
}

/**
 * Replaces what was set aside on `day` with what the call used (nothing, when it was never made). Past midnight the
 * reservation went with that day's count, so only what was used is added to the new day's.
 */
export function settleDailyTokens(
  record: DailyRecord | undefined,
  day: string,
  reserved: number,
  used: number,
  now: Date,
): DailyRecord {
  const today = dayOf(now);
  const spent = record?.day === today ? record.tokens : 0;
  return { day: today, tokens: Math.max(0, spent + used - (day === today ? reserved : 0)) };
}

export function addTokens(record: DailyRecord | undefined, tokens: number, now: Date): DailyRecord {
  const today = dayOf(now);
  return { day: today, tokens: (record?.day === today ? record.tokens : 0) + tokens };
}

/**
 * Pictures drawn today across every device: each costs the same, so they're counted, not weighed in tokens. Studio
 * photos have one count and try-ons another, each with its own cap, so neither can use up the other's day.
 */
export interface DailyImages {
  day: string;
  images: number;
}

/** Takes one of today's pictures if the budget has room, or returns null. */
export function takeDailyImage(record: DailyImages | undefined, cap: number, now: Date): DailyImages | null {
  const today = dayOf(now);
  const used = record?.day === today ? record.images : 0;
  return used < cap ? { day: today, images: used + 1 } : null;
}

/**
 * Gives one back to the day it was taken from (`day`, from `takeDailyImage`) when the photo wasn't drawn. Google can
 * answer after midnight; that day's count is someone else's.
 */
export function returnDailyImage(record: DailyImages | undefined, day: string): DailyImages | undefined {
  if (!record || record.day !== day || record.images === 0) return record;
  return { ...record, images: record.images - 1 };
}
