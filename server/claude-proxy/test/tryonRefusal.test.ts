import { describe, expect, it } from "vitest";
import type { AttemptMarker, AttemptStore } from "../src/attempt";
import { ReceiptWaiters } from "../src/attempt";
import { DeviceRules } from "../src/device";
import { refusalsGivenBack, type DeviceRecord } from "../src/ledger";

// A try-on the check refused, in the ledger: the attempt settled, the month's use given back and the month's refusals
// counted in one write. The real rules over memory. Each call runs alone, as the Durable Object runs them
// (`blockConcurrencyWhile` in worker.ts): the rules count on that, so the tests keep it.

const attempt = (number: number) => `0E6A41C2-6D8B-4A55-9C1E-${String(number).padStart(12, "0")}`;

function ledger(start = "2026-12-10T12:00:00Z") {
  const state: { ms: number; record?: DeviceRecord; writes: number } = { ms: Date.parse(start), writes: 0 };
  const markers = new Map<string, AttemptMarker>();
  const store: AttemptStore = {
    marker: async (id) => markers.get(id),
    write: async ({ record, attempt: id, marker }) => {
      state.writes += 1;
      if (record) state.record = record;
      if (marker) markers.set(id, marker);
      else markers.delete(id);
    },
    markers: async () => [...markers],
    remove: async (ids) => ids.forEach((id) => markers.delete(id)),
    armAlarm: async () => {},
  };
  const rules = new DeviceRules(
    { get: async () => state.record, put: async (record) => void (state.record = record) },
    { tryon: 30 },
    { tryon: 5 },
    () => new Date(state.ms),
    { store, receipts: new ReceiptWaiters() },
  );
  let last: Promise<unknown> = Promise.resolve();
  /** One call at a time, in the order they were made. */
  const alone = <T>(call: () => Promise<T>): Promise<T> => {
    const next = last.then(call);
    last = next.catch(() => {});
    return next;
  };
  return {
    state,
    markers,
    /** A try-on begun on an install: its use taken, its marker "drawing". Resolves to the marker's claim. */
    async drawing(number: number): Promise<string> {
      const start = await alone(() => rules.beginStudio({ kind: "install" }, attempt(number), "digest", true, "tryon"));
      if (!start.ok || start.start !== "draw") throw new Error("not drawing");
      return start.claim;
    },
    /** The same attempt asked for again: what the rules answer. */
    again: (number: number) => alone(() => rules.beginStudio({ kind: "install" }, attempt(number), "digest", true, "tryon")),
    refuse: (number: number, claim: string) => alone(() => rules.refuseTryOn(attempt(number), claim, "install")),
    used: () => state.record?.used.tryon ?? 0,
  };
}

describe("a try-on the check refused", () => {
  it("is settled, given back and counted in one write", async () => {
    const device = ledger();
    const claim = await device.drawing(1);
    const before = device.state.writes;

    expect(await device.refuse(1, claim)).toEqual({ settled: true, givenBack: true, remaining: 5 });

    expect(device.state.writes).toBe(before + 1);
    expect(device.used()).toBe(0);
    expect(device.state.record?.refusals).toBe(1);
    expect(device.markers.get(`tryon:${attempt(1)}`)).toMatchObject({ state: "done" });
  });

  it("is given back once: a second settling of the same attempt changes nothing", async () => {
    const device = ledger();
    const claim = await device.drawing(1);
    await device.drawing(2);
    await device.refuse(1, claim);

    expect(await device.refuse(1, claim)).toEqual({ settled: false, givenBack: false, remaining: 4 });

    expect(device.used()).toBe(1);
    expect(device.state.record?.refusals).toBe(1);
  });

  it("isn't settled by another request's claim", async () => {
    const device = ledger();
    await device.drawing(1);

    expect(await device.refuse(1, "someone else's")).toMatchObject({ settled: false, givenBack: false });

    expect(device.used()).toBe(1);
    expect(device.markers.get(`tryon:${attempt(1)}`)).toMatchObject({ state: "drawing" });
  });

  it("never draws again: the same attempt asked after it hears gone", async () => {
    const device = ledger();
    const claim = await device.drawing(1);
    await device.refuse(1, claim);

    expect(await device.again(1)).toEqual({ ok: true, start: "gone" });
    expect(device.used()).toBe(0);
    expect(device.markers.get(`tryon:${attempt(1)}`)).toMatchObject({ state: "done" });
  });

  it(`is given back ${refusalsGivenBack} times a month for an install or key; two at once at the last one give one back`, async () => {
    const device = ledger();
    for (let number = 1; number < refusalsGivenBack; number += 1) await device.refuse(number, await device.drawing(number));
    expect(device.state.record?.refusals).toBe(refusalsGivenBack - 1);
    const [first, second] = [await device.drawing(101), await device.drawing(102)];

    const settled = await Promise.all([device.refuse(101, first), device.refuse(102, second)]);

    expect(settled).toEqual([
      { settled: true, givenBack: true, remaining: 4 },
      { settled: true, givenBack: false, remaining: 4 },
    ]);
    expect(device.used()).toBe(1);
    expect(device.state.record?.refusals).toBe(refusalsGivenBack);
  });

  it("drawn in one month and refused in the next, before anything else was asked, takes nothing from the new month", async () => {
    const device = ledger("2026-12-31T23:59:50Z");
    const claim = await device.drawing(1);
    device.state.ms = Date.parse("2027-01-01T00:00:30Z");

    expect(await device.refuse(1, claim)).toEqual({ settled: true, givenBack: true, remaining: 5 });

    // January's first try-on starts the month's counts: none used, none refused.
    const next = await device.drawing(2);
    expect(device.state.record).toMatchObject({ month: "2027-01", used: { tryon: 1 } });
    expect(device.state.record?.refusals ?? 0).toBe(0);
    expect(await device.refuse(2, next)).toEqual({ settled: true, givenBack: true, remaining: 5 });
    expect(device.state.record?.refusals).toBe(1);
  });

  it("drawn in one month and refused after the next month's first try-on gives nothing back to the new month", async () => {
    const device = ledger("2026-12-31T23:59:50Z");
    const december = await device.drawing(1);
    device.state.ms = Date.parse("2027-01-01T00:00:30Z");
    await device.drawing(2);

    expect(await device.refuse(1, december)).toEqual({ settled: true, givenBack: false, remaining: 4 });

    // December's use went with December's count; January's use and January's ten are untouched.
    expect(device.state.record).toMatchObject({ month: "2027-01", used: { tryon: 1 } });
    expect(device.state.record?.refusals ?? 0).toBe(0);
    expect(device.markers.get(`tryon:${attempt(1)}`)).toMatchObject({ state: "done" });
  });
});
