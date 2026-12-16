// Studio photos: the app sends the photo of one piece (cut out, or cropped around it) and what the piece is; the
// proxy asks Google's image model to draw it again as a shop's product photo. The prompt is fixed here, so a genuine
// install can't use the key as a general image endpoint: the app chooses only the background and names the piece.
import { isAttempt } from "./attempt";

/** Google's Nano Banana 2.1 (Gemini image model), through the Interactions API. */
export const googleEndpoint = "https://generativelanguage.googleapis.com/v1beta/interactions";
/** The response schema with `steps`, the default since May 2026; sent so a change of default can't surprise us. */
export const googleApiRevision = "2026-05-20";

/**
 * The app picks the background by how light the piece is, so it can cut the piece out again; it refuses a drawing on
 * any other background. The gray is for a white or cream piece, whose highlights would vanish into white.
 */
const backgrounds = {
  white: "pure white (#FFFFFF)",
  lightGray: "plain mid gray (#808080), clearly gray and not white, off-white or light gray",
} as const;
export type StudioBackground = keyof typeof backgrounds;

/** The app's item categories (`ItemCategory` raw values). */
const clothing = ["outerwear", "midLayer", "top", "onePiece", "bottom"] as const;
const others = ["shoes", "bag", "hat", "scarf", "belt", "watch", "jewelry", "accessory"] as const;
export type Category = (typeof clothing)[number] | (typeof others)[number];
const categoryWords: Record<Category, string> = {
  outerwear: "jacket or coat",
  midLayer: "layer worn over a top",
  top: "top",
  onePiece: "dress or jumpsuit",
  bottom: "trousers, shorts or skirt",
  shoes: "pair of shoes",
  bag: "bag",
  hat: "hat",
  scarf: "scarf",
  belt: "belt",
  watch: "watch",
  jewelry: "piece of jewelry",
  accessory: "accessory",
};

/** What the piece is, in words, for a prompt: "jacket or coat", or "piece of clothing" when tagging didn't say. */
export function describeCategory(category?: Category): string {
  return category ? categoryWords[category] : "piece of clothing";
}

/**
 * The app's necklines (`Neckline` raw values), each as the fixed sentence the prompt gets. Unknown and none add
 * nothing. Never free text from the app: it sends one of these words or nothing.
 */
const necklineSentences = {
  crew: "Its neckline is a round crew neck, close to the base of the neck: keep it exactly.",
  scoop: "Its neckline is a low, rounded scoop neck: keep it exactly.",
  boat: "Its neckline is a wide boat neck, running across toward the shoulders: keep it exactly.",
  vee: "Its neckline is a V-neck: keep it exactly.",
  square: "Its neckline is a square neck: keep it exactly.",
  mock: "Its neckline is a short mock neck, a low stand-up collar: keep it exactly.",
  turtleneck: "Its neckline is a turtleneck, a tall collar folded over: keep it exactly.",
  shirtCollar: "It has a shirt collar: keep it exactly.",
  lapel: "It has a collar folded back into lapels: keep it exactly.",
  hood: "It has a hood: keep it exactly.",
  cowl: "Its neckline is a draped cowl neck: keep it exactly.",
  offShoulder: "Its neckline is off the shoulder: keep it exactly.",
  halter: "Its neckline is a halter neck: keep it exactly.",
  strapless: "It is strapless: keep it exactly.",
  none: null,
  unknown: null,
} as const satisfies Record<string, string | null>;
export type Neckline = keyof typeof necklineSentences;

export interface StudioRequest {
  /** Base64 JPEG. */
  image: string;
  background: StudioBackground;
  category?: Category;
  /** What the owner calls it ("Cream shearling aviator jacket"), from tagging. */
  name?: string;
  /** Tagging's reading of the neckline. */
  neckline?: Neckline;
}

/** A name from tagging: words and light punctuation, one short line. Nothing that reads like an instruction block. */
const namePattern = /^[\p{L}\p{N} .,'&()/-]{1,60}$/u;
/** Base64 of a JPEG: its first bytes, FF D8 FF, encode as "/9j/". */
export const jpegBase64 = /^\/9j\/[A-Za-z0-9+/]*={0,2}$/;
/** Base64 of a PNG: its first bytes, 89 50 4E 47 0D 0A 1A 0A, encode as "iVBORw0KGgo". */
const pngBase64 = /^iVBORw0KGgo[A-Za-z0-9+/]*={0,2}$/;
const allowedKeys = new Set(["image", "background", "category", "name", "neckline", "check", "attempt"]);
/** A judge-only request (staging): the upload and an earlier drawing of it, judged again without drawing anything. */
const judgeOnlyKeys = new Set(["judgeOnly", "image", "drawing", "category"]);
/** Checked against these, not with `in` on the objects above: `in` also finds "constructor" and "toString". */
const backgroundNames: ReadonlySet<string> = new Set(Object.keys(backgrounds));
const categoryNames: ReadonlySet<string> = new Set(Object.keys(categoryWords));
const necklineNames: ReadonlySet<string> = new Set(Object.keys(necklineSentences));

/**
 * `check`: the app asks the proxy to judge the drawing (see judge.ts). Apps from before it don't send it and get the
 * drawing alone, as before. `attempt`: the app's UUID for this try, so a drawing it didn't receive can be asked for
 * again (see attempt.ts); none from apps before it.
 */
export type StudioValidation =
  | { ok: true; request: StudioRequest; check: boolean; attempt?: string }
  | { ok: false; reason: string };

export interface JudgeOnlyRequest {
  /** Base64 JPEG: what the app sent to be drawn. */
  image: string;
  /** Base64 JPEG or PNG: an earlier drawing of it. Google answers in either. */
  drawing: { data: string; mimeType: "image/jpeg" | "image/png" };
  category?: Category;
}

export type JudgeOnlyValidation = { ok: true; request: JudgeOnlyRequest } | { ok: false; reason: string };

/** Whether the body asks only for a judgment. Judged by its key alone; `validateJudgeOnly` checks the rest. */
export function isJudgeOnly(body: unknown): boolean {
  return typeof body === "object" && body !== null && !Array.isArray(body) && "judgeOnly" in body;
}

export function validateJudgeOnly(body: unknown, maxImageChars: number): JudgeOnlyValidation {
  const fields = body as Record<string, unknown>;
  const extra = Object.keys(fields).filter((key) => !judgeOnlyKeys.has(key));
  if (extra.length > 0) return { ok: false, reason: `unsupported fields: ${extra.sort().join(", ")}` };
  const { judgeOnly, image, drawing, category } = fields;
  if (judgeOnly !== true) return { ok: false, reason: "judgeOnly must be true" };
  if (typeof image !== "string" || image.length > maxImageChars || !jpegBase64.test(image)) {
    return { ok: false, reason: "image must be a base64 JPEG" };
  }
  if (typeof drawing !== "string" || drawing.length > maxImageChars) {
    return { ok: false, reason: "drawing must be a base64 JPEG or PNG" };
  }
  const mimeType = jpegBase64.test(drawing) ? "image/jpeg" : pngBase64.test(drawing) ? "image/png" : null;
  if (!mimeType) return { ok: false, reason: "drawing must be a base64 JPEG or PNG" };
  if (category !== undefined && (typeof category !== "string" || !categoryNames.has(category))) {
    return { ok: false, reason: "unknown category" };
  }
  return {
    ok: true,
    request: { image, drawing: { data: drawing, mimeType }, category: category as Category | undefined },
  };
}

export function validateStudio(body: unknown, maxImageChars: number): StudioValidation {
  if (typeof body !== "object" || body === null || Array.isArray(body)) return fail("body must be a JSON object");
  const fields = body as Record<string, unknown>;
  const extra = Object.keys(fields).filter((key) => !allowedKeys.has(key));
  if (extra.length > 0) return fail(`unsupported fields: ${extra.sort().join(", ")}`);
  const { image, background, category, name, neckline, check, attempt } = fields;
  if (typeof image !== "string" || image.length > maxImageChars || !jpegBase64.test(image)) {
    return fail("image must be a base64 JPEG");
  }
  if (typeof background !== "string" || !backgroundNames.has(background)) return fail("background not allowed");
  if (category !== undefined && (typeof category !== "string" || !categoryNames.has(category))) {
    return fail("unknown category");
  }
  if (name !== undefined && (typeof name !== "string" || !namePattern.test(name))) return fail("name not allowed");
  if (neckline !== undefined && (typeof neckline !== "string" || !necklineNames.has(neckline))) {
    return fail("unknown neckline");
  }
  if (check !== undefined && typeof check !== "boolean") return fail("check must be true or false");
  if (attempt !== undefined && !isAttempt(attempt)) return fail("attempt must be a UUID");
  return {
    ok: true,
    check: check === true,
    ...(attempt === undefined ? {} : { attempt }),
    request: {
      image,
      background: background as StudioBackground,
      category: category as Category | undefined,
      name: name as string | undefined,
      neckline: neckline as Neckline | undefined,
    },
  };
}

function fail(reason: string): StudioValidation {
  return { ok: false, reason };
}

/**
 * The one prompt every studio photo is drawn from. Tagging's name helps the colors through a lamp's cast ("Khaki
 * chinos" came out khaki, and ochre without it); tagging keeps necklines out of the name unless it can see them.
 */
export function studioPrompt(request: StudioRequest): string {
  const kind = describeCategory(request.category);
  const piece = request.name ? `the ${request.name.toLowerCase()} (a ${kind})` : `the ${kind}`;
  const isClothing = !request.category || (clothing as readonly string[]).includes(request.category);
  const pose = isClothing
    ? "Front view, laid out flat and complete, as on a shop's product page: sleeves out, collar and hem in view, " +
      "smooth, with no folds, creases or wrinkles. If it is crumpled or folded in the photo, unfold it."
    : "A clean product view, upright and whole, as on a shop's product page.";
  const shape = isClothing
    ? [
        "Keep the visible neckline's width, depth and band height. Keep the collar, closure, cuffs, hem and length " +
          "exactly as in the photo. When unfolding it, use the construction you can see, and don't invent a " +
          "different style for a part that is folded or hidden.",
        "Keep the neckline's opening exactly as in the photo: how wide it is compared with the shoulders, how deep " +
          "it is at the front, and any band around it.",
        request.neckline ? necklineSentences[request.neckline] : null,
      ]
    : [];
  return [
    `Make a studio product photo of ${piece} in this photo. Ignore everything else in it: people, hands, ` +
      "bedding, floors, furniture and any other clothes.",
    pose,
    ...shape.filter((line): line is string => line !== null),
    `Background: ${backgrounds[request.background]}, flat and even, filling the whole image, with no shadow, ` +
      "gradient or texture. Soft, even, neutral light.",
    "No hanger, mannequin, person, hands, labels, price tags, props, or text outside the item. Keep any lettering " +
      "printed on the item itself (a wordmark or a slogan) exactly as it is.",
    "Keep the piece exactly as it is: the same color and shade, pattern and stripe widths, logos, prints, buttons, " +
      "zips, pockets, stitching, fabric and proportions. Don't add or remove any detail. Center it with a little " +
      "space around it.",
  ].join("\n");
}

/** The Interactions API request: the photo and the prompt in, one square JPEG at 1K out, nothing kept by Google. */
export function googleRequest(request: StudioRequest, model: string): Record<string, unknown> {
  return {
    model,
    input: [
      { type: "text", text: studioPrompt(request) },
      { type: "image", mime_type: "image/jpeg", data: request.image },
    ],
    response_format: { type: "image", mime_type: "image/jpeg", aspect_ratio: "1:1", image_size: "1K" },
    store: false,
  };
}

/** The last image the model drew, or null when the reply has none (it may answer in text instead, or decline). */
export function readGoogleReply(reply: unknown): { data: string; mimeType: string } | null {
  const steps = (reply as { steps?: unknown })?.steps;
  if (!Array.isArray(steps)) return null;
  let image: { data: string; mimeType: string } | null = null;
  for (const step of steps) {
    if (step?.type !== "model_output" || !Array.isArray(step.content)) continue;
    for (const block of step.content) {
      if (block?.type === "image" && typeof block.data === "string" && block.data.length > 0) {
        image = { data: block.data, mimeType: typeof block.mime_type === "string" ? block.mime_type : "image/jpeg" };
      }
    }
  }
  return image;
}

export interface GoogleSettings {
  apiKey: string;
  model: string;
  timeoutMs: number;
  fetch: typeof fetch;
}

/** Google's parsed reply to an Interactions API request, or the error status it answered with. */
export type GoogleAnswer = { ok: true; reply: unknown } | { ok: false; failure: "http"; status: number };

/** Google's answer: the drawing, or why there is none (its error status, or a reply without an image). */
export type GoogleReply =
  | { ok: true; image: { data: string; mimeType: string } }
  | { ok: false; failure: "http"; status: number }
  | { ok: false; failure: "no_image" };

/**
 * Asks Google for the studio photo: the image, or why Google answered without one. Rejects when Google can't be
 * reached or takes longer than `timeoutMs`. Logs nothing: the handler's record says how it went, and the photo and
 * Google's reply are the user's clothes.
 */
export async function callGoogle(request: StudioRequest, settings: GoogleSettings): Promise<GoogleReply> {
  const answer = await postToGoogle(googleRequest(request, settings.model), settings);
  if (!answer.ok) return answer;
  const image = readGoogleReply(answer.reply);
  return image ? { ok: true, image } : { ok: false, failure: "no_image" };
}

/**
 * One Interactions API request, for a studio photo or a try-on: `body` as built for the model. Rejects when Google
 * can't be reached or takes longer than `timeoutMs`, and logs nothing, whoever calls it.
 */
export async function postToGoogle(
  body: Record<string, unknown>,
  settings: Omit<GoogleSettings, "model">,
): Promise<GoogleAnswer> {
  const response = await settings.fetch(googleEndpoint, {
    method: "POST",
    headers: { "content-type": "application/json", "x-goog-api-key": settings.apiKey, "api-revision": googleApiRevision },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(settings.timeoutMs),
  });
  if (!response.ok) {
    // Best effort: a body whose stream already failed can't be cancelled, and the status is what matters.
    await response.body?.cancel().catch(() => {});
    return { ok: false, failure: "http", status: response.status };
  }
  return { ok: true, reply: await response.json() };
}
