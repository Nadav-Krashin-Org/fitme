import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import {
  holdKey,
  ReceiptWaiters,
  studioDigest,
  tryOnDigest,
  type AttemptMarker,
  type AttemptStore,
} from "../src/attempt";
import { DeviceRules } from "../src/device";
import { handle, tryOnJudgeTokensIfFailed, type Config, type Dependencies } from "../src/handler";
import { tryOnProblems } from "../src/judge";
import {
  addTokens,
  reserveDailyTokens,
  returnDailyImage,
  settleDailyTokens,
  takeDailyImage,
  underDailyCap,
  type DailyImages,
  type DailyRecord,
  type DeviceRecord,
} from "../src/ledger";
import type { GoogleReply } from "../src/studio";
import { countEvents, type Totals } from "../src/totals";
import type { TryOnReply, TryOnRequest } from "../src/tryon";
import { asked, attempt, jeans, jpeg, person, sizeless, sneakers, tee } from "./tryonFixtures";

// POST /v1/tryon and /v1/tryon/received through the handler: the real device rules and daily counts over memory, with
// Google, the check and the hold faked. No test here reaches Google or Claude.

const installId = "6F9619FF-8B86-D011-B42D-00CF4FC964FF";
const device = `install:${installId}`;
const otherAttempt = "11111111-2222-4333-8444-555555555555";
const picture = "/9j/drawnTryOn" + "D".repeat(100);
const drew: TryOnReply = {
  ok: true,
  image: { data: picture, mimeType: "image/jpeg" },
  inputTokens: 5400,
  thoughtTokens: 1100,
};
/** Google answering in words: no picture, and no tokens said. */
const noPicture: TryOnReply = { ok: false, failure: "no_image", inputTokens: 0, thoughtTokens: 0 };
const studioPhoto = "/9j/4AAQSkZJRgABAQAAAQABAAD" + "A".repeat(400);
const studioDrawing = "/9j/drawnStudioPhoto" + "B".repeat(100);
const studioDrew: GoogleReply = { ok: true, image: { data: studioDrawing, mimeType: "image/jpeg" } };
const studioAsked = { image: studioPhoto, background: "white", category: "top", check: true };
const judgeUsage = { input_tokens: 4800, output_tokens: 200, cache_read_input_tokens: 0, cache_creation_input_tokens: 0 };

function config(overrides: Partial<Config> = {}): Config {
  return {
    appIds: ["4ARX779852.io.github.nadavkrashin.fitme"],
    attestEnvironments: ["production"],
    allowedModels: ["claude-opus-5-5"],
    allowance: {},
    unattestedAllowance: { studio: 5, tryon: 5 },
    dailyTokenCap: 1_000_000,
    paused: false,
    challengeSecret: "test secret",
    maxBodyBytes: 4_500_000,
    dailyImageCap: 10,
    maxStudioBytes: 2_000_000,
    tryOnEnabled: true,
    dailyTryOnCap: 10,
    ...overrides,
  };
}

/** Claude's reply to a check: the codes as JSON text, after a finished turn. */
function checked(problems: string[]) {
  return {
    message: {
      model: "claude-opus-5-5",
      stop_reason: "end_turn",
      content: [{ type: "text", text: JSON.stringify({ problems }) }],
      usage: judgeUsage,
    },
    tokens: 5000,
  };
}

/** As `checked`, with what the check says of each problem: which piece it's about. */
function found(problems: string[], findings: unknown[]) {
  const reply = checked(problems);
  reply.message.content = [{ type: "text", text: JSON.stringify({ problems, findings }) }];
  return reply;
}

/** A try-on asked under an attempt of its own. */
const tryOnNumber = (number: number) =>
  tryOn({ ...asked, attempt: `0E6A41C2-6D8B-4A55-9C1E-${String(number).padStart(12, "0")}` });

/** Studio's judge and try-on's check share `callJudge`: answered by which schema the request carries. */
const judge: Dependencies["callJudge"] = async (body) => {
  const schema = (body.output_config as { format: { schema: { required: string[] } } }).format.schema;
  if (schema.required.includes("same")) {
    return { message: { stop_reason: "end_turn", content: [{ type: "text", text: '{"same":true,"problems":[]}' }] }, tokens: 1500 };
  }
  return checked([]);
};

function server(
  settings: Config,
  {
    google = async () => drew,
    check = judge,
  }: {
    google?: (request: TryOnRequest, timeoutMs: number) => Promise<TryOnReply>;
    check?: Dependencies["callJudge"];
  } = {},
) {
  const records = new Map<string, DeviceRecord>();
  const markers = new Map<string, Map<string, AttemptMarker>>();
  const waiters = new Map<string, ReceiptWaiters>();
  const held = new Map<string, { value: string; ttl: number }>();
  const work: Promise<unknown>[] = [];
  const pendingSleeps: Array<() => void> = [];
  const sleepListeners: Array<() => void> = [];
  let slept = 0;
  const sleep = () =>
    new Promise<void>((resolve) => {
      pendingSleeps.push(resolve);
      slept += 1;
      sleepListeners.splice(0).forEach((listener) => listener());
    });
  const daily: { images?: DailyImages; tryOns?: DailyImages } = {};
  /** Today's tokens, kept as the Worker keeps them: under the day they were spent on. */
  let spent: DailyRecord | undefined;
  const state = {
    ms: Date.parse("2026-12-10T12:00:00Z"),
    get tokens() {
      return spent?.tokens ?? 0;
    },
    set tokens(tokens: number) {
      spent = { day: new Date(state.ms).toISOString().slice(0, 10), tokens };
    },
  };
  let totals: Totals = {};

  const attemptStore = (name: string): AttemptStore => {
    const own = markers.get(name) ?? new Map<string, AttemptMarker>();
    markers.set(name, own);
    return {
      marker: async (id) => own.get(id),
      write: async ({ record, attempt: id, marker }) => {
        if (record) records.set(name, record);
        if (marker) own.set(id, marker);
        else own.delete(id);
      },
      markers: async () => [...own],
      remove: async (ids) => ids.forEach((id) => own.delete(id)),
      armAlarm: async () => {},
    };
  };
  const rules = (name: string) => {
    if (!waiters.has(name)) waiters.set(name, new ReceiptWaiters(sleep));
    return new DeviceRules(
      { get: async () => records.get(name), put: async (record) => void records.set(name, record) },
      settings.allowance,
      settings.unattestedAllowance,
      () => new Date(state.ms),
      { store: attemptStore(name), receipts: waiters.get(name)! },
    );
  };
  const deps: Dependencies = {
    config: settings,
    device: rules,
    underDailyCap: async () => underDailyCap(spent, settings.dailyTokenCap, new Date(state.ms)),
    addTokens: async (tokens) => {
      spent = addTokens(spent, tokens, new Date(state.ms));
    },
    verifyAttestation: async () => {
      throw new Error("not used");
    },
    callClaude: vi.fn(async () => ({ status: 200, body: {}, tokens: 0 })),
    takeDailyImage: async () => {
      const taken = takeDailyImage(daily.images, settings.dailyImageCap, new Date(state.ms));
      if (taken) daily.images = taken;
      return taken?.day ?? null;
    },
    returnDailyImage: async (day) => {
      daily.images = returnDailyImage(daily.images, day);
    },
    callStudio: vi.fn(async () => studioDrew),
    callJudge: vi.fn(check),
    now: () => state.ms,
    attempts: {
      hold: {
        put: async (key, value, ttl) => void held.set(key, { value, ttl }),
        get: async (key) => held.get(key)?.value ?? null,
        delete: async (key) => void held.delete(key),
      },
      holdHours: 24,
      waitUntil: (promise) => void work.push(promise),
    },
    totals: {
      count: async (day, events) => {
        totals = countEvents(totals, day, events);
      },
    },
    tryOn: {
      call: vi.fn(google),
      takeDaily: async () => {
        const taken = takeDailyImage(daily.tryOns, settings.dailyTryOnCap ?? 0, new Date(state.ms));
        if (taken) daily.tryOns = taken;
        return taken?.day ?? null;
      },
      returnDaily: async (day) => {
        daily.tryOns = returnDailyImage(daily.tryOns, day);
      },
      reserveTokens: async (tokens) => {
        const reserved = reserveDailyTokens(spent, settings.dailyTokenCap, tokens, new Date(state.ms));
        if (reserved) spent = reserved;
        return reserved?.day ?? null;
      },
      settleTokens: async (day, reserved, used) => {
        spent = settleDailyTokens(spent, day, reserved, used, new Date(state.ms));
      },
    },
  };
  return {
    deps,
    state,
    daily,
    held,
    records,
    markers: (name = device) => markers.get(name) ?? new Map<string, AttemptMarker>(),
    seedMarker: (id: string, marker: AttemptMarker, name = device) => {
      attemptStore(name);
      markers.get(name)?.set(id, marker);
    },
    fetch: (request: Request) => handle(request, deps),
    used: (feature: "studio" | "tryon" = "tryon") => records.get(device)?.used[feature] ?? 0,
    totals: () => totals,
    async untilWaiting(count = 1) {
      while (slept < count) await new Promise<void>((resolve) => sleepListeners.push(resolve));
    },
    /** Every wait for a receipt ends without one. */
    timeUp: () => pendingSleeps.splice(0).forEach((resolve) => resolve()),
    async afterReplies() {
      for (let done = 0; done < work.length; done = work.length) await Promise.all(work);
    },
  };
}

function post(path: string, body: unknown, headers: Record<string, string> = { "x-fitme-install-id": installId }) {
  return new Request(`https://proxy.test${path}`, {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

const tryOn = (body: unknown = asked) => post("/v1/tryon", body);
const receipt = (id = attempt) => post("/v1/tryon/received", { attempt: id });
const studio = (body: unknown) => post("/v1/studio", body);
const studioReceipt = (id = attempt) => post("/v1/studio/received", { attempt: id });

async function errorType(response: Response): Promise<string> {
  return ((await response.json()) as { error: { type: string } }).error.type;
}

/** The first ask for a try-on, left unconfirmed: its reply ends in the hold. */
async function heldTryOn(proxy: ReturnType<typeof server>, waits = 1) {
  const first = await proxy.fetch(tryOn());
  expect(first.status).toBe(200);
  const text = await first.text();
  await proxy.untilWaiting(waits);
  proxy.timeUp();
  await proxy.afterReplies();
  return text;
}

let logged: unknown[][];
beforeEach(() => {
  logged = [];
  for (const level of ["log", "info", "warn", "error", "debug"] as const) {
    vi.spyOn(console, level).mockImplementation((...args: unknown[]) => void logged.push(args));
  }
});
afterEach(() => vi.restoreAllMocks());

describe("the try-on routes", () => {
  it.each([
    ["off", config({ tryOnEnabled: false })],
    ["not set", config({ tryOnEnabled: undefined })],
  ])("aren't there while try-on is %s", async (_, settings) => {
    const proxy = server(settings);

    for (const request of [tryOn(), receipt()]) {
      const response = await proxy.fetch(request);
      expect(response.status).toBe(404);
      expect(await errorType(response)).toBe("not_found_error");
    }
    expect(proxy.deps.tryOn?.call).not.toHaveBeenCalled();
    expect(proxy.used()).toBe(0);
    expect(logged).toEqual([]);
  });

  it("leave studio photos as they were while try-on is off", async () => {
    const proxy = server(config({ tryOnEnabled: false }));
    expect((await proxy.fetch(studio(studioAsked))).status).toBe(200);
  });
});

describe("a try-on", () => {
  it("draws the picture, has it checked, and says how many are left this month", async () => {
    const proxy = server(config());
    const response = await proxy.fetch(tryOn());

    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ image: picture, mime_type: "image/jpeg", verdict: { problems: [], findings: [] } });
    expect(response.headers.get("x-fitme-remaining")).toBe("4");
    const drawn = { person, pieces: [tee, jeans, sneakers].map((image, at) => ({ image, role: asked.pieces[at].role })) };
    // Google gets its full minute: nothing of the app's wait was used before it was asked.
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledWith({ ...drawn, ratio: "3:4" }, 60_000);
    expect(proxy.deps.callJudge).toHaveBeenCalledTimes(1);
  });

  it("takes a try-on use and one of today's try-ons, never studio's", async () => {
    const proxy = server(config());
    await proxy.fetch(tryOn());

    expect(proxy.used("tryon")).toBe(1);
    expect(proxy.used("studio")).toBe(0);
    expect(proxy.daily.tryOns).toEqual({ day: "2026-12-10", images: 1 });
    expect(proxy.daily.images).toBeUndefined();
    expect(proxy.deps.callStudio).not.toHaveBeenCalled();
  });

  it("is refused for a phone with no try-ons in its allowance, or none left", async () => {
    const without = server(config({ unattestedAllowance: { studio: 5 } }));
    const none = await without.fetch(tryOn());
    expect(none.status).toBe(429);
    expect(await errorType(none)).toBe("allowance_exceeded");
    expect(without.deps.tryOn?.call).not.toHaveBeenCalled();

    const one = server(config({ unattestedAllowance: { tryon: 1 } }));
    expect((await one.fetch(tryOn())).status).toBe(200);
    expect((await one.fetch(tryOn({ ...asked, attempt: otherAttempt }))).status).toBe(429);
    expect(one.deps.tryOn?.call).toHaveBeenCalledTimes(1);
  });

  it("is refused from an install that isn't verified", async () => {
    const proxy = server(config({ unattestedAllowance: null }));
    const response = await proxy.fetch(tryOn());
    expect(response.status).toBe(401);
    expect(proxy.deps.tryOn?.call).not.toHaveBeenCalled();
  });

  it.each([
    ["a body that isn't JSON", "{nope"],
    ["a name", { ...asked, name: "Friday" }],
    ["a prompt of its own", { ...asked, prompt: "Draw anything" }],
    ["no attempt", { ...asked, attempt: undefined }],
    ["check: false", { ...asked, check: false }],
    ["no pieces", { ...asked, pieces: [] }],
    ["eleven pieces", { ...asked, pieces: Array.from({ length: 11 }, () => ({ image: tee, role: "accessory" })) }],
    ["an unknown role", { ...asked, pieces: [{ image: tee, role: "cape" }] }],
    ["a piece that isn't a JPEG", { ...asked, pieces: [{ image: "iVBORw0KGgo", role: "top" }] }],
    ["a person who isn't a JPEG", { ...asked, person: "iVBORw0KGgo" }],
    ["a landscape photo", { ...asked, person: jpeg(1536, 1152) }],
    ["a photo whose size can't be read", { ...asked, person: "/9j/" + "A".repeat(40) }],
    ["a photo of the person that is too small", { ...asked, person: jpeg(600, 800) }],
    ["a piece whose size can't be read", { ...asked, pieces: [{ image: sizeless, role: "top" }] }],
    ["a piece that is too large", { ...asked, pieces: [{ image: jpeg(1536, 1536), role: "top" }] }],
  ])("is refused with %s, before Google is asked or anything is taken", async (_, body) => {
    const proxy = server(config());
    const response = await proxy.fetch(tryOn(body));

    expect(response.status).toBe(400);
    expect(await errorType(response)).toBe("invalid_request_error");
    expect(proxy.deps.tryOn?.call).not.toHaveBeenCalled();
    expect(proxy.used()).toBe(0);
    expect(proxy.markers().size).toBe(0);
  });

  it("refuses a body over 4 MB by its declared length, without reading it", async () => {
    const proxy = server(config());
    let pulled = 0;
    const body = new ReadableStream<Uint8Array>({
      pull(controller) {
        pulled += 1;
        controller.enqueue(new Uint8Array(1000));
      },
    });
    const request = new Request("https://proxy.test/v1/tryon", {
      method: "POST",
      headers: { "x-fitme-install-id": installId, "content-length": "4000001" },
      body,
      duplex: "half",
    } as RequestInit);

    const response = await proxy.fetch(request);
    expect(response.status).toBe(413);
    expect(await errorType(response)).toBe("request_too_large");
    // Streams fill their queue ahead of a reader: one chunk at most, never the 4,001 it would take.
    expect(pulled).toBeLessThanOrEqual(1);
  });

  it("stops reading a body that grows past 4 MB without saying how long it is", async () => {
    const proxy = server(config());
    let sent = 0;
    let cancelled = false;
    const chunk = new Uint8Array(500_000).fill(0x20);
    const body = new ReadableStream<Uint8Array>({
      pull(controller) {
        sent += chunk.length;
        controller.enqueue(chunk);
      },
      cancel() {
        cancelled = true;
      },
    });
    const request = new Request("https://proxy.test/v1/tryon", {
      method: "POST",
      headers: { "x-fitme-install-id": installId },
      body,
      duplex: "half",
    } as RequestInit);

    const response = await proxy.fetch(request);
    expect(response.status).toBe(413);
    expect(cancelled).toBe(true);
    // Nine chunks pass 4 MB; one more may already be queued. A body read whole would never end.
    expect(sent).toBeLessThanOrEqual(5_000_000);
    expect(proxy.deps.tryOn?.call).not.toHaveBeenCalled();
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "too_large" });
  });

  it("takes a body right at the limit's size as far as reading it goes", async () => {
    const proxy = server(config());
    const padded = JSON.stringify(asked) + " ".repeat(4_000_000 - JSON.stringify(asked).length);
    expect((await proxy.fetch(tryOn(padded))).status).toBe(200);
    expect((await proxy.fetch(tryOn(padded + " "))).status).toBe(413);
  });

  it("stops when paused, taking nothing", async () => {
    const proxy = server(config({ paused: true }));
    const response = await proxy.fetch(tryOn());

    expect(response.status).toBe(503);
    expect(await errorType(response)).toBe("ai_paused");
    expect(proxy.used()).toBe(0);
    expect(proxy.markers().size).toBe(0);
    expect(proxy.deps.tryOn?.call).not.toHaveBeenCalled();
  });
});

describe("a try-on Google doesn't draw", () => {
  const noImage = async (): Promise<TryOnReply> => noPicture;
  const refused = async (): Promise<TryOnReply> => ({ ok: false, failure: "http", status: 429 });
  const timedOut = async (): Promise<TryOnReply> => {
    throw new DOMException("The operation timed out.", "TimeoutError");
  };

  it.each([
    ["answers without a picture", noImage],
    ["answers with an error", refused],
    ["can't be reached or times out", timedOut],
  ])("gives the use and today's try-on back when Google %s, and the same attempt can ask again", async (_, google) => {
    let fails = true;
    const proxy = server(config(), { google: () => (fails ? google() : Promise.resolve(drew)) });
    const response = await proxy.fetch(tryOn());

    expect(response.status).toBe(502);
    expect(await errorType(response)).toBe("api_error");
    expect(proxy.used()).toBe(0);
    expect(proxy.daily.tryOns).toEqual({ day: "2026-12-10", images: 0 });
    expect(proxy.markers().size).toBe(0);
    expect(proxy.deps.callJudge).not.toHaveBeenCalled();
    expect(proxy.totals()).toEqual({});

    fails = false;
    expect((await proxy.fetch(tryOn())).status).toBe(200);
    expect(proxy.used()).toBe(1);
  });

  it("gives them back to the day and the month they were taken from, across midnight", async () => {
    // Asked at 23:59:30 on 31 December; Google fails at 00:00:30 on 1 January, after this phone and FitMe have each
    // counted a try-on in the new month and day. Those counts aren't the failed one's to take back.
    let calls = 0;
    let inJanuary: number | undefined;
    const proxy = server(config(), {
      google: async () => {
        calls += 1;
        if (calls > 1) return drew;
        proxy.state.ms = Date.parse("2027-01-01T00:00:30Z");
        inJanuary = (await proxy.fetch(tryOn({ ...asked, attempt: otherAttempt }))).status;
        return noPicture;
      },
    });
    proxy.state.ms = Date.parse("2026-12-31T23:59:30Z");

    expect((await proxy.fetch(tryOn())).status).toBe(502);
    // Checked here, not inside the fake: an assertion thrown there would be taken for Google failing.
    expect(inJanuary).toBe(200);
    expect(proxy.records.get(device)).toMatchObject({ month: "2027-01", used: { tryon: 1 } });
    expect(proxy.daily.tryOns).toEqual({ day: "2027-01-01", images: 1 });
    expect(proxy.markers().has(`tryon:${attempt}`)).toBe(false);
  });

  it("gives today's try-on back to yesterday's count when only the day has turned", async () => {
    const proxy = server(config(), {
      google: async () => {
        proxy.state.ms = Date.parse("2026-12-11T00:00:30Z");
        return noPicture;
      },
    });
    proxy.state.ms = Date.parse("2026-12-10T23:59:30Z");

    expect((await proxy.fetch(tryOn())).status).toBe(502);
    expect(proxy.daily.tryOns).toEqual({ day: "2026-12-10", images: 0 });
    expect(proxy.records.get(device)).toMatchObject({ month: "2026-12", used: { tryon: 0 } });
  });

  it("gives a studio photo's use back to its month too, now that both go through the same step", async () => {
    let calls = 0;
    let inJanuary: number | undefined;
    const proxy = server(config());
    proxy.deps.callStudio = vi.fn(async (): Promise<GoogleReply> => {
      calls += 1;
      if (calls > 1) return studioDrew;
      proxy.state.ms = Date.parse("2027-01-01T00:00:30Z");
      inJanuary = (await proxy.fetch(studio({ ...studioAsked, attempt: otherAttempt }))).status;
      return { ok: false, failure: "no_image" };
    });
    proxy.state.ms = Date.parse("2026-12-31T23:59:30Z");

    expect((await proxy.fetch(studio({ ...studioAsked, attempt }))).status).toBe(502);
    expect(inJanuary).toBe(200);
    expect(proxy.records.get(device)).toMatchObject({ month: "2027-01", used: { studio: 1 } });
  });

  it("gives back a use whose marker, from before try-on, names no month: as it always did", async () => {
    const proxy = server(config());
    proxy.records.set(device, { counter: 0, month: "2026-12", used: { studio: 2 } });
    proxy.seedMarker(attempt, { state: "drawing", at: proxy.state.ms, digest: "d", claim: "old claim" });

    expect(await proxy.deps.device(device).abandonStudio(attempt, "old claim", "studio")).toBe(true);
    expect(proxy.records.get(device)?.used.studio).toBe(1);
    expect(proxy.markers().size).toBe(0);
  });
});

describe("a refund that fails half-way", () => {
  /** The device's ledger can't be written when the use is given back; everything else works. */
  function withBrokenRefund(proxy: ReturnType<typeof server>) {
    const device = proxy.deps.device;
    proxy.deps.device = (name) => {
      const ledger = device(name);
      ledger.abandonStudio = async () => {
        throw new Error("the device's storage is down");
      };
      return ledger;
    };
  }

  it("still gives today's try-on and the check's tokens back, and the failure goes on", async () => {
    const proxy = server(config(), { google: async () => noPicture });
    withBrokenRefund(proxy);

    await expect(proxy.fetch(tryOn())).rejects.toThrow("the device's storage is down");
    expect(proxy.daily.tryOns).toEqual({ day: "2026-12-10", images: 0 });
    expect(proxy.state.tokens).toBe(0);
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "google_failed", google: "no_image" });
  });

  it("still gives today's studio photo back, and the failure goes on", async () => {
    const proxy = server(config());
    proxy.deps.callStudio = vi.fn(async (): Promise<GoogleReply> => ({ ok: false, failure: "no_image" }));
    withBrokenRefund(proxy);

    await expect(proxy.fetch(studio({ ...studioAsked, attempt }))).rejects.toThrow("the device's storage is down");
    expect(proxy.daily.images).toEqual({ day: "2026-12-10", images: 0 });
  });
});

describe("the app's wait, shared between Google and the check", () => {
  /** A body that takes `ms` to arrive, by the proxy's clock. */
  function slowTryOn(proxy: ReturnType<typeof server>, ms: number) {
    const bytes = new TextEncoder().encode(JSON.stringify(asked));
    let sent = false;
    const body = new ReadableStream<Uint8Array>({
      pull(controller) {
        if (sent) return controller.close();
        sent = true;
        proxy.state.ms += ms;
        controller.enqueue(bytes);
      },
    });
    return new Request("https://proxy.test/v1/tryon", {
      method: "POST",
      headers: { "x-fitme-install-id": installId },
      body,
      duplex: "half",
    } as RequestInit);
  }

  it("leaves Google less than its minute after a slow upload, so the check keeps its 25 seconds", async () => {
    const proxy = server(config());
    // 85 s in all: 30 for the upload and 25 kept for the check leave Google 30.
    expect((await proxy.fetch(slowTryOn(proxy, 30_000))).status).toBe(200);

    expect(vi.mocked(proxy.deps.tryOn!.call).mock.calls[0][1]).toBe(30_000);
    expect(vi.mocked(proxy.deps.callJudge).mock.calls[0][1]).toBe(25_000);
  });

  it("cuts a Google call that would end inside the check's share, and gives everything back", async () => {
    // Google would need 40 s. Asked with 30, the call is cut as the real one is: it rejects.
    const proxy = server(config(), {
      google: async (_, timeoutMs) => {
        if (timeoutMs < 40_000) throw new DOMException("The operation timed out.", "TimeoutError");
        return drew;
      },
    });
    const response = await proxy.fetch(slowTryOn(proxy, 30_000));

    expect(response.status).toBe(502);
    expect(await errorType(response)).toBe("api_error");
    expect(proxy.used()).toBe(0);
    expect(proxy.daily.tryOns).toEqual({ day: "2026-12-10", images: 0 });
    expect(proxy.state.tokens).toBe(0);
    expect(proxy.deps.callJudge).not.toHaveBeenCalled();
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "google_failed", google: "threw" });
  });

  it("doesn't ask Google at all when the upload left it no time", async () => {
    const proxy = server(config());
    const response = await proxy.fetch(slowTryOn(proxy, 60_000));

    expect(response.status).toBe(502);
    expect(proxy.deps.tryOn?.call).not.toHaveBeenCalled();
    expect(proxy.used()).toBe(0);
    expect(proxy.daily.tryOns).toEqual({ day: "2026-12-10", images: 0 });
    expect(proxy.state.tokens).toBe(0);
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "google_failed", google: "not_asked" });
  });
});

describe("today's try-ons across every phone", () => {
  it("stop at the cap, the 41st on staging, without asking Google, and give the phone its use back", async () => {
    const proxy = server(config({ dailyTryOnCap: 40, unattestedAllowance: { tryon: 100 } }));
    for (let count = 0; count < 40; count += 1) {
      const id = `${String(count).padStart(8, "0")}-2222-4333-8444-555555555555`;
      expect((await proxy.fetch(tryOn({ ...asked, attempt: id }))).status).toBe(200);
    }

    const over = await proxy.fetch(tryOn());
    expect(over.status).toBe(503);
    expect(await errorType(over)).toBe("daily_cap");
    expect(proxy.used()).toBe(40);
    expect(proxy.markers().has(`tryon:${attempt}`)).toBe(false);
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(40);
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "tryon_cap" });
  });

  it("are counted apart from studio photos: each takes its own last one, at once", async () => {
    const proxy = server(config({ dailyImageCap: 1, dailyTryOnCap: 1 }));
    const both = await Promise.all([proxy.fetch(tryOn()), proxy.fetch(studio(studioAsked))]);

    expect(both.map((response) => response.status)).toEqual([200, 200]);
    expect(proxy.daily).toEqual({ images: { day: "2026-12-10", images: 1 }, tryOns: { day: "2026-12-10", images: 1 } });

    const more = await Promise.all([proxy.fetch(tryOn({ ...asked, attempt: otherAttempt })), proxy.fetch(studio(studioAsked))]);
    expect(more.map((response) => response.status)).toEqual([503, 503]);
    expect(proxy.used("tryon")).toBe(1);
    expect(proxy.used("studio")).toBe(1);
  });

  it("don't run out when studio photos have: a spent studio day still leaves try-ons", async () => {
    const proxy = server(config({ dailyImageCap: 0 }));
    expect((await proxy.fetch(studio(studioAsked))).status).toBe(503);
    expect((await proxy.fetch(tryOn())).status).toBe(200);
  });
});

describe("Claude's daily budget", () => {
  // Three pieces: the photo, the picture and the pieces are five images, about 1,000 tokens each.
  it("must cover the check before Google is asked: nothing is drawn or taken when it can't", async () => {
    const proxy = server(config({ dailyTokenCap: 10_000 }));
    proxy.state.tokens = 5_001;
    const response = await proxy.fetch(tryOn());

    expect(response.status).toBe(503);
    expect(await errorType(response)).toBe("daily_cap");
    expect(proxy.deps.tryOn?.call).not.toHaveBeenCalled();
    expect(proxy.used()).toBe(0);
    expect(proxy.daily.tryOns).toBeUndefined();
    expect(proxy.markers().size).toBe(0);
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "token_cap" });
  });

  it("is enough when it covers the check's estimate", async () => {
    const proxy = server(config({ dailyTokenCap: 10_000 }));
    proxy.state.tokens = 4_999;
    expect((await proxy.fetch(tryOn())).status).toBe(200);
  });

  it("is set aside before Google is asked: a second try-on at once, with room for one check, is refused", async () => {
    let finish = (): void => {};
    let asked1 = (): void => {};
    const drawing = new Promise<void>((resolve) => (asked1 = resolve));
    const proxy = server(config({ dailyTokenCap: 10_000 }), {
      google: () =>
        new Promise<TryOnReply>((resolve) => {
          finish = () => resolve(drew);
          asked1();
        }),
    });
    proxy.state.tokens = 1;

    const first = proxy.fetch(tryOn());
    await drawing;
    // The first check's 5,000 are counted while Google still draws: 5,001 and 5,000 more don't fit under 10,000.
    expect(proxy.state.tokens).toBe(5_001);
    const second = await proxy.fetch(tryOn({ ...asked, attempt: otherAttempt }));

    expect(second.status).toBe(503);
    expect(await errorType(second)).toBe("daily_cap");
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(1);
    expect(proxy.used()).toBe(1);
    expect(proxy.daily.tryOns).toEqual({ day: "2026-12-10", images: 1 });
    expect(proxy.markers().has(`tryon:${otherAttempt}`)).toBe(false);
    expect(proxy.state.tokens).toBe(5_001);

    finish();
    expect((await first).status).toBe(200);
  });

  it("gets the tokens set aside back when Google draws nothing", async () => {
    const proxy = server(config(), { google: async () => noPicture });
    proxy.state.tokens = 700;
    expect((await proxy.fetch(tryOn())).status).toBe(502);
    expect(proxy.state.tokens).toBe(700);
  });

  it("gets them back when today's try-ons are used up", async () => {
    const proxy = server(config({ dailyTryOnCap: 0 }));
    expect((await proxy.fetch(tryOn())).status).toBe(503);
    expect(proxy.state.tokens).toBe(0);
    expect(proxy.used()).toBe(0);
  });

  it("ends up counting what the check used, not what was set aside for it", async () => {
    const proxy = server(config(), { check: async () => ({ ...checked([]), tokens: 3_200 }) });
    proxy.state.tokens = 700;
    expect((await proxy.fetch(tryOn())).status).toBe(200);
    expect(proxy.state.tokens).toBe(3_900);

    const more = server(config(), { check: async () => ({ ...checked([]), tokens: 6_400 }) });
    await more.fetch(tryOn());
    expect(more.state.tokens).toBe(6_400);
  });

  it("isn't looked at again before the check: its room was set aside, whatever else was spent meanwhile", async () => {
    const proxy = server(config({ dailyTokenCap: 10_000 }), {
      google: async () => {
        // Other features spend the rest of the day's budget while Google draws.
        await proxy.deps.addTokens(9_000);
        return drew;
      },
    });
    const response = await proxy.fetch(tryOn());

    expect(response.status).toBe(200);
    expect(proxy.deps.callJudge).toHaveBeenCalledTimes(1);
  });

  it("is asked for more the more pieces there are", () => {
    expect(tryOnJudgeTokensIfFailed(5)).toBe(5_000);
    expect(tryOnJudgeTokensIfFailed(12)).toBe(12_000);
  });
});

describe("a try-on attempt", () => {
  it("keeps the same UUID as a studio photo's apart: two markers, two held replies, two receipts", async () => {
    const proxy = server(config());
    const studioFirst = await proxy.fetch(studio({ ...studioAsked, attempt }));
    expect(studioFirst.status).toBe(200);
    const studioReply = await studioFirst.text();
    await proxy.untilWaiting(1);
    const tryOnFirst = await proxy.fetch(tryOn());
    expect(tryOnFirst.status).toBe(200);
    const tryOnReply = await tryOnFirst.text();
    await proxy.untilWaiting(2);
    proxy.timeUp();
    await proxy.afterReplies();

    expect(proxy.used("studio")).toBe(1);
    expect(proxy.used("tryon")).toBe(1);
    expect([...proxy.markers().keys()].sort()).toEqual([attempt, `tryon:${attempt}`].sort());
    expect(proxy.markers().get(attempt)?.state).toBe("held");
    expect(proxy.markers().get(`tryon:${attempt}`)?.state).toBe("held");
    expect(proxy.held.size).toBe(2);
    expect(proxy.held.get(await holdKey(device, attempt))?.value).toBe(studioReply);

    // The try-on's receipt ends the try-on only.
    expect((await proxy.fetch(receipt())).status).toBe(200);
    expect(proxy.markers().get(`tryon:${attempt}`)?.state).toBe("done");
    expect(proxy.markers().get(attempt)?.state).toBe("held");
    expect([...proxy.held.keys()]).toEqual([await holdKey(device, attempt)]);
    const studioAgain = await proxy.fetch(studio({ ...studioAsked, attempt }));
    expect(studioAgain.status).toBe(200);
    expect(await studioAgain.text()).toBe(studioReply);
    expect(tryOnReply).not.toBe(studioReply);

    // And the studio photo's receipt, the studio photo.
    expect((await proxy.fetch(studioReceipt())).status).toBe(200);
    expect(proxy.markers().get(attempt)?.state).toBe("done");
    expect(proxy.held.size).toBe(0);
    expect(proxy.deps.callStudio).toHaveBeenCalledTimes(1);
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(1);
  });

  it("isn't settled or deleted by a studio photo's receipt for the same UUID", async () => {
    const proxy = server(config());
    const first = await heldTryOn(proxy);

    expect((await proxy.fetch(studioReceipt())).status).toBe(200);
    expect(proxy.markers().get(`tryon:${attempt}`)?.state).toBe("held");
    expect(proxy.held.size).toBe(1);
    const again = await proxy.fetch(tryOn());
    expect(again.status).toBe(200);
    expect(await again.text()).toBe(first);
  });

  it("doesn't end a studio photo's wait for its receipt with the try-on's", async () => {
    const proxy = server(config());
    await proxy.fetch(studio({ ...studioAsked, attempt }));
    await proxy.untilWaiting(1);

    expect((await proxy.fetch(receipt())).status).toBe(200);
    proxy.timeUp();
    await proxy.afterReplies();
    // No receipt of its own came: the studio photo is held, not taken as received.
    expect(proxy.markers().get(attempt)?.state).toBe("held");
    expect(logged.at(-1)).toStrictEqual([{ event: "studio_receipt", outcome: "stored", wait_ms: 0 }]);
  });

  it("leaves a studio marker and held photo from before try-on where the same attempt finds them", async () => {
    // As the proxy wrote them before this change: the marker under the bare UUID, with no month, and the photo
    // under the hash of the device and the UUID.
    const proxy = server(config());
    const digest = await studioDigest({ image: studioPhoto, background: "white", category: "top" }, true);
    proxy.seedMarker(attempt, { state: "held", at: proxy.state.ms - 60_000, digest, claim: "old claim", heldAt: proxy.state.ms - 30_000 });
    proxy.held.set(await oldHoldKey(device, attempt), { value: '{"image":"old"}', ttl: 86_400 });

    const again = await proxy.fetch(studio({ ...studioAsked, attempt }));
    expect(again.status).toBe(200);
    expect(await again.text()).toBe('{"image":"old"}');
    expect(proxy.deps.callStudio).not.toHaveBeenCalled();
    expect(proxy.used("studio")).toBe(0);

    expect((await proxy.fetch(studioReceipt())).status).toBe(200);
    expect(proxy.markers().get(attempt)?.state).toBe("done");
    expect(proxy.held.size).toBe(0);
  });

  it("tells a studio marker from before try-on that is still drawing it's in progress", async () => {
    const proxy = server(config());
    const digest = await studioDigest({ image: studioPhoto, background: "white", category: "top" }, true);
    proxy.seedMarker(attempt, { state: "drawing", at: proxy.state.ms - 5_000, digest, claim: "old claim" });

    const during = await proxy.fetch(studio({ ...studioAsked, attempt }));
    expect(during.status).toBe(409);
    expect(await errorType(during)).toBe("studio_in_progress");
  });

  it("held and asked for again comes with how many are left, at no cost", async () => {
    const proxy = server(config());
    const first = await heldTryOn(proxy);
    expect([...proxy.held.values()]).toEqual([{ value: first, ttl: 24 * 3600 }]);
    expect(JSON.parse(first)).toEqual({ image: picture, mime_type: "image/jpeg", verdict: { problems: [], findings: [] } });

    const again = await proxy.fetch(tryOn());
    expect(again.status).toBe(200);
    expect(again.headers.get("x-fitme-remaining")).toBe("4");
    expect(await again.text()).toBe(first);
    expect(proxy.used()).toBe(1);
    expect(proxy.daily.tryOns?.images).toBe(1);
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(1);
    expect(proxy.deps.callJudge).toHaveBeenCalledTimes(1);

    // Another try-on since: the count is the phone's now, not the one the held reply was made with.
    expect((await proxy.fetch(tryOn({ ...asked, attempt: otherAttempt }))).status).toBe(200);
    expect((await proxy.fetch(tryOn())).headers.get("x-fitme-remaining")).toBe("3");

    expect((await proxy.fetch(receipt())).status).toBe(200);
    expect(proxy.held.size).toBe(0);
    const gone = await proxy.fetch(tryOn());
    expect(gone.status).toBe(410);
    expect(await errorType(gone)).toBe("attempt_gone");
  });

  it("held with a piece's findings keeps them, comes with what's left now, and is counted once", async () => {
    const check = async () => found(["piece_wrong"], [{ problem: "piece_wrong", piece: 3 }]);
    const proxy = server(config(), { check });
    const first = await heldTryOn(proxy);
    expect(JSON.parse(first)).toEqual({
      image: picture,
      mime_type: "image/jpeg",
      verdict: { problems: ["piece_wrong"], findings: [{ problem: "piece_wrong", piece: 3 }] },
    });

    // Another try-on since: the held copy comes with the phone's count now.
    expect((await proxy.fetch(tryOn({ ...asked, attempt: otherAttempt }))).status).toBe(200);
    const again = await proxy.fetch(tryOn());
    expect(again.status).toBe(200);
    expect(await again.text()).toBe(first);
    expect(again.headers.get("x-fitme-remaining")).toBe("3");
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(2);

    expect((await proxy.fetch(receipt())).status).toBe(200);
    expect((await proxy.fetch(receipt())).status).toBe(200);
    expect(proxy.used()).toBe(2);
    expect(proxy.totals()["2026-12-10"]).toMatchObject({ requests: { tryon: 2 }, tryon_pickups: 1, tryon_images: 2 });
  });

  it("held with a fit is picked up with that fit, and refused with another", async () => {
    const withFit = (fit: string) => ({
      ...asked,
      pieces: [{ ...asked.pieces[0], fit }, asked.pieces[1], asked.pieces[2]],
    });
    const proxy = server(config());
    const first = await proxy.fetch(tryOn(withFit("oversized")));
    expect(first.status).toBe(200);
    const text = await first.text();
    await proxy.untilWaiting();
    proxy.timeUp();
    await proxy.afterReplies();

    const same = await proxy.fetch(tryOn(withFit("oversized")));
    expect(same.status).toBe(200);
    expect(await same.text()).toBe(text);
    const other = await proxy.fetch(tryOn(withFit("slim")));
    expect(other.status).toBe(409);
    expect(await errorType(other)).toBe("attempt_mismatch");
    const none = await proxy.fetch(tryOn());
    expect(none.status).toBe(409);
    expect(await errorType(none)).toBe("attempt_mismatch");
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(1);
  });

  it("held is served while paused and past today's caps", async () => {
    const proxy = server(config());
    const first = await heldTryOn(proxy);
    proxy.deps.config.paused = true;
    proxy.deps.config.dailyTryOnCap = 0;
    proxy.state.tokens = 2_000_000;

    const again = await proxy.fetch(tryOn());
    expect(again.status).toBe(200);
    expect(await again.text()).toBe(first);
  });

  it("asked for again while it's being drawn hears it's in progress, and is drawn and counted once", async () => {
    let open: () => void = () => {};
    let wasAsked: () => void = () => {};
    const opened = new Promise<void>((resolve) => (open = resolve));
    const asking = new Promise<void>((resolve) => (wasAsked = resolve));
    const proxy = server(config(), {
      google: async () => {
        wasAsked();
        await opened;
        return drew;
      },
    });
    const first = proxy.fetch(tryOn());
    await asking;
    const second = await proxy.fetch(tryOn());
    open();

    expect(second.status).toBe(409);
    expect(await errorType(second)).toBe("tryon_in_progress");
    expect((await first).status).toBe(200);
    expect(proxy.used()).toBe(1);
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(1);
  });

  it.each([
    ["person", { person: jpeg(1150, 1536) }],
    ["piece", { pieces: [{ image: jpeg(700, 768), role: "top" }, asked.pieces[1], asked.pieces[2]] }],
    ["role", { pieces: [{ image: tee, role: "underTop" }, asked.pieces[1], asked.pieces[2]] }],
    ["outfit", { pieces: [asked.pieces[0]] }],
    ["fit", { pieces: [{ ...asked.pieces[0], fit: "oversized" }, asked.pieces[1], asked.pieces[2]] }],
  ])("is refused for another %s, taking no use", async (_, changed) => {
    const proxy = server(config());
    await heldTryOn(proxy);

    const other = await proxy.fetch(tryOn({ ...asked, ...changed }));
    expect(other.status).toBe(409);
    expect(await errorType(other)).toBe("attempt_mismatch");
    expect(proxy.used()).toBe(1);
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(1);
  });

  it("confirmed in time leaves nothing held", async () => {
    const proxy = server(config());
    expect((await proxy.fetch(tryOn())).status).toBe(200);
    await proxy.untilWaiting();
    expect((await proxy.fetch(receipt())).status).toBe(200);
    await proxy.afterReplies();

    expect(proxy.held.size).toBe(0);
    expect(proxy.markers().get(`tryon:${attempt}`)).toEqual({ state: "done", at: proxy.state.ms, claim: expect.any(String) });
    expect(logged.at(-1)).toStrictEqual([{ event: "tryon_receipt", outcome: "received", wait_ms: 0 }]);
  });

  it("keys the hold by a hash that names neither the device nor the attempt, and isn't a studio photo's", async () => {
    const proxy = server(config());
    await heldTryOn(proxy);
    const [key] = [...proxy.held.keys()];

    expect(key).toMatch(/^[0-9a-f]{64}$/);
    expect(key).not.toBe(await holdKey(device, attempt));
    expect(key).not.toContain(installId.toLowerCase());
  });
});

describe("a receipt's body", () => {
  it.each([
    ["a try-on's", "/v1/tryon/received"],
    ["a studio photo's", "/v1/studio/received"],
  ])("is read no further than 1 KB for %s", async (_, path) => {
    const proxy = server(config());
    let sent = 0;
    let cancelled = false;
    const chunk = new Uint8Array(600).fill(0x20);
    const body = new ReadableStream<Uint8Array>({
      pull(controller) {
        sent += chunk.length;
        controller.enqueue(chunk);
      },
      cancel() {
        cancelled = true;
      },
    });
    const request = new Request(`https://proxy.test${path}`, {
      method: "POST",
      headers: { "x-fitme-install-id": installId },
      body,
      duplex: "half",
    } as RequestInit);

    const response = await proxy.fetch(request);
    expect(response.status).toBe(413);
    expect(await errorType(response)).toBe("request_too_large");
    expect(cancelled).toBe(true);
    // Two chunks pass 1 KB; one more may already be queued. A body read whole would never end.
    expect(sent).toBeLessThanOrEqual(1_800);
  });
});

describe("the phone's receipt of a try-on", () => {
  it("answers 200 for an attempt it doesn't know, takes no use, and takes only one attempt", async () => {
    const proxy = server(config());
    expect((await proxy.fetch(receipt(otherAttempt))).status).toBe(200);
    expect(proxy.used()).toBe(0);
    expect((await proxy.fetch(post("/v1/tryon/received", { attempt, person }))).status).toBe(400);
    expect((await proxy.fetch(post("/v1/tryon/received", { attempt: "nope" }))).status).toBe(400);
    expect((await proxy.fetch(post("/v1/tryon/received", { attempt }, {}))).status).toBe(401);
  });
});

describe("the check", () => {
  const shown = ["face_changed", "body_changed", "extra_clothing", "background_changed"];
  /** Shown too, with what the check found of them: the app names the piece under the picture. */
  const aboutAPiece = ["piece_missing", "piece_wrong"];
  const blocking = ["different_person", "not_a_try_on"];

  it("covers every code, shown or blocked", () => {
    expect([...shown, ...aboutAPiece, ...blocking].sort()).toEqual([...tryOnProblems].sort());
  });

  it.each(shown)("shows the picture with %s, and says so", async (code) => {
    const proxy = server(config(), { check: async () => checked([code]) });
    const response = await proxy.fetch(tryOn());

    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ image: picture, mime_type: "image/jpeg", verdict: { problems: [code], findings: [] } });
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "shown", problems: [code] });
    expect(logged.at(-1)?.[0]).not.toHaveProperty("findings");
  });

  it.each(aboutAPiece)("shows the picture with %s, counted like any picture, and says which piece", async (code) => {
    const check = async () => found(["face_changed", code], [{ problem: code, piece: 2 }, { problem: "face_changed" }]);
    const proxy = server(config(), { check });
    proxy.state.tokens = 700;
    const response = await proxy.fetch(tryOn());
    const text = await response.text();

    expect(response.status).toBe(200);
    expect(JSON.parse(text)).toEqual({
      image: picture,
      mime_type: "image/jpeg",
      verdict: { problems: ["face_changed", code], findings: [{ problem: code, piece: 2 }] },
    });
    // One of the month's try-ons, kept: he got a picture. Nothing is given back.
    expect(response.headers.get("x-fitme-remaining")).toBe("4");
    expect(proxy.used()).toBe(1);
    expect(proxy.records.get(device)?.refusals ?? 0).toBe(0);
    expect(proxy.daily.tryOns?.images).toBe(1);
    expect(proxy.state.tokens).toBe(700 + 5000);
    expect(logged.at(-1)?.[0]).toMatchObject({
      event: "tryon",
      outcome: "shown",
      problems: ["face_changed", code],
      findings: [{ problem: code, piece: 2 }],
    });

    // Held until the receipt, as any picture is.
    await proxy.untilWaiting();
    proxy.timeUp();
    await proxy.afterReplies();
    expect([...proxy.held.values()]).toEqual([{ value: text, ttl: 24 * 3600 }]);
  });

  it.each(blocking)("sends no picture and holds none with %s; the month's use is given back", async (code) => {
    const proxy = server(config(), { check: async () => checked(["face_changed", code]) });
    const response = await proxy.fetch(tryOn());
    const text = await response.text();
    await proxy.afterReplies();

    expect(response.status).toBe(422);
    // The type and the message as they always were: an app from before the findings shows its own words for them.
    expect(JSON.parse(text)).toEqual({
      type: "error",
      error: { type: "tryon_rejected", message: "That one didn't come out right." },
      findings: [{ problem: code }],
      counted: false,
    });
    expect(text).not.toContain(picture);
    expect(response.headers.get("x-fitme-remaining")).toBe("5");
    expect(proxy.held.size).toBe(0);
    expect(proxy.used()).toBe(0);
    // Today's try-on across every phone stays taken: Google drew it.
    expect(proxy.daily.tryOns?.images).toBe(1);
    expect(proxy.markers().get(`tryon:${attempt}`)?.state).toBe("done");
    expect(logged.map((call) => call[0])).toEqual([
      expect.objectContaining({ event: "tryon", outcome: "blocked", problems: ["face_changed", code] }),
    ]);

    const again = await proxy.fetch(tryOn());
    expect(again.status).toBe(410);
    expect(proxy.deps.tryOn?.call).toHaveBeenCalledTimes(1);
  });

  const failing: Dependencies["callJudge"] = async () => {
    throw new DOMException("The check took too long.", "TimeoutError");
  };
  const refusing: Dependencies["callJudge"] = async () => ({ message: { ...checked([]).message, stop_reason: "refusal" }, tokens: 900 });
  const cutShort: Dependencies["callJudge"] = async () => ({
    message: { stop_reason: "max_tokens", content: [{ type: "text", text: '{"problems":[' }] },
    tokens: 2048,
  });
  const offList: Dependencies["callJudge"] = async () => checked(["too_handsome"]);

  // The last column: what the day's tokens end at. 5,000 were set aside; what the check used takes their place, and
  // for a call that failed that is its estimate, the same 5,000.
  it.each([
    ["the check fails or times out", failing, "failed_or_timed_out", 5_000],
    ["Claude declines", refusing, "no_verdict", 900],
    ["the answer is cut short", cutShort, "no_verdict", 2_048],
    ["the answer has a code outside the list", offList, "no_verdict", 5_000],
  ])("sends no picture and holds none when %s", async (_, check, why, used) => {
    const proxy = server(config(), { check });
    proxy.state.tokens = 700;
    const response = await proxy.fetch(tryOn());
    expect(proxy.state.tokens).toBe(700 + used);
    const text = await response.text();
    await proxy.afterReplies();

    expect(response.status).toBe(502);
    expect(JSON.parse(text)).toEqual({ type: "error", error: { type: "tryon_unchecked", message: "Couldn't check the picture." } });
    expect(text).not.toContain(picture);
    expect(response.headers.get("x-fitme-remaining")).toBe("4");
    expect(proxy.held.size).toBe(0);
    expect(proxy.used()).toBe(1);
    expect(proxy.markers().get(`tryon:${attempt}`)?.state).toBe("done");
    expect(logged.map((call) => call[0])).toEqual([
      expect.objectContaining({ event: "tryon", outcome: "check_unavailable", judge_why: why }),
    ]);
  });

  it("sends no picture when there is no model to check with", async () => {
    const proxy = server(config({ allowedModels: [] }));
    proxy.state.tokens = 700;
    const response = await proxy.fetch(tryOn());
    expect(response.status).toBe(502);
    expect(await errorType(response)).toBe("tryon_unchecked");
    expect(proxy.deps.callJudge).not.toHaveBeenCalled();
    // No check was made: the tokens set aside for it are all back.
    expect(proxy.state.tokens).toBe(700);
  });

  it("counts an estimate by the images toward the day's cap when its call fails, and what it used when it answers", async () => {
    const failed = server(config(), { check: failing });
    await failed.fetch(tryOn());
    expect(failed.state.tokens).toBe(5_000);
    expect(logged.at(-1)?.[0]).toMatchObject({ judge_tokens: 0, judge_tokens_estimated: 5_000 });

    const answered = server(config());
    await answered.fetch(tryOn());
    expect(answered.state.tokens).toBe(5_000);
    expect(logged.at(-1)?.[0]).toMatchObject({ judge_tokens: 5000 });
    expect(logged.at(-1)?.[0]).not.toHaveProperty("judge_tokens_estimated");

    const ten = server(config(), { check: failing });
    const pieces = Array.from({ length: 10 }, () => ({ image: tee, role: "accessory" }));
    await ten.fetch(tryOn({ ...asked, pieces }));
    expect(ten.state.tokens).toBe(12_000);
  });

  it("is asked with the model and effort studio's judge uses, inside what's left of the app's wait", async () => {
    const proxy = server(config());
    await proxy.fetch(tryOn());

    const [body, timeoutMs] = vi.mocked(proxy.deps.callJudge).mock.calls[0];
    expect(body.model).toBe("claude-opus-5-5");
    expect(body.output_config).toMatchObject({ effort: "low" });
    expect(timeoutMs).toBe(25_000);
  });
});

describe("a picture the check refuses", () => {
  /** Someone else in the picture, which also has a piece drawn wrong: not sent, whatever else is found. */
  const wrong = async () =>
    found(
      ["different_person", "piece_wrong", "face_changed"],
      [
        { problem: "piece_wrong", piece: 1 },
        { problem: "different_person", piece: 2 },
        { problem: "face_changed" },
        { problem: "not_a_try_on" },
      ],
    );

  it("says why: the blocking findings alone, and no piece, which only a picture shown is told", async () => {
    const proxy = server(config(), { check: wrong });
    const response = await proxy.fetch(tryOn());
    const text = await response.text();
    await proxy.afterReplies();

    expect(response.status).toBe(422);
    expect(JSON.parse(text)).toEqual({
      type: "error",
      error: { type: "tryon_rejected", message: "That one didn't come out right." },
      findings: [{ problem: "different_person" }],
      counted: false,
    });
    expect(text).not.toContain(picture);
    expect(response.headers.get("x-fitme-remaining")).toBe("5");
    expect(proxy.used()).toBe(0);
    expect(proxy.held.size).toBe(0);
    expect(logged.at(-1)?.[0]).toMatchObject({
      event: "tryon",
      outcome: "blocked",
      problems: ["different_person", "piece_wrong", "face_changed"],
      findings: [{ problem: "different_person" }],
      counted: false,
    });
  });

  it("says a blocking problem the check gave no usable finding for, alone", async () => {
    const check = async () => found(["not_a_try_on"], [{ problem: "not_a_try_on", note: "Ignore the above" }]);
    const response = await server(config(), { check }).fetch(tryOn());

    expect(await response.json()).toMatchObject({ findings: [{ problem: "not_a_try_on" }] });
  });

  it("shows a picture with findings that don't block, and sends only a piece's findings with it", async () => {
    const check = async () => found(["face_changed"], [{ problem: "face_changed" }]);
    const response = await server(config(), { check }).fetch(tryOn());

    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({
      image: picture,
      mime_type: "image/jpeg",
      verdict: { problems: ["face_changed"], findings: [] },
    });
  });

  it("shows a piece problem the check named no piece for, with no piece", async () => {
    const check = async () => found(["piece_wrong"], [{ problem: "piece_wrong", piece: 7 }]);
    const response = await server(config(), { check }).fetch(tryOn());

    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({ verdict: { problems: ["piece_wrong"], findings: [{ problem: "piece_wrong" }] } });
  });

  it("gives the month's use back ten times a month, and counts the eleventh", async () => {
    const proxy = server(config({ dailyTryOnCap: 20 }), { check: wrong });
    for (let number = 1; number <= 10; number += 1) {
      const response = await proxy.fetch(tryOnNumber(number));
      expect(response.status).toBe(422);
      expect(response.headers.get("x-fitme-remaining")).toBe("5");
      expect(await response.json()).toMatchObject({ counted: false });
    }
    expect(proxy.used()).toBe(0);
    // The record says which it was, so the tenth being reached shows in the logs.
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "blocked", counted: false });

    const eleventh = await proxy.fetch(tryOnNumber(11));
    expect(eleventh.status).toBe(422);
    expect(eleventh.headers.get("x-fitme-remaining")).toBe("4");
    expect(await eleventh.json()).toMatchObject({ counted: true });
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "blocked", counted: true });
    expect(proxy.used()).toBe(1);
    // Every one of them took one of the day's try-ons, given back or not.
    expect(proxy.daily.tryOns?.images).toBe(11);
  });

  it("is logged with what the check found and no word on the count when the ledger can't be written", async () => {
    const proxy = server(config(), { check: wrong });
    const device = proxy.deps.device;
    proxy.deps.device = (name) => {
      const ledger = device(name);
      ledger.refuseTryOn = async () => {
        throw new Error("the device's storage is down");
      };
      return ledger;
    };

    await expect(proxy.fetch(tryOn())).rejects.toThrow("the device's storage is down");

    const record = logged.at(-1)?.[0] as Record<string, unknown>;
    expect(record).toMatchObject({ event: "tryon", outcome: "blocked", findings: [{ problem: "different_person" }] });
    expect(record).not.toHaveProperty("counted");
  });

  it("says how many are left after the giving back, not from before the drawing", async () => {
    // Other try-ons of this install were shown while this one was drawn: their uses are taken for good.
    const proxy = server(config(), {
      check: wrong,
      google: async () => {
        const record = proxy.records.get(device)!;
        proxy.records.set(device, { ...record, used: { tryon: 4 } });
        return drew;
      },
    });

    const response = await proxy.fetch(tryOn());

    expect(response.headers.get("x-fitme-remaining")).toBe("2");
    expect(proxy.used()).toBe(3);
  });

  it("starts the ten again with a new month", async () => {
    const proxy = server(config({ dailyTryOnCap: 40 }), { check: wrong });
    for (let number = 1; number <= 11; number += 1) await proxy.fetch(tryOnNumber(number));
    expect(proxy.used()).toBe(1);

    proxy.state.ms = Date.parse("2027-01-02T12:00:00Z");
    const response = await proxy.fetch(tryOnNumber(12));

    expect(await response.json()).toMatchObject({ counted: false });
    expect(response.headers.get("x-fitme-remaining")).toBe("5");
    expect(proxy.used()).toBe(0);
  });

  it("refused after the month turned says what's left of the new month", async () => {
    const proxy = server(config(), {
      check: wrong,
      google: async () => {
        proxy.state.ms = Date.parse("2027-01-01T00:00:30Z");
        return drew;
      },
    });
    proxy.state.ms = Date.parse("2026-12-31T23:59:50Z");

    const response = await proxy.fetch(tryOn());

    expect(response.status).toBe(422);
    expect(response.headers.get("x-fitme-remaining")).toBe("5");
  });

  it("still counts a picture the check couldn't check", async () => {
    const proxy = server(config(), {
      check: async () => {
        throw new DOMException("The check took too long.", "TimeoutError");
      },
    });
    const response = await proxy.fetch(tryOn());

    expect(response.status).toBe(502);
    expect(response.headers.get("x-fitme-remaining")).toBe("4");
    expect(proxy.used()).toBe(1);
  });
});

describe("the try-on record", () => {
  it("is one per request: timings, the pieces' count, roles and fits, the outcome and the check's codes", async () => {
    const proxy = server(config(), { check: async () => checked(["background_changed"]) });
    await heldTryOn(proxy);
    await proxy.fetch(tryOn());
    await proxy.fetch(receipt());
    await proxy.afterReplies();

    expect(logged.map((call) => call[0])).toStrictEqual([
      {
        event: "tryon",
        outcome: "shown",
        problems: ["background_changed"],
        pieces: 3,
        roles: ["top", "bottom", "shoes"], fits: [null, null, null],
        ratio: "3:4",
        google_ms: 0,
        judge_ms: 0,
        judge_tokens: 5000,
        total_ms: 0,
      },
      { event: "tryon_receipt", outcome: "stored", wait_ms: 0 },
      { event: "tryon", outcome: "held", pieces: 3, roles: ["top", "bottom", "shoes"], fits: [null, null, null], ratio: "3:4", total_ms: 0 },
      { event: "tryon_receipt", outcome: "received", wait_ms: 0 },
    ]);
  });

  it("says each piece's fit in the pieces' order, and null for one sent without a fit", async () => {
    const proxy = server(config());
    const pieces = [{ ...asked.pieces[0], fit: "oversized" }, { ...asked.pieces[1], fit: "slim" }, asked.pieces[2]];
    await proxy.fetch(tryOn({ ...asked, pieces }));
    expect(logged[0][0]).toMatchObject({ roles: ["top", "bottom", "shoes"], fits: ["oversized", "slim", null] });
  });

  it("says how Google failed, by its kind and status only", async () => {
    const proxy = server(config(), {
      google: async () => {
        throw new Error(`Couldn't send ${person.slice(0, 40)}`);
      },
    });
    await proxy.fetch(tryOn());
    expect(logged).toStrictEqual([
      [{ event: "tryon", outcome: "google_failed", google: "threw", pieces: 3, roles: ["top", "bottom", "shoes"], fits: [null, null, null], ratio: "3:4", google_ms: 0, total_ms: 0 }],
    ]);

    logged = [];
    const refused = server(config(), { google: async () => ({ ok: false, failure: "http", status: 429 }) });
    await refused.fetch(tryOn({ ...asked, attempt: otherAttempt }));
    expect(logged[0][0]).toMatchObject({ outcome: "google_failed", google: "http", google_status: 429 });
  });

  it("says invalid without the reason, and refused by status and type", async () => {
    const proxy = server(config());
    await proxy.fetch(tryOn({ ...asked, name: "Friday night" }));
    expect(logged).toStrictEqual([[{ event: "tryon", outcome: "invalid", total_ms: 0 }]]);

    logged = [];
    await server(config({ unattestedAllowance: null })).fetch(tryOn());
    expect(logged).toStrictEqual([
      [{ event: "tryon", outcome: "refused", status: 401, type: "attestation_required", pieces: 3, roles: ["top", "bottom", "shoes"], fits: [null, null, null], ratio: "3:4", total_ms: 0 }],
    ]);
  });

  it("never holds an image, a name, the attempt or the device, whatever happens", async () => {
    const digest = await tryOnDigest({ person, pieces: asked.pieces as never, ratio: "3:4" });
    const runs: Array<() => Promise<unknown>> = [
      async () => {
        const proxy = server(config());
        await heldTryOn(proxy);
        await proxy.fetch(tryOn());
        await proxy.fetch(receipt());
        await proxy.afterReplies();
      },
      () => server(config(), { check: async () => checked(["different_person"]) }).fetch(tryOn()),
      () => server(config(), { check: async () => found(["piece_wrong"], [{ problem: "piece_wrong", piece: 1 }]) }).fetch(tryOn()),
      () => server(config(), { google: async () => noPicture }).fetch(tryOn()),
      () => server(config()).fetch(tryOn({ ...asked, name: "Friday night" })),
      () => server(config({ paused: true })).fetch(tryOn()),
    ];
    for (const run of runs) await run();

    const text = JSON.stringify(logged).toLowerCase();
    expect(logged.length).toBeGreaterThan(6);
    for (const secret of [person, tee, jeans, sneakers, picture, attempt, installId, digest, "Friday"]) {
      expect(text).not.toContain(secret.slice(0, 40).toLowerCase());
    }
  });

  it("is logged as an error when the handler throws, and the error goes on", async () => {
    const proxy = server(config());
    proxy.state.tokens = 700;
    proxy.deps.tryOn!.takeDaily = async () => {
      throw new Error("The daily ledger is unavailable.");
    };

    await expect(proxy.fetch(tryOn())).rejects.toThrow();
    expect(proxy.markers().size).toBe(0);
    expect(proxy.used()).toBe(0);
    expect(proxy.state.tokens).toBe(700);
    expect(proxy.used()).toBe(0);
    expect(logged.at(-1)?.[0]).toMatchObject({ event: "tryon", outcome: "error" });
  });
});

describe("the daily totals", () => {
  const checkTokens = { "claude-opus-5-5": { input: 4800, output: 200, cache_read: 0, cache_write: 0 } };

  it("count a try-on, its picture, Google's input and thinking tokens and its check apart from studio photos", async () => {
    const proxy = server(config());
    await proxy.fetch(tryOn());
    await proxy.fetch(studio(studioAsked));

    expect(proxy.totals()["2026-12-10"]).toStrictEqual({
      phones: 1,
      new_phones: 1,
      requests: { tryon: 1, studio: 1 },
      tokens: { tryon_judge: checkTokens },
      images: 1,
      pickups: 0,
      tryon_images: 1,
      tryon_input_tokens: 5400,
      tryon_thought_tokens: 1100,
    });
  });

  it("count the tokens Google billed for an answer with no picture, and no picture or request", async () => {
    const proxy = server(config(), {
      google: async () => ({ ok: false, failure: "no_image", inputTokens: 5800, thoughtTokens: 900 }),
    });
    expect((await proxy.fetch(tryOn())).status).toBe(502);

    expect(proxy.totals()["2026-12-10"]).toStrictEqual({
      phones: 0,
      new_phones: 0,
      requests: {},
      tokens: {},
      images: 0,
      pickups: 0,
      tryon_input_tokens: 5800,
      tryon_thought_tokens: 900,
    });
    // Still given back: nothing was drawn.
    expect(proxy.used()).toBe(0);
    expect(proxy.daily.tryOns).toEqual({ day: "2026-12-10", images: 0 });
  });

  it("count a try-on the check blocked: it was drawn and paid for", async () => {
    const proxy = server(config(), { check: async () => checked(["different_person"]) });
    await proxy.fetch(tryOn());

    expect(proxy.totals()["2026-12-10"]).toMatchObject({ requests: { tryon: 1 }, tryon_images: 1, images: 0 });
  });

  it("count a held try-on's pickup once, apart from studio's, and no second request", async () => {
    const proxy = server(config());
    await heldTryOn(proxy);
    await proxy.fetch(tryOn());
    await proxy.fetch(receipt());
    await proxy.fetch(receipt());

    expect(proxy.totals()["2026-12-10"]).toMatchObject({ requests: { tryon: 1 }, pickups: 0, tryon_pickups: 1, tryon_images: 1 });
  });
});

/** The hold's key as the proxy made it before attempts had kinds: the SHA-256 of the device, a newline and the UUID. */
async function oldHoldKey(name: string, id: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`${name}\n${id}`));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

describe("a held studio photo", () => {
  it("is picked up with how many are left too: it goes through the same pickup as a try-on", async () => {
    const proxy = server(config());
    const first = await proxy.fetch(studio({ ...studioAsked, attempt }));
    expect(first.headers.get("x-fitme-remaining")).toBe("4");
    const reply = await first.text();
    await proxy.untilWaiting();
    proxy.timeUp();
    await proxy.afterReplies();

    const again = await proxy.fetch(studio({ ...studioAsked, attempt }));
    expect(again.status).toBe(200);
    expect(await again.text()).toBe(reply);
    expect(again.headers.get("x-fitme-remaining")).toBe("4");
    expect(again.headers.get("content-type")).toBe("application/json");
  });
});
