#!/usr/bin/env node
// Prints the proxy's daily usage totals: what phones used FitMe's AI, per day and per month, with an estimated cost.
// Reads the snapshot the proxy's hourly cron writes to Workers KV (binding STATS, key "totals"), with the wrangler
// you're signed in to. Usage: node scripts/usage.mjs [--env production|staging] [--file snapshot.json]
// (make usage ENV=staging). The cost is an estimate from list prices; the bills are the truth.
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

/**
 * Dollars per million tokens, read from https://platform.claude.com/docs/en/about-claude/pricing on 2026-12-10.
 * Cache writes at the 5-minute rate: the reply doesn't say which. Haiku 5.5 at its price for prompts up to 100,000
 * tokens. A model not here prints its tokens and "no price".
 */
export const PRICES = {
  "claude-opus-5-5": { input: 4, output: 20, cache_read: 0.2, cache_write: 5 },
  "claude-opus-5": { input: 5, output: 25, cache_read: 0.5, cache_write: 6.25 },
  "claude-sonnet-5-5": { input: 2, output: 10, cache_read: 0.1, cache_write: 2.5 },
  "claude-haiku-5-5": { input: 0.1, output: 0.5, cache_read: 0.01, cache_write: 0.125 },
  "claude-fable-5-2": { input: 8, output: 40, cache_read: 0.2, cache_write: 10 },
};

/** Dollars per studio drawing from Google's image model: the owner's figure. */
export const IMAGE_PRICE = 0.04;

/**
 * Try-on pictures are drawn by Nano Banana 3, at its own price: dollars per picture at 1K, per million input tokens
 * (the photo of the person and the pieces), and per million of the tokens it thinks with before drawing. Google's
 * pricing page, read on 2026-12-16.
 */
export const TRYON_IMAGE_PRICE = 0.0336;
export const TRYON_INPUT_PRICE = 1.5;
export const TRYON_THOUGHT_PRICE = 7.5;

/** The day and month tables' columns. Try-on isn't one: it has its own row under "by feature", and is in the cost. */
const FEATURES = ["tag", "stylist", "bag", "chat", "studio"];
const DAYS_SHOWN = 30;
const snapshotKey = "totals";

/** The text `make usage` prints for a snapshot (`null` when there's none yet). */
export function report(snapshot, environment) {
  const days = snapshot?.days ?? {};
  const dates = Object.keys(days).sort().reverse();
  if (dates.length === 0) {
    // Written and empty: the cron ran, and no phone has used the AI since the totals began.
    return snapshot?.written_at
      ? `No AI use recorded on ${environment} yet (checked ${snapshot.written_at}; the totals refresh hourly).`
      : `No usage totals for ${environment} yet: the proxy writes them hourly once it's deployed.`;
  }

  const rows = dates.slice(0, DAYS_SHOWN).map((date) => row(date, sum([days[date]])));
  const months = monthsOf(snapshot.written_at).map(({ label, month }) => ({
    label: `${label} ${month}`,
    month,
    total: sum(dates.filter((date) => date.startsWith(month)).map((date) => days[date])),
  }));
  const thisMonth = months[0];

  const lines = [
    `FitMe usage, ${environment}. Snapshot written ${snapshot.written_at}.`,
    "Costs are estimates from list prices; the Anthropic and Google bills are the truth.",
    "",
    table(["Day", "Phones", "New", ...FEATURES, "Tokens in", "Tokens out", "Images", "Pickups", "Cost $"], rows),
    "",
    "Months (phones summed over days: phone-days, not phones):",
    table(
      ["Month", "Phone-days", "New", ...FEATURES, "Tokens in", "Tokens out", "Images", "Pickups", "Cost $"],
      months.map(({ label, total }) => row(label, total)),
    ),
    "",
    `This month by feature (${thisMonth.month}):`,
    table(["Feature", "Requests", "Tokens in", "Tokens out", "Cost $"], featureRows(thisMonth.total)),
    `The studio row includes the judge's tokens and its images at $${IMAGE_PRICE} each.`,
    tryOnNote(thisMonth.total),
  ];
  // By month: the 30 days shown all fall in this month or the last, so every starred day is under one of them.
  const unpriced = months.flatMap(({ label, total }) =>
    Object.entries(merge(Object.values(total.tokens)))
      .filter(([model]) => !PRICES[model])
      .map(([model, counts]) => `  ${label}, ${model}: ${tokensIn(counts)} in, ${counts.output} out (no price)`),
  );
  if (unpriced.length > 0) lines.push("", "* Not in the cost, no price for these models:", ...unpriced);
  return lines.join("\n");
}

/** This month and the one before, by when the snapshot was written (UTC). */
function monthsOf(writtenAt) {
  const written = new Date(writtenAt);
  const month = (date) => date.toISOString().slice(0, 7);
  const before = new Date(Date.UTC(written.getUTCFullYear(), written.getUTCMonth() - 1, 1));
  return [
    { label: "This month", month: month(written) },
    { label: "Last month", month: month(before) },
  ];
}

/**
 * Days added up, the tokens still by line (a feature, the judge, or try-on's check) and model. A day counted before
 * try-on has none of its fields: its images and pickups are all studio's.
 */
function sum(dayTotals) {
  const tryOn = { images: 0, inputTokens: 0, thoughtTokens: 0, pickups: 0 };
  const total = { phones: 0, new_phones: 0, requests: {}, tokens: {}, images: 0, pickups: 0, tryOn };
  for (const day of dayTotals) {
    total.phones += day.phones ?? 0;
    total.new_phones += day.new_phones ?? 0;
    total.images += day.images ?? 0;
    total.pickups += day.pickups ?? 0;
    total.tryOn.images += day.tryon_images ?? 0;
    total.tryOn.inputTokens += day.tryon_input_tokens ?? 0;
    total.tryOn.thoughtTokens += day.tryon_thought_tokens ?? 0;
    total.tryOn.pickups += day.tryon_pickups ?? 0;
    for (const [feature, count] of Object.entries(day.requests ?? {})) {
      total.requests[feature] = (total.requests[feature] ?? 0) + count;
    }
    for (const [line, models] of Object.entries(day.tokens ?? {})) {
      total.tokens[line] = merge([total.tokens[line] ?? {}, models]);
    }
  }
  return total;
}

/** Token counts by model, added up across several lines or days. */
function merge(byModels) {
  const merged = {};
  for (const models of byModels) {
    for (const [model, counts] of Object.entries(models)) {
      const sofar = (merged[model] ??= { input: 0, output: 0, cache_read: 0, cache_write: 0 });
      for (const field of Object.keys(sofar)) sofar[field] += counts[field] ?? 0;
    }
  }
  return merged;
}

/** Every input token: uncached, read from the cache and written to it. */
function tokensIn(counts) {
  return counts.input + counts.cache_read + counts.cache_write;
}

/** Tokens and their cost over some models' counts; `missing` when a model has no price, so it isn't in the cost. */
function priced(models) {
  const out = { tokensIn: 0, tokensOut: 0, cost: 0, missing: false };
  for (const [model, counts] of Object.entries(models)) {
    out.tokensIn += tokensIn(counts);
    out.tokensOut += counts.output;
    const price = PRICES[model];
    if (!price) {
      out.missing = true;
      continue;
    }
    for (const field of Object.keys(price)) out.cost += (counts[field] * price[field]) / 1_000_000;
  }
  return out;
}

/** What Google's try-on pictures cost: each picture, and the input and thinking tokens it counted for them. */
function tryOnImageCost(tryOn) {
  const tokens = tryOn.inputTokens * TRYON_INPUT_PRICE + tryOn.thoughtTokens * TRYON_THOUGHT_PRICE;
  return tryOn.images * TRYON_IMAGE_PRICE + tokens / 1_000_000;
}

function tryOnNote(total) {
  const { images, inputTokens, thoughtTokens, pickups } = total.tryOn;
  return (
    `The tryon row includes its check's tokens, and its ${images} pictures at $${TRYON_IMAGE_PRICE} each with ` +
    `Google's ${inputTokens} input tokens at $${TRYON_INPUT_PRICE} a million and ${thoughtTokens} thinking tokens ` +
    `at $${TRYON_THOUGHT_PRICE} a million (${pickups} picked up from the hold).`
  );
}

function dollars(cost, missing) {
  return `${cost.toFixed(2)}${missing ? "*" : ""}`;
}

/** One line of the day or month table. */
function row(label, total) {
  const tokens = priced(merge(Object.values(total.tokens)));
  return [
    label,
    total.phones,
    total.new_phones,
    ...FEATURES.map((feature) => total.requests[feature] ?? 0),
    tokens.tokensIn,
    tokens.tokensOut,
    total.images,
    total.pickups,
    dollars(tokens.cost + total.images * IMAGE_PRICE + tryOnImageCost(total.tryOn), tokens.missing),
  ];
}

/**
 * One line per feature and a total. The judge and the images belong to the studio; try-on has its own check and its
 * own pictures, priced apart.
 */
function featureRows(total) {
  const lines = [...FEATURES, "tryon"].map((feature) => {
    const judge = { studio: "judge", tryon: "tryon_judge" }[feature];
    const tokens = priced(merge([total.tokens[feature] ?? {}, ...(judge ? [total.tokens[judge] ?? {}] : [])]));
    const images = { studio: total.images * IMAGE_PRICE, tryon: tryOnImageCost(total.tryOn) }[feature] ?? 0;
    return { feature, requests: total.requests[feature] ?? 0, ...tokens, cost: tokens.cost + images };
  });
  const add = (key) => lines.reduce((sofar, line) => sofar + line[key], 0);
  const cells = (label, line) => [label, line.requests, line.tokensIn, line.tokensOut, dollars(line.cost, line.missing)];
  const all = { requests: add("requests"), tokensIn: add("tokensIn"), tokensOut: add("tokensOut"), cost: add("cost") };
  return [
    ...lines.map((line) => cells(line.feature, line)),
    cells("Total", { ...all, missing: lines.some((line) => line.missing) }),
  ];
}

function table(header, rows) {
  const all = [header, ...rows].map((cells) => cells.map(String));
  const widths = header.map((_, column) => Math.max(...all.map((cells) => cells[column].length)));
  return all
    .map((cells) => cells.map((cell, column) => (column === 0 ? cell.padEnd(widths[column]) : cell.padStart(widths[column]))).join("  "))
    .join("\n");
}

/** wrangler run in the proxy's folder: its stdout, or the error `execFileSync` throws, with wrangler's output. */
function wrangler(args) {
  const proxy = new URL("../server/claude-proxy/", import.meta.url);
  return execFileSync("npx", args, { cwd: proxy, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
}

/**
 * The snapshot in Workers KV, or null when there's none yet. Listed first because `key get` on a missing key fails
 * the way a broken read does (exit 1, a 404), so an empty list is the only sure sign of "nothing yet".
 */
export function readSnapshot(environment, run = wrangler) {
  const where = ["--binding", "STATS", "--env", environment, "--remote"];
  const listed = call(run, ["wrangler", "kv", "key", "list", ...where, "--prefix", snapshotKey], "list the totals");
  // Node can print warnings before wrangler's JSON.
  const start = listed.indexOf("[");
  let keys;
  try {
    keys = JSON.parse(listed.slice(start));
  } catch {
    keys = undefined;
  }
  if (start === -1 || !Array.isArray(keys)) throw new Error(`wrangler's list of keys wasn't JSON:\n${listed}`);
  if (!keys.some((key) => key.name === snapshotKey)) return null;
  const text = call(run, ["wrangler", "kv", "key", "get", snapshotKey, ...where], "read the totals");
  try {
    return JSON.parse(text);
  } catch {
    throw new Error(`The totals in Workers KV aren't JSON:\n${text}`);
  }
}

function call(run, args, doing) {
  try {
    return run(args);
  } catch (cause) {
    const output = `${cause.stdout ?? ""}${cause.stderr ?? ""}` || cause.message;
    throw new Error(`wrangler couldn't ${doing} (are you signed in? npx wrangler login):\n${output}`);
  }
}

/** A saved snapshot (`--file`); an empty file is no snapshot. */
function parse(text) {
  const trimmed = text.trim();
  return trimmed === "" ? null : JSON.parse(trimmed);
}

function main(args) {
  const option = (name) => {
    const at = args.indexOf(name);
    return at === -1 ? undefined : args[at + 1];
  };
  const environment = option("--env") ?? "production";
  if (environment !== "production" && environment !== "staging") {
    throw new Error(`Unknown environment "${environment}": production or staging.`);
  }
  const file = option("--file");
  const snapshot = file ? parse(readFileSync(file, "utf8")) : readSnapshot(environment);
  console.log(report(snapshot, environment));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    main(process.argv.slice(2));
  } catch (cause) {
    console.error(cause.message);
    process.exit(1);
  }
}
