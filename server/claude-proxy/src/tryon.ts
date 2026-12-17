// Try-on: the app sends a photo of the person and a photo of each piece of an outfit, with how each is worn; the proxy
// asks Google's image model to draw the person wearing them. The prompt is fixed here and takes no text from the
// request at all: the app chooses only the images and each piece's role from a fixed list.
import { isAttempt } from "./attempt";
import { jpegBase64, postToGoogle, readGoogleReply, type GoogleReply, type GoogleSettings } from "./studio";
import { isObject } from "./validate";

/** Largest try-on request body accepted, in bytes: the person at 1536 pixels and up to ten pieces at 768. */
export const maxTryOnBytes = 4_000_000;
/**
 * The person's photo is this tall, in pixels: under 1,000 the face is too small to keep, and the app never sends
 * more than 1,536. The byte limit alone doesn't hold this: a JPEG can be small in bytes and huge in pixels, and both
 * Google and Claude charge by the pixel.
 */
const personHeight = { least: 1_000, most: 1_536 };
/** A piece's longer side, in pixels, at most. The app sends 768. */
const pieceSide = 1_024;
/** Six clothes and four extras is the most an outfit holds. */
const maxPieces = 10;

/**
 * How a piece is worn, in the words the prompt gets. The app says how two tops and the layers sit by these, so the
 * layering never depends on the order it lists the pieces in (its outfit screen puts the outer of two tops first).
 */
const roleWords = {
  underTop: "a top worn under the other top",
  top: "the top",
  onePiece: "a dress or jumpsuit",
  layer: "a layer worn over the top",
  outerLayer: "the outer layer, worn open over everything else",
  bottom: "the trousers, shorts or skirt",
  shoes: "the shoes",
  bag: "the bag",
  hat: "the hat",
  scarf: "the scarf",
  belt: "the belt",
  watch: "the watch",
  jewelry: "a piece of jewelry",
  accessory: "an accessory",
} as const;
export type TryOnRole = keyof typeof roleWords;
export const tryOnRoles = Object.keys(roleWords) as TryOnRole[];
/** Checked against this, not with `in` on the object above: `in` also finds "constructor" and "toString". */
const roleNames: ReadonlySet<string> = new Set(tryOnRoles);

/** The roles a fit can be given with: the clothes. Shoes and the extras have none. */
const fittedRoles: ReadonlySet<TryOnRole> = new Set<TryOnRole>(["underTop", "top", "onePiece", "layer", "outerLayer", "bottom"]);

/**
 * How a piece of clothing is cut, in the words its line gets. Without a fit the drawing copies the shape in the
 * piece's photo, so an oversized piece photographed flat would be drawn as any other. A bottom's oversized says
 * nothing of shoulders or legs: it may be trousers, shorts or a skirt.
 */
const fitWords = {
  slim: "a slim fit, cut close to the body",
  regular: "a regular fit, neither tight nor loose",
  relaxed: "a relaxed fit, cut a little loose and easy",
  oversized: "an oversized fit: cut loose and roomy, with dropped shoulders, wider and longer than a regular fit",
} as const;
const oversizedBottom = "an oversized fit: cut loose and roomy, wider than a regular fit";
export type TryOnFit = keyof typeof fitWords;
const fitNames: ReadonlySet<string> = new Set(Object.keys(fitWords));

/**
 * The shapes the picture is asked for in: Google's portrait ratios. 2:3 is left out: nothing in the repo confirms the
 * Interactions API takes it.
 */
const ratios = { "3:4": 3 / 4, "9:16": 9 / 16 } as const;
export type TryOnRatio = keyof typeof ratios;

export interface TryOnPiece {
  /** Base64 JPEG. */
  image: string;
  role: TryOnRole;
  /** Only on clothes, and only when the app sent one. */
  fit?: TryOnFit;
}

export interface TryOnRequest {
  /** Base64 JPEG: the person, upright and portrait. */
  person: string;
  pieces: TryOnPiece[];
  /** The ratio nearest the person's photo, so the picture is framed as the photo is. */
  ratio: TryOnRatio;
}

export type TryOnValidation = { ok: true; request: TryOnRequest; attempt: string } | { ok: false; reason: string };

const allowedKeys = new Set(["person", "pieces", "attempt", "check"]);

/**
 * `check` must be true: a try-on is never shown unchecked, so an app that asks for one without the check is refused
 * rather than given what it didn't ask for. No names: a piece's name is text the owner types.
 */
export function validateTryOn(body: unknown): TryOnValidation {
  if (!isObject(body)) return fail("body must be a JSON object");
  const extra = Object.keys(body).filter((key) => !allowedKeys.has(key));
  if (extra.length > 0) return fail(`unsupported fields: ${extra.sort().join(", ")}`);
  const { person, pieces, attempt, check } = body;
  if (typeof person !== "string" || !jpegBase64.test(person)) return fail("person must be a base64 JPEG");
  const size = jpegSize(person);
  if (!size || size.width >= size.height) return fail("person must be a portrait photo");
  if (size.height < personHeight.least || size.height > personHeight.most) {
    return fail(`person must be ${personHeight.least} to ${personHeight.most} pixels tall`);
  }
  if (!Array.isArray(pieces) || pieces.length < 1 || pieces.length > maxPieces) return fail(`1 to ${maxPieces} pieces`);
  const worn: TryOnPiece[] = [];
  for (const piece of pieces as unknown[]) {
    if (!isObject(piece) || !hasPieceFields(Object.keys(piece))) return fail("a piece is an image, a role and maybe a fit");
    const { image, role } = piece;
    if (typeof image !== "string" || !jpegBase64.test(image)) return fail("a piece's image must be a base64 JPEG");
    const pieceSize = jpegSize(image);
    if (!pieceSize) return fail("a piece's size can't be read");
    if (Math.max(pieceSize.width, pieceSize.height) > pieceSide) {
      return fail(`a piece must be at most ${pieceSide} pixels a side`);
    }
    if (typeof role !== "string" || !roleNames.has(role)) return fail("unknown role");
    if (!("fit" in piece)) {
      worn.push({ image, role: role as TryOnRole });
      continue;
    }
    const { fit } = piece;
    if (typeof fit !== "string" || !fitNames.has(fit)) return fail("unknown fit");
    if (!fittedRoles.has(role as TryOnRole)) return fail("a fit is only for clothes");
    worn.push({ image, role: role as TryOnRole, fit: fit as TryOnFit });
  }
  if (!isAttempt(attempt)) return fail("attempt must be a UUID");
  if (check !== true) return fail("check must be true");
  return { ok: true, attempt, request: { person, pieces: worn, ratio: nearestRatio(size) } };
}

/** Exactly image and role, or image, role and fit: by name, so another field in a fit's place is refused. */
function hasPieceFields(keys: string[]): boolean {
  const sorted = [...keys].sort().join(",");
  return sorted === "image,role" || sorted === "fit,image,role";
}

function fail(reason: string): TryOnValidation {
  return { ok: false, reason };
}

/**
 * How far into the base64 the frame header is looked for: 192 KB of the file. The app's photo is drawn fresh, with a
 * short header; a file whose size isn't found by then isn't one of its photos.
 */
const sizeSearchChars = 262_144;

/**
 * A JPEG's width and height from its frame header (SOF), or null when the header isn't found. Only the segments
 * before the picture's data are walked: the picture itself is never decoded, which a Worker can't afford.
 */
export function jpegSize(base64: string): { width: number; height: number } | null {
  let bytes: Uint8Array;
  try {
    // Whole groups of four characters, so a cut-off start still decodes.
    const start = base64.slice(0, Math.min(sizeSearchChars, base64.length - (base64.length % 4)));
    bytes = Uint8Array.from(atob(start), (character) => character.charCodeAt(0));
  } catch {
    return null;
  }
  if (bytes[0] !== 0xff || bytes[1] !== 0xd8) return null;
  let at = 2;
  while (at + 4 <= bytes.length) {
    if (bytes[at] !== 0xff) return null;
    const marker = bytes[at + 1];
    // The scan or the end before any frame header: there is none to find.
    if (marker === 0xda || marker === 0xd9) return null;
    const length = (bytes[at + 2] << 8) | bytes[at + 3];
    if (length < 2) return null;
    if (isFrameHeader(marker)) {
      // After the length: one byte of precision, then the height and the width, two bytes each.
      if (at + 9 > bytes.length) return null;
      const height = (bytes[at + 5] << 8) | bytes[at + 6];
      const width = (bytes[at + 7] << 8) | bytes[at + 8];
      return width > 0 && height > 0 ? { width, height } : null;
    }
    at += 2 + length;
  }
  return null;
}

/** SOF0 to SOF15, but the three markers in that range that are tables, not frame headers (DHT, JPG, DAC). */
function isFrameHeader(marker: number): boolean {
  return marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc;
}

function nearestRatio(size: { width: number; height: number }): TryOnRatio {
  const shape = size.width / size.height;
  const names = Object.keys(ratios) as TryOnRatio[];
  return names.reduce((nearest, name) =>
    Math.abs(ratios[name] - shape) < Math.abs(ratios[nearest] - shape) ? name : nearest,
  );
}

/**
 * One line per piece: "Image 3 is the top, worn over the other top." `first` is the number of the first piece's
 * image (the try-on prompt has the person before the pieces; the check's has the person and the picture). A top says
 * it goes over the other only when there is an under top, whichever was listed first.
 */
export function pieceLines(roles: TryOnRole[], first: number, fits: (TryOnFit | undefined)[] = []): string[] {
  const hasUnderTop = roles.includes("underTop");
  return roles.map((role, index) => {
    const words = role === "top" && hasUnderTop ? "the top, worn over the other top" : roleWords[role];
    const fit = fits[index];
    const cut = fit === undefined ? "" : `, in ${fit === "oversized" && role === "bottom" ? oversizedBottom : fitWords[fit]}`;
    return `Image ${first + index} is ${words}${cut}.`;
  });
}

/**
 * The one prompt every try-on is drawn from, made of the pieces' roles and fits alone. It is the prompt of the test Nano
 * Banana 3 was chosen by, but for the background: that one asked to widen the view when the feet were cut off, and
 * the model then redrew the whole background. This one asks to keep the framing, and doesn't ask for "head to shoes",
 * which pulls the same way on a photo that cuts off the feet.
 */
export function tryOnPrompt(roles: TryOnRole[], fits: (TryOnFit | undefined)[] = []): string {
  const hasWatch = roles.includes("watch");
  const hasJewelry = roles.includes("jewelry");
  const theirOwn =
    hasWatch && hasJewelry
      ? "The outfit's watch and jewelry replace any they wear in image 1."
      : hasWatch
        ? "The outfit's watch replaces any watch they wear in image 1. Keep any jewelry they wear there."
        : hasJewelry
          ? "The outfit's jewelry replaces any jewelry they wear in image 1. Keep any watch they wear there."
          : "Keep the watch and any jewelry they wear in image 1.";
  const bag = roles.includes("bag")
    ? "The outfit's bag replaces any bag or strap they carry or wear in image 1."
    : "Remove any bag or strap they carry or wear in image 1.";
  return [
    "Image 1 is a photo of a person.",
    ...pieceLines(roles, 2, fits),
    "Make a photo of the person in image 1 wearing these pieces, and change nothing else about the photo.",
    "Keep their face exactly as in image 1: the same expression, a closed-mouth smile with no teeth showing if " +
      "that is how they smile there, the same eyes, hair, beard, skin tone, body shape and proportions. Keep their pose.",
    theirOwn,
    bag,
    // A piece with a fit is drawn to that fit, not to the shape it has lying flat in its photo.
    fits.some((fit) => fit !== undefined)
      ? "Keep every piece's color, pattern, print, logo and details exactly as in its image. A piece with a fit is " +
        "cut to that fit; every other piece keeps the shape in its image."
      : "Keep every piece exactly as in its image: color, pattern, print, logo and shape.",
    "Add no clothing that isn't listed.",
    "Keep the background, the light and the framing exactly as in image 1. Don't widen, crop, move or redraw any " +
      "part of the background. If the feet are outside image 1, draw the shoes only as far as the picture goes.",
  ].join("\n");
}

/**
 * The Interactions API request: the prompt, the person and each piece in, one JPEG at 1K out in the photo's shape,
 * nothing kept by Google.
 */
export function tryOnGoogleRequest(request: TryOnRequest, model: string): Record<string, unknown> {
  const images = [request.person, ...request.pieces.map((piece) => piece.image)];
  return {
    model,
    input: [
      {
        type: "text",
        text: tryOnPrompt(
          request.pieces.map((piece) => piece.role),
          request.pieces.map((piece) => piece.fit),
        ),
      },
      ...images.map((data) => ({ type: "image", mime_type: "image/jpeg", data })),
    ],
    response_format: { type: "image", mime_type: "image/jpeg", aspect_ratio: request.ratio, image_size: "1K" },
    store: false,
  };
}

/**
 * Google's answer to a try-on: as a studio photo's, with the tokens it counted for the usage report's cost. This
 * model thinks before it draws and bills that apart from the input, and bills both when it answers with no picture.
 */
export type TryOnReply =
  | (Extract<GoogleReply, { ok: true }> & GoogleTokens)
  | ({ ok: false; failure: "no_image" } & GoogleTokens)
  | { ok: false; failure: "http"; status: number };

interface GoogleTokens {
  inputTokens: number;
  thoughtTokens: number;
}

/**
 * Asks Google for the try-on: the picture, or why Google answered without one. Rejects when Google can't be reached
 * or takes longer than `timeoutMs`. Logs nothing: the photo is of the user.
 */
export async function callTryOn(request: TryOnRequest, settings: GoogleSettings): Promise<TryOnReply> {
  const answer = await postToGoogle(tryOnGoogleRequest(request, settings.model), settings);
  if (!answer.ok) return answer;
  const usage = isObject(answer.reply) && isObject(answer.reply.usage) ? answer.reply.usage : {};
  const tokens = {
    inputTokens: tokenCount(usage.total_input_tokens),
    thoughtTokens: tokenCount(usage.total_thought_tokens),
  };
  const image = readGoogleReply(answer.reply);
  return image ? { ok: true, image, ...tokens } : { ok: false, failure: "no_image", ...tokens };
}

/** A count from the reply's `usage`, or 0 when Google didn't give one. */
function tokenCount(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) && value > 0 ? value : 0;
}
