// A device ledger's rules over a storage interface: the Durable Object wraps this with real storage, the tests with a
// map. Every method runs as one step for its device (the Durable Object serializes them), but `awaitReceipt`, which
// only waits.
import { AttestError, verifyAssertion, type AttestedKey } from "./attest";
import {
  attemptName,
  drawingLimitMs,
  markerLifetimeMs,
  type AttemptKind,
  type AttemptMarker,
  type AttemptStore,
  type ReceiptWaiters,
} from "./attempt";
import type { DeviceLedger, DeviceVerdict, Proof, StudioStart } from "./handler";
import {
  acceptCounter,
  giveBackRefusal,
  monthlyUsage,
  newDevice,
  returnUse,
  takeUse,
  usesLeft,
  type Allowance,
  type DeviceRecord,
  type MonthlyUsage,
} from "./ledger";
import type { Feature } from "./validate";

export interface RecordStore {
  get(): Promise<DeviceRecord | undefined>;
  put(record: DeviceRecord): Promise<void>;
}

/** The markers of studio and try-on attempts, and the requests waiting for the phone's receipt of one. */
export interface AttemptState {
  store: AttemptStore;
  receipts: ReceiptWaiters;
}

type Refusal = Extract<DeviceVerdict, { ok: false }>;

export class DeviceRules implements DeviceLedger {
  constructor(
    private readonly store: RecordStore,
    private readonly allowance: Allowance,
    private readonly unattestedAllowance: Allowance | null,
    private readonly now: () => Date = () => new Date(),
    /** Absent where nothing calls the studio attempt methods. */
    private readonly attemptState?: AttemptState,
  ) {}

  async register(key: AttestedKey): Promise<boolean> {
    const record = await this.store.get();
    if (record?.key) return false;
    await this.store.put({ ...(record ?? newDevice(this.now())), key, counter: 0 });
    return true;
  }

  async authorize(assertion: string, clientData: Uint8Array, feature: Feature, appIds: string[]): Promise<DeviceVerdict> {
    const proven = await this.prove({ kind: "assertion", assertion, clientData, appIds });
    if ("ok" in proven) return proven;
    return this.take(proven.record, feature, proven.allowance);
  }

  async authorizeUnattested(feature: Feature): Promise<DeviceVerdict> {
    const proven = await this.prove({ kind: "install" });
    if ("ok" in proven) return proven;
    return this.take(proven.record, feature, proven.allowance);
  }

  /** Gives back a use taken in `month` (`DeviceVerdict.month`); after the month has turned, nothing. */
  async returnUse(feature: Feature, month: string): Promise<void> {
    const record = await this.store.get();
    if (record) await this.store.put(returnUse(record, feature, month));
  }

  /**
   * This month's uses, read in one step with the proof's check: the counter is kept (a replay must be refused) and
   * nothing is taken. A record from an earlier month is read as a new month's, and left as it is.
   */
  async usage(proof: Proof): Promise<{ ok: true; usage: MonthlyUsage } | Refusal> {
    const proven = await this.prove(proof);
    if ("ok" in proven) return proven;
    if (proof.kind === "assertion") await this.store.put(proven.record);
    return { ok: true, usage: monthlyUsage(proven.record, proven.allowance, this.now()) };
  }

  /**
   * One step for a request with an attempt: the proof checked and its counter kept whatever the answer (a replay
   * must still be refused), then the attempt's marker decides. With none, the marker "drawing" and the month's use
   * are written together, unless `mayDraw` is false (paused, or past the day's token cap): then nothing is taken.
   *
   * Here and below, `kind` says whose attempt it is and which allowance it draws on. Left out, it's a studio photo's,
   * as before try-on; the handler always says.
   */
  async beginStudio(
    proof: Proof,
    attempt: string,
    digest: string,
    mayDraw: boolean,
    kind: AttemptKind = "studio",
  ): Promise<StudioStart> {
    const proven = await this.prove(proof);
    if ("ok" in proven) return proven;
    const { store } = this.attempts();
    const now = this.now();
    const name = attemptName(kind, attempt);
    const marker = await store.marker(name);
    if (!marker) {
      const taken = mayDraw ? takeUse(proven.record, kind, proven.allowance, now) : null;
      if (!taken) {
        await this.store.put(proven.record);
        if (!mayDraw) return { ok: true, start: "stopped" };
        return denied(429, "allowance_exceeded", "This month's AI allowance is used up. It resets on the 1st.");
      }
      const claim = crypto.randomUUID();
      const drawing: AttemptMarker = { state: "drawing", at: now.getTime(), digest, claim, month: taken.record.month };
      await store.write({ record: taken.record, attempt: name, marker: drawing });
      await store.armAlarm(drawing.at + markerLifetimeMs);
      return { ok: true, start: "draw", remaining: taken.remaining, claim };
    }
    await this.store.put(proven.record);
    if (marker.state === "done") return { ok: true, start: "gone" };
    if (marker.digest !== digest) return { ok: true, start: "mismatch" };
    if (marker.state === "held") {
      const remaining = usesLeft(proven.record, kind, proven.allowance, now);
      return { ok: true, start: "held", claim: marker.claim ?? "", heldAt: marker.heldAt ?? marker.at, remaining };
    }
    // Still drawing, or the request drawing it is gone, after Google may have been paid: never drawn again.
    return { ok: true, start: now.getTime() - marker.at < drawingLimitMs ? "in_progress" : "gone" };
  }

  /**
   * Nothing was drawn (none left today, or Google failed): the use is given back, to the month it was taken in, and
   * the marker removed, so the same attempt may draw later. Only for the request that made the marker, while it's
   * still drawing.
   */
  async abandonStudio(attempt: string, claim: string, kind: AttemptKind = "studio"): Promise<boolean> {
    const { store } = this.attempts();
    const name = attemptName(kind, attempt);
    const marker = await store.marker(name);
    if (marker?.claim !== claim || marker.state !== "drawing") return false;
    const record = await this.store.get();
    await store.write({ record: record && returnUse(record, kind, marker.month), attempt: name, marker: null });
    return true;
  }

  /** Moves the attempt on, if it's still `claim`'s and in state `from`. "done" drops the digest. */
  async settleStudio(
    attempt: string,
    claim: string,
    from: "drawing" | "held",
    to: "held" | "done",
    kind: AttemptKind = "studio",
  ): Promise<boolean> {
    const { store } = this.attempts();
    const name = attemptName(kind, attempt);
    const marker = await store.marker(name);
    if (marker?.claim !== claim || marker.state !== from) return false;
    await store.write({ attempt: name, marker: settled(marker, to, this.now().getTime()) });
    return true;
  }

  /**
   * The check refused the try-on's picture. One write, so none of the three can happen without the others: the
   * attempt is "done" (asked again it hears "gone", and is never drawn again), the month's use is given back, and the
   * month's refusals count one more (`giveBackRefusal`: ten a month per install or key). Only for the request that
   * made the marker, while it's still drawing: a second settling of the same attempt gives nothing back.
   *
   * `remaining` is what the install or key has left after the write, whatever it did. `proof` says which allowance
   * that is counted against, as it did when the use was taken.
   */
  async refuseTryOn(
    attempt: string,
    claim: string,
    proof: Proof["kind"],
  ): Promise<{ settled: boolean; givenBack: boolean; remaining: number }> {
    const { store } = this.attempts();
    const name = attemptName("tryon", attempt);
    const marker = await store.marker(name);
    const record = await this.store.get();
    const allowance = (proof === "install" ? this.unattestedAllowance : this.allowance) ?? {};
    const left = (now: DeviceRecord | undefined) => (now ? usesLeft(now, "tryon", allowance, this.now()) : 0);
    if (marker?.claim !== claim || marker.state !== "drawing") {
      return { settled: false, givenBack: false, remaining: left(record) };
    }
    const refund = record ? giveBackRefusal(record, marker.month) : null;
    await store.write({
      ...(refund?.givenBack ? { record: refund.record } : {}),
      attempt: name,
      marker: settled(marker, "done", this.now().getTime()),
    });
    return { settled: true, givenBack: refund?.givenBack ?? false, remaining: left(refund?.record) };
  }

  /**
   * The phone has the drawing: the proof checked and its counter kept, no use taken, no cap asked. The attempt is
   * "done", and a request waiting for the receipt is told. Says whether the drawing was held, to delete it there.
   */
  async receiveStudio(
    proof: Proof,
    attempt: string,
    kind: AttemptKind = "studio",
  ): Promise<{ ok: true; wasHeld: boolean } | Refusal> {
    const proven = await this.prove(proof);
    if ("ok" in proven) return proven;
    await this.store.put(proven.record);
    const { store, receipts } = this.attempts();
    const name = attemptName(kind, attempt);
    const marker = await store.marker(name);
    if (marker && marker.state !== "done") {
      await store.write({ attempt: name, marker: settled(marker, "done", this.now().getTime()) });
    }
    receipts.receive(name);
    return { ok: true, wasHeld: marker?.state === "held" };
  }

  /**
   * Resolves to true when the phone's receipt arrives, or has already, and to false after `ms`. Not a serialized
   * step: the receipt must be able to come in while this waits.
   */
  async awaitReceipt(attempt: string, ms: number, kind: AttemptKind = "studio"): Promise<boolean> {
    const { store, receipts } = this.attempts();
    const name = attemptName(kind, attempt);
    // Waiting first, then looking: a receipt between the two is caught either way.
    const waiting = receipts.wait(name, ms);
    const marker = await store.marker(name);
    if (!marker || marker.state === "done") waiting.stop(true);
    return waiting.received;
  }

  /**
   * The device used the AI on `day`: written into its own record first, before the caller tells the daily totals, so
   * a failure in between loses that day's count of this phone and never counts it twice. "new" when it was never
   * seen; a phone that attests again is a new device, and every phone counts as new once after `seenDay` shipped.
   *
   * The day only moves forward. A request that started before midnight and finishes after a later one has marked
   * today asks for yesterday: going back would let the next request today count the phone a second time. Saying
   * nothing instead can lose yesterday's count of this phone in that rare order, and never doubles it.
   */
  async markSeen(day: string): Promise<"new" | "returning" | null> {
    const record = await this.store.get();
    if (!record || (record.seenDay !== undefined && day <= record.seenDay)) return null;
    await this.store.put({ ...record, seenDay: day });
    return record.seenDay ? "returning" : "new";
  }

  /** The alarm: removes markers older than their lifetime, and sets the alarm again for the next one due. */
  async sweep(): Promise<void> {
    const { store } = this.attempts();
    const now = this.now().getTime();
    const markers = await store.markers();
    const due = markers.filter(([, marker]) => marker.at + markerLifetimeMs <= now).map(([attempt]) => attempt);
    if (due.length > 0) await store.remove(due);
    const next = markers
      .filter(([, marker]) => marker.at + markerLifetimeMs > now)
      .reduce<number | null>((soonest, [, marker]) => Math.min(soonest ?? Infinity, marker.at + markerLifetimeMs), null);
    if (next !== null) await store.armAlarm(next);
  }

  /** The device's record with the proof's counter accepted, and its allowance; or why the proof is refused. */
  private async prove(proof: Proof): Promise<{ record: DeviceRecord; allowance: Allowance } | Refusal> {
    if (proof.kind === "install") {
      if (!this.unattestedAllowance) return denied(401, "attestation_required", "This app install isn't verified.");
      return { record: (await this.store.get()) ?? newDevice(this.now()), allowance: this.unattestedAllowance };
    }
    const record = await this.store.get();
    if (!record?.key) return denied(401, "attestation_failed", "This key isn't registered. Attest again.");
    let counter: number | null = null;
    for (const appId of proof.appIds) {
      try {
        counter = await verifyAssertion({
          assertion: Uint8Array.from(atob(proof.assertion), (character) => character.charCodeAt(0)),
          clientData: proof.clientData,
          publicKey: record.key.publicKey,
          appId,
        });
        break;
      } catch (cause) {
        if (!(cause instanceof AttestError) && !(cause instanceof DOMException)) throw cause;
      }
    }
    if (counter === null) return denied(401, "attestation_failed", "The request's signature didn't check out.");
    const accepted = acceptCounter(record, counter);
    // Not the device's fault: sign the request again rather than attest again.
    if (!accepted) return denied(409, "assertion_replayed", "This request was already used. Sign it again.");
    return { record: accepted, allowance: this.allowance };
  }

  private attempts(): AttemptState {
    if (!this.attemptState) throw new Error("This ledger keeps no attempts.");
    return this.attemptState;
  }

  private async take(record: DeviceRecord, feature: Feature, allowance: Allowance): Promise<DeviceVerdict> {
    const taken = takeUse(record, feature, allowance, this.now());
    if (!taken) {
      await this.store.put(record);
      return denied(429, "allowance_exceeded", "This month's AI allowance is used up. It resets on the 1st.");
    }
    await this.store.put(taken.record);
    return { ok: true, remaining: taken.remaining, month: taken.record.month };
  }
}

function settled(marker: AttemptMarker, to: "held" | "done", now: number): AttemptMarker {
  if (to === "held") return { ...marker, state: "held", heldAt: now };
  return { state: "done", at: marker.at, ...(marker.claim ? { claim: marker.claim } : {}) };
}

function denied(status: number, type: string, message: string): Refusal {
  return { ok: false, status, type, message };
}
