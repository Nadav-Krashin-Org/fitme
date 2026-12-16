import { describe, expect, it } from "vitest";
import { TRYON_IMAGE_PRICE, TRYON_INPUT_PRICE, TRYON_THOUGHT_PRICE, report } from "../../../scripts/usage.mjs";
import { reserveDailyTokens, returnUse, settleDailyTokens, takeUse, usesLeft, type DeviceRecord } from "../src/ledger";
import { countEvents, type DayTotals, type ModelUsage } from "../src/totals";

// Try-on in the ledgers' rules, the daily totals and `make usage`, beside what was there before it.

const opus = (input: number, output: number) => ({ "claude-opus-5-5": { input, output, cache_read: 0, cache_write: 0 } });
const usage = (input: number, output: number): ModelUsage => ({ model: "claude-opus-5-5", input, output, cache_read: 0, cache_write: 0 });

describe("a device's try-ons", () => {
  const december = new Date("2026-12-16T10:00:00Z");
  /** A device as it was stored before try-on: nothing says how many try-ons it has used. */
  const before: DeviceRecord = { counter: 4, month: "2026-12", used: { studio: 7, tag: 2 } };

  it("start at none used for a device recorded before try-on", () => {
    expect(usesLeft(before, "tryon", { tryon: 30 }, december)).toBe(30);
    const taken = takeUse(before, "tryon", { studio: 300, tryon: 30 }, december);
    expect(taken?.remaining).toBe(29);
    expect(taken?.record.used).toEqual({ studio: 7, tag: 2, tryon: 1 });
  });

  it("are none where the allowance doesn't name try-on", () => {
    expect(takeUse(before, "tryon", { studio: 300 }, december)).toBeNull();
    expect(usesLeft(before, "tryon", { studio: 300 }, december)).toBe(0);
  });

  it("are counted by the month: what's left is the whole allowance once the month has turned", () => {
    const used: DeviceRecord = { ...before, used: { tryon: 30 } };
    expect(usesLeft(used, "tryon", { tryon: 30 }, december)).toBe(0);
    expect(usesLeft(used, "tryon", { tryon: 30 }, new Date("2027-01-01T00:00:01Z"))).toBe(30);
  });

  it("go back to the month they were taken in, and not to another", () => {
    const january: DeviceRecord = { counter: 9, month: "2027-01", used: { tryon: 1 } };
    expect(returnUse(january, "tryon", "2026-12")).toBe(january);
    expect(returnUse(january, "tryon", "2027-01").used.tryon).toBe(0);
    // With no month named, as every caller did before: whatever month the record is in.
    expect(returnUse(january, "tryon").used.tryon).toBe(0);
  });
});

describe("the day's tokens, with a check's share set aside", () => {
  const today = new Date("2026-12-16T10:00:00Z");
  const spent = { day: "2026-12-16", tokens: 9_000 };

  it("are set aside only when what's spent and the share both fit under the cap, and then counted at once", () => {
    expect(reserveDailyTokens(spent, 10_000, 999, today)).toEqual({ day: "2026-12-16", tokens: 9_999 });
    expect(reserveDailyTokens(spent, 10_000, 1_000, today)).toBeNull();
  });

  it("start from nothing spent on a new day, where the share alone must fit", () => {
    const tomorrow = new Date("2026-12-17T00:00:01Z");
    expect(reserveDailyTokens(spent, 10_000, 9_999, tomorrow)).toEqual({ day: "2026-12-17", tokens: 9_999 });
    expect(reserveDailyTokens(undefined, 10_000, 10_000, today)).toBeNull();
  });

  it("end up as what the check used: more than was set aside, less, or nothing", () => {
    const reserved = { day: "2026-12-16", tokens: 14_000 };
    expect(settleDailyTokens(reserved, "2026-12-16", 5_000, 6_400, today).tokens).toBe(15_400);
    expect(settleDailyTokens(reserved, "2026-12-16", 5_000, 3_200, today).tokens).toBe(12_200);
    expect(settleDailyTokens(reserved, "2026-12-16", 5_000, 0, today).tokens).toBe(9_000);
  });

  it("count only what was used on the new day when midnight passed since: the share went with yesterday's count", () => {
    const tomorrow = new Date("2026-12-17T00:00:20Z");
    const newDay = { day: "2026-12-17", tokens: 300 };
    expect(settleDailyTokens(newDay, "2026-12-16", 5_000, 3_200, tomorrow)).toEqual({ day: "2026-12-17", tokens: 3_500 });
    expect(settleDailyTokens(newDay, "2026-12-16", 5_000, 0, tomorrow)).toEqual({ day: "2026-12-17", tokens: 300 });
    // Nothing counted yet on the new day: yesterday's record is still the stored one.
    expect(settleDailyTokens(spent, "2026-12-16", 5_000, 3_200, tomorrow)).toEqual({ day: "2026-12-17", tokens: 3_200 });
  });
});

describe("the daily totals with try-on", () => {
  it("keep a try-on's pictures, input tokens, pickups and check apart from studio's", () => {
    let totals = countEvents(undefined, "2026-12-16", [
      { kind: "request", feature: "studio" },
      { kind: "image" },
      { kind: "tokens", line: "judge", usage: usage(3000, 400) },
      { kind: "pickup" },
    ]);
    totals = countEvents(totals, "2026-12-16", [
      { kind: "request", feature: "tryon" },
      { kind: "tryon_image", inputTokens: 5400, thoughtTokens: 1000 },
      { kind: "tokens", line: "tryon_judge", usage: usage(9000, 300) },
    ]);
    totals = countEvents(totals, "2026-12-16", [{ kind: "tryon_image", inputTokens: 600, thoughtTokens: 200 }, { kind: "tryon_pickup" }]);

    expect(totals["2026-12-16"]).toStrictEqual({
      phones: 0,
      new_phones: 0,
      requests: { studio: 1, tryon: 1 },
      tokens: { judge: opus(3000, 400), tryon_judge: opus(9000, 300) },
      images: 1,
      pickups: 1,
      tryon_images: 2,
      tryon_input_tokens: 6000,
      tryon_thought_tokens: 1200,
      tryon_pickups: 1,
    });
  });

  it("count Google's tokens for an answer with no picture without counting a picture", () => {
    const totals = countEvents(undefined, "2026-12-16", [{ kind: "tryon_no_image", inputTokens: 5800, thoughtTokens: 900 }]);
    expect(totals["2026-12-16"]).toMatchObject({ tryon_input_tokens: 5800, tryon_thought_tokens: 900, images: 0 });
    expect(totals["2026-12-16"]).not.toHaveProperty("tryon_images");
  });

  it("add to a day counted before try-on, whose images and pickups stay studio's", () => {
    const old: DayTotals = { phones: 2, new_phones: 1, requests: { studio: 3 }, tokens: {}, images: 3, pickups: 1 };
    const totals = countEvents({ "2026-12-16": old }, "2026-12-16", [{ kind: "tryon_image", inputTokens: 100, thoughtTokens: 40 }]);

    expect(totals["2026-12-16"]).toStrictEqual({ ...old, tryon_images: 1, tryon_input_tokens: 100, tryon_thought_tokens: 40 });
    expect(countEvents({ "2026-12-16": old }, "2026-12-16", [{ kind: "image" }])["2026-12-16"]).toStrictEqual({ ...old, images: 4 });
  });
});

describe("the usage report with try-on", () => {
  /** The cells of the line that starts with `label`. */
  function cells(text: string, label: string): string[] {
    const line = text.split("\n").find((candidate) => candidate.startsWith(label));
    if (!line) throw new Error(`No line for ${label} in:\n${text}`);
    return line.slice(label.length).trim().split(/\s+/);
  }

  const snapshot = {
    written_at: "2026-12-16T13:00:00.000Z",
    days: {
      // As the proxy wrote days before try-on.
      "2026-12-10": { phones: 1, new_phones: 1, requests: { studio: 2 }, tokens: { judge: opus(500_000, 50_000) }, images: 2, pickups: 1 },
      "2026-12-16": {
        phones: 1,
        new_phones: 0,
        requests: { studio: 1, tryon: 10 },
        tokens: { judge: opus(250_000, 0), tryon_judge: opus(1_000_000, 100_000) },
        images: 1,
        pickups: 0,
        tryon_images: 10,
        tryon_input_tokens: 200_000,
        tryon_thought_tokens: 40_000,
        tryon_pickups: 2,
      },
    },
  };

  it("prices a try-on picture at Nano Banana 3's price, from Google's page", () => {
    expect(TRYON_IMAGE_PRICE).toBe(0.0336);
    expect(TRYON_INPUT_PRICE).toBe(1.5);
    expect(TRYON_THOUGHT_PRICE).toBe(7.5);
  });

  it("has a try-on row: its requests, its check's tokens, and its pictures and Google's tokens in the cost", () => {
    const text = report(snapshot, "staging");
    const byFeature = text.slice(text.indexOf("This month by feature"));

    // The check: 1M in at $4 and 100K out at $20 is $6.00. Pictures: 10 at $0.0336, 200K input tokens at $1.50 a
    // million and 40K thinking tokens at $7.50 a million: $0.336 + $0.30 + $0.30.
    expect(cells(byFeature, "tryon")).toEqual(["10", "1000000", "100000", "6.94"]);
    // Studio's judge (750K in, 50K out: $4.00) and its three images at $0.04: no try-on in it.
    expect(cells(byFeature, "studio")).toEqual(["3", "750000", "50000", "4.12"]);
    expect(cells(byFeature, "Total")).toEqual(["13", "1750000", "150000", "11.06"]);
    expect(byFeature).toContain(
      "The tryon row includes its check's tokens, and its 10 pictures at $0.0336 each with Google's 200000 input " +
        "tokens at $1.5 a million and 40000 thinking tokens at $7.5 a million (2 picked up from the hold).",
    );
  });

  it("puts try-on in a day's and the month's cost, and leaves the Images and Pickups columns to studio", () => {
    const text = report(snapshot, "staging");

    // Phones, new, tag stylist bag chat studio, tokens in, out, images, pickups, cost.
    expect(cells(text, "2026-12-16")).toEqual(["1", "0", "0", "0", "0", "0", "1", "1250000", "100000", "1", "0", "7.98"]);
    expect(cells(text, "This month 2026-12").at(-1)).toBe("11.06");
  });

  it("reads a day from before try-on as studio's alone", () => {
    const text = report(snapshot, "staging");
    expect(cells(text, "2026-12-10")).toEqual(["1", "1", "0", "0", "0", "0", "2", "500000", "50000", "2", "1", "3.08"]);

    const before = report({ written_at: snapshot.written_at, days: { "2026-12-10": snapshot.days["2026-12-10"] } }, "staging");
    expect(cells(before.slice(before.indexOf("This month by feature")), "tryon")).toEqual(["0", "0", "0", "0.00"]);
    expect(before).toContain("its 0 pictures");
  });
});
