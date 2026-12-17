import { describe, expect, it, vi } from "vitest";
import { DeviceRules } from "../src/device";
import { handle, type Config, type Dependencies } from "../src/handler";
import type { DeviceRecord } from "../src/ledger";

// A use given back after the month turned: it belongs to the month it was taken in, never to the new one.

const installId = "6F9619FF-8B86-D011-B42D-00CF4FC964FF";
const device = `install:${installId}`;
const photo = "/9j/4AAQSkZJRgABAQAAAQABAAD" + "A".repeat(400);

function config(): Config {
  return {
    appIds: ["4ARX779852.io.github.nadavkrashin.fitme.staging"],
    attestEnvironments: ["production"],
    allowedModels: ["claude-opus-5-5"],
    allowance: {},
    unattestedAllowance: { stylist: 10, studio: 10 },
    dailyTokenCap: 1_000_000,
    paused: false,
    challengeSecret: "test secret",
    maxBodyBytes: 4_500_000,
    dailyImageCap: 100,
    maxStudioBytes: 2_000_000,
  };
}

/** A call that waits for the test: `entered` once it's made, answering with what `answer` is given. */
function gate<T>() {
  let enter!: () => void;
  let answer!: (value: T) => void;
  const entered = new Promise<void>((resolve) => (enter = resolve));
  const reply = new Promise<T>((resolve) => (answer = resolve));
  return { entered, answer, call: () => (enter(), reply) };
}

function server(overrides: Partial<Dependencies>) {
  const records = new Map<string, DeviceRecord>();
  const clock = { now: new Date("2026-12-31T23:59:50Z") };
  const settings = config();
  const deps: Dependencies = {
    config: settings,
    device: (name) =>
      new DeviceRules(
        { get: async () => records.get(name), put: async (record) => void records.set(name, record) },
        settings.allowance,
        settings.unattestedAllowance,
        () => clock.now,
      ),
    underDailyCap: async () => true,
    addTokens: async () => {},
    verifyAttestation: async () => {
      throw new Error("not used");
    },
    callClaude: async () => ({ status: 200, body: { content: [] }, tokens: 10 }),
    takeDailyImage: async () => "2026-12-31",
    returnDailyImage: async () => {},
    callStudio: async () => ({ ok: true as const, image: { data: "/9j/drawn", mimeType: "image/jpeg" } }),
    callJudge: async () => {
      throw new Error("not used");
    },
    now: () => clock.now.getTime(),
    ...overrides,
  };
  return { records, clock, fetch: (request: Request) => handle(request, deps) };
}

const stylistBody = JSON.stringify({
  model: "claude-opus-5-5",
  max_tokens: 1000,
  system: "You are a menswear stylist.",
  messages: [{ role: "user", content: [{ type: "text", text: "Candidates: A, B" }] }],
  output_config: { effort: "medium", format: { type: "json_schema", schema: { type: "object" } } },
});

function stylist(): Request {
  return new Request("https://proxy.test/v1/messages", {
    method: "POST",
    headers: { "x-fitme-feature": "stylist", "x-fitme-install-id": installId },
    body: stylistBody,
  });
}

function studio(): Request {
  return new Request("https://proxy.test/v1/studio", {
    method: "POST",
    headers: { "x-fitme-install-id": installId },
    body: JSON.stringify({ image: photo, background: "white" }),
  });
}

describe("a use given back across the month's turn", () => {
  it("doesn't come off the new month when Claude fails a December request in January", async () => {
    const first = gate<{ status: number; body: unknown; tokens: number }>();
    const answers = [first.call, async () => ({ status: 200, body: { content: [] }, tokens: 10 })];
    const proxy = server({ callClaude: vi.fn(() => answers.shift()!()) });

    const december = proxy.fetch(stylist());
    await first.entered;
    proxy.clock.now = new Date("2027-01-01T00:00:10Z");
    expect((await proxy.fetch(stylist())).status).toBe(200);
    first.answer({ status: 529, body: { type: "error", error: { type: "overloaded_error" } }, tokens: 0 });
    expect((await december).status).toBe(529);

    expect(proxy.records.get(device)).toMatchObject({ month: "2027-01", used: { stylist: 1 } });
  });

  it("doesn't come off the new month when Google draws nothing for a December studio photo without an attempt", async () => {
    const first = gate<{ ok: false; failure: "no_image" }>();
    const answers = [
      first.call,
      async () => ({ ok: true as const, image: { data: "/9j/drawn", mimeType: "image/jpeg" } }),
    ];
    const proxy = server({ callStudio: vi.fn(() => answers.shift()!()) });

    const december = proxy.fetch(studio());
    await first.entered;
    proxy.clock.now = new Date("2027-01-01T00:00:10Z");
    expect((await proxy.fetch(studio())).status).toBe(200);
    first.answer({ ok: false, failure: "no_image" });
    expect((await december).status).toBe(502);

    expect(proxy.records.get(device)).toMatchObject({ month: "2027-01", used: { studio: 1 } });
  });

  it("still comes off the month it was taken in", async () => {
    const proxy = server({ callClaude: async () => ({ status: 500, body: {}, tokens: 0 }) });

    expect((await proxy.fetch(stylist())).status).toBe(500);

    expect(proxy.records.get(device)).toMatchObject({ month: "2026-12", used: { stylist: 0 } });
  });
});
