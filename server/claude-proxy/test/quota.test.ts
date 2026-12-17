import { beforeAll, describe, expect, it, vi } from "vitest";
import { verifyAttestation, type AttestedKey } from "../src/attest";
import { DeviceRules } from "../src/device";
import { handle, type Config, type Dependencies } from "../src/handler";
import type { DeviceRecord } from "../src/ledger";
import { assertion, fakeApple, fakeDevice, type FakeApple, type FakeDevice } from "./fakeAppAttest";

// `POST /v1/usage`: this phone's monthly allowances, read without taking a use or calling any AI.

const appId = "4ARX779852.io.github.nadavkrashin.fitme";
const installId = "6F9619FF-8B86-D011-B42D-00CF4FC964FF";
const usageBody = "{}";

function config(overrides: Partial<Config> = {}): Config {
  return {
    appIds: [appId],
    attestEnvironments: ["production"],
    allowedModels: ["claude-opus-5-5"],
    allowance: { tag: 500, stylist: 60, bag: 20, chat: 100, studio: 300, tryon: 30 },
    unattestedAllowance: { tag: 300, stylist: 10, bag: 5, chat: 30, studio: 300, tryon: 30 },
    dailyTokenCap: 1_000_000,
    paused: false,
    challengeSecret: "test secret",
    maxBodyBytes: 4_500_000,
    dailyImageCap: 100,
    maxStudioBytes: 2_000_000,
    ...overrides,
  };
}

let apple: FakeApple;
beforeAll(async () => {
  apple = await fakeApple();
});

function server(settings: Config, overrides: Partial<Dependencies> = {}) {
  const records = new Map<string, DeviceRecord>();
  const clock = { now: new Date("2026-12-17T10:00:00Z") };
  const deps: Dependencies = {
    config: settings,
    device: (name) =>
      new DeviceRules(
        { get: async () => records.get(name), put: async (record) => void records.set(name, record) },
        settings.allowance,
        settings.unattestedAllowance,
        () => clock.now,
      ),
    underDailyCap: vi.fn(async () => true),
    addTokens: vi.fn(async () => {}),
    verifyAttestation: (keyId, attestation, challenge): Promise<AttestedKey> =>
      verifyAttestation({ keyId, attestation, challenge, appId, environments: ["production"], rootPem: apple.rootPem }),
    callClaude: vi.fn(async () => ({ status: 200, body: { content: [] }, tokens: 100 })),
    takeDailyImage: vi.fn(async () => "2026-12-17"),
    returnDailyImage: async () => {},
    callStudio: vi.fn(async () => ({ ok: false as const, failure: "no_image" as const })),
    callJudge: vi.fn(async () => {
      throw new Error("not used");
    }),
    now: () => clock.now.getTime(),
    ...overrides,
  };
  return { deps, records, clock, fetch: (request: Request) => handle(request, deps) };
}

function usage(headers: Record<string, string>, body = usageBody): Request {
  return new Request("https://proxy.test/v1/usage", { method: "POST", headers, body });
}

const byInstall = { "x-fitme-install-id": installId };

async function attestedDevice(fetch: (request: Request) => Promise<Response>): Promise<FakeDevice> {
  const { challenge } = (await (await fetch(new Request("https://proxy.test/v1/attest/challenge"))).json()) as {
    challenge: string;
  };
  const device = await fakeDevice(apple, {
    appId,
    challenge: Uint8Array.from(atob(challenge), (c) => c.charCodeAt(0)),
  });
  const response = await fetch(
    new Request("https://proxy.test/v1/attest", {
      method: "POST",
      body: JSON.stringify({ keyId: device.keyId, attestation: btoa(String.fromCharCode(...device.attestation)), challenge }),
    }),
  );
  expect(response.status).toBe(204);
  return device;
}

async function signed(device: FakeDevice, counter: number, body = usageBody): Promise<Record<string, string>> {
  return {
    "x-fitme-key-id": device.keyId,
    "x-fitme-assertion": await assertion(device, appId, counter, new TextEncoder().encode(body)),
  };
}

interface Snapshot {
  asOf: string;
  resetsAt: string;
  features: Record<string, { used: number; allowed: number; remaining: number }>;
  refusals: { used: number; allowed: number };
  tryOnAvailable: boolean;
}

describe("this phone's usage", () => {
  it("lists each feature's uses this month, from the install's own record, and takes none", async () => {
    const proxy = server(config());
    proxy.records.set(`install:${installId}`, { counter: 0, month: "2026-12", used: { tag: 12, chat: 3, studio: 40 } });
    proxy.records.set("install:00000000-0000-0000-0000-000000000000", { counter: 0, month: "2026-12", used: { tag: 99 } });

    const response = await proxy.fetch(usage(byInstall));

    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("private, no-store");
    expect(await response.json()).toStrictEqual({
      asOf: "2026-12-17T10:00:00.000Z",
      resetsAt: "2027-01-01T00:00:00.000Z",
      features: {
        tag: { used: 12, allowed: 300, remaining: 288 },
        stylist: { used: 0, allowed: 10, remaining: 10 },
        bag: { used: 0, allowed: 5, remaining: 5 },
        chat: { used: 3, allowed: 30, remaining: 27 },
        studio: { used: 40, allowed: 300, remaining: 260 },
      },
      refusals: { used: 0, allowed: 10 },
      tryOnAvailable: false,
    });
    expect(proxy.records.get(`install:${installId}`)?.used).toStrictEqual({ tag: 12, chat: 3, studio: 40 });
    expect(proxy.deps.callClaude).not.toHaveBeenCalled();
    expect(proxy.deps.callStudio).not.toHaveBeenCalled();
    expect(proxy.deps.takeDailyImage).not.toHaveBeenCalled();
  });

  it("shows try-on and its refused ones given back only while try-on's routes are on", async () => {
    const tryOn = { call: vi.fn(), takeDaily: vi.fn(), returnDaily: vi.fn(), reserveTokens: vi.fn(), settleTokens: vi.fn() };
    const attempts = { hold: { put: vi.fn(), get: vi.fn(), delete: vi.fn() }, holdHours: 24, waitUntil: vi.fn() };
    const proxy = server(config({ tryOnEnabled: true }), { tryOn, attempts });
    proxy.records.set(`install:${installId}`, { counter: 0, month: "2026-12", used: { tryon: 5 }, refusals: 2 });

    const snapshot = (await (await proxy.fetch(usage(byInstall))).json()) as Snapshot;

    expect(snapshot.tryOnAvailable).toBe(true);
    expect(snapshot.features.tryon).toStrictEqual({ used: 5, allowed: 30, remaining: 25 });
    expect(snapshot.refusals).toStrictEqual({ used: 2, allowed: 10 });
    expect(tryOn.call).not.toHaveBeenCalled();
  });

  it("starts the month at nothing used for a record from an earlier month, without writing the new month", async () => {
    const proxy = server(config());
    const november: DeviceRecord = { counter: 0, month: "2026-11", used: { tag: 120, tryon: 4 }, refusals: 3 };
    proxy.records.set(`install:${installId}`, november);
    proxy.clock.now = new Date("2026-12-01T00:00:05Z");

    const snapshot = (await (await proxy.fetch(usage(byInstall))).json()) as Snapshot;

    expect(snapshot.features.tag).toStrictEqual({ used: 0, allowed: 300, remaining: 300 });
    expect(snapshot.refusals).toStrictEqual({ used: 0, allowed: 10 });
    expect(snapshot.resetsAt).toBe("2027-01-01T00:00:00.000Z");
    expect(proxy.records.get(`install:${installId}`)).toStrictEqual(november);
  });

  it("resets at the next month's start in UTC, from the last minutes of a year", async () => {
    const proxy = server(config());
    proxy.clock.now = new Date("2026-12-31T23:59:59Z");

    const snapshot = (await (await proxy.fetch(usage(byInstall))).json()) as Snapshot;

    expect(snapshot.asOf).toBe("2026-12-31T23:59:59.000Z");
    expect(snapshot.resetsAt).toBe("2027-01-01T00:00:00.000Z");
  });

  it("never says less than nothing left when the allowance was lowered below what was used", async () => {
    const proxy = server(config());
    proxy.records.set(`install:${installId}`, { counter: 0, month: "2026-12", used: { stylist: 14 } });

    const snapshot = (await (await proxy.fetch(usage(byInstall))).json()) as Snapshot;

    expect(snapshot.features.stylist).toStrictEqual({ used: 14, allowed: 10, remaining: 0 });
  });

  it("answers while the AI is paused and past the day's caps", async () => {
    const proxy = server(config({ paused: true }), { underDailyCap: vi.fn(async () => false) });

    const response = await proxy.fetch(usage(byInstall));

    expect(response.status).toBe(200);
    expect(((await response.json()) as Snapshot).features.tag.allowed).toBe(300);
  });

  it("takes no install ID where attestation is required", async () => {
    const proxy = server(config({ unattestedAllowance: null }));

    const response = await proxy.fetch(usage(byInstall));

    expect(response.status).toBe(401);
    expect(((await response.json()) as { error: { type: string } }).error.type).toBe("attestation_required");
  });

  it("is a POST with an empty JSON object", async () => {
    const proxy = server(config());

    expect((await proxy.fetch(new Request("https://proxy.test/v1/usage", { headers: byInstall }))).status).toBe(404);
    expect((await proxy.fetch(usage(byInstall, stylistLike))).status).toBe(400);
    expect((await proxy.fetch(usage(byInstall, "not json"))).status).toBe(400);
  });
});

const stylistLike = JSON.stringify({ model: "claude-opus-5-5", max_tokens: 1 });

describe("this phone's usage, signed", () => {
  it("is read with the attested key's allowance, and keeps the assertion's counter so it can't be replayed", async () => {
    const proxy = server(config({ unattestedAllowance: null }));
    const device = await attestedDevice(proxy.fetch);
    const headers = await signed(device, 1);

    const response = await proxy.fetch(usage(headers));

    expect(response.status).toBe(200);
    const snapshot = (await response.json()) as Snapshot;
    expect(snapshot.features.tag).toStrictEqual({ used: 0, allowed: 500, remaining: 500 });
    expect(snapshot.features.chat.allowed).toBe(100);
    expect(proxy.records.get(`key:${device.keyId}`)?.counter).toBe(1);

    const replay = await proxy.fetch(usage(headers));
    expect(replay.status).toBe(409);
    expect(((await replay.json()) as { error: { type: string } }).error.type).toBe("assertion_replayed");
  });

  it("refuses a signature over some other body", async () => {
    const proxy = server(config({ unattestedAllowance: null }));
    const device = await attestedDevice(proxy.fetch);

    const response = await proxy.fetch(usage(await signed(device, 1, '{"other":true}')));

    expect(response.status).toBe(401);
    expect(proxy.records.get(`key:${device.keyId}`)?.counter).toBe(0);
  });

  it("refuses a key that was never registered", async () => {
    const proxy = server(config({ unattestedAllowance: null }));
    const device = await fakeDevice(apple, { appId, challenge: new Uint8Array(32) });

    const response = await proxy.fetch(usage(await signed(device, 1)));

    expect(response.status).toBe(401);
    expect(proxy.records.has(`key:${device.keyId}`)).toBe(false);
  });
});
