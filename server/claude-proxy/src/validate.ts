// Checks a Messages API request from the app before it's forwarded with FitMe's key. The app builds the prompts; the
// proxy only lets through the shapes the app actually sends, so a genuine install can't use the key as a general
// Claude endpoint beyond its allowance.

/** What goes to Claude through `/v1/messages`. */
export const claudeFeatures = ["tag", "stylist", "bag", "chat"] as const;
export type ClaudeFeature = (typeof claudeFeatures)[number];
/**
 * Everything a device has an allowance for: Claude's features, studio photos through `/v1/studio`, and try-ons
 * through `/v1/tryon`.
 */
export type Feature = ClaudeFeature | "studio" | "tryon";

export function isClaudeFeature(value: string | null): value is ClaudeFeature {
  return claudeFeatures.includes(value as ClaudeFeature);
}

/** The most a request for one feature may ask for. */
interface FeatureLimits {
  /** An odd number: the user's message, after earlier exchanges of user and assistant turns. */
  messages: number;
  /** In the whole request, and only in its last message. */
  images: number;
  maxTokens: number;
  systemChars: number;
  /** All messages' text together. */
  textChars: number;
  /** Base64 characters of one JPEG. */
  imageChars: number;
  efforts: ReadonlySet<string>;
  /**
   * Every message and block carries only the fields the app sends, none is empty, and a photo's data is base64 that
   * starts like a JPEG. Chat only: what the other features already accept stays as it was.
   */
  strictContent: boolean;
}

/** Tagging, the stylist's picks and the bag check: one message, and a photo only to tag (about 3 MB of image). */
const singleTurn: Omit<FeatureLimits, "images"> = {
  messages: 1,
  maxTokens: 16_000,
  systemChars: 12_000,
  textChars: 30_000,
  imageChars: 4_000_000,
  efforts: new Set(["low", "medium", "high"]),
  strictContent: false,
};

export const limits: Record<ClaudeFeature, FeatureLimits> = {
  tag: { ...singleTurn, images: 1 },
  stylist: { ...singleTurn, images: 0 },
  bag: { ...singleTurn, images: 0 },
  // The stylist chat: up to 10 earlier exchanges and the new message, the closet in the system prompt, and up to
  // four photos with the new message (the same outfit from several sides, or outfits to compare), each 1024 pixels
  // on its long edge, about 750 KB. Four at that size, the closet and the text still fit under `maxBodyBytes`.
  chat: {
    messages: 21,
    images: 4,
    maxTokens: 4_000,
    systemChars: 40_000,
    textChars: 40_000,
    imageChars: 1_000_000,
    efforts: new Set(["low", "medium"]),
    strictContent: true,
  },
};

const allowedKeys = new Set(["model", "max_tokens", "system", "messages", "output_config", "fallbacks"]);

export type ValidationResult = { ok: true; body: Record<string, unknown> } | { ok: false; reason: string };

export function validateRequest(body: unknown, feature: ClaudeFeature, allowedModels: string[]): ValidationResult {
  const limit = limits[feature];
  if (!isObject(body)) return fail("body must be a JSON object");
  const extra = Object.keys(body).filter((key) => !allowedKeys.has(key));
  if (extra.length > 0) return fail(`unsupported fields: ${extra.sort().join(", ")}`);

  if (typeof body.model !== "string" || !allowedModels.includes(body.model)) return fail("model not allowed");
  const maxTokens = body.max_tokens;
  if (!Number.isInteger(maxTokens) || (maxTokens as number) < 1 || (maxTokens as number) > limit.maxTokens) {
    return fail("max_tokens out of range");
  }
  if (typeof body.system !== "string" || body.system.length > limit.systemChars) return fail("system too long");
  if (body.fallbacks !== undefined && body.fallbacks !== "default") return fail("fallbacks must be \"default\"");

  const output = body.output_config;
  if (!isObject(output) || !limit.efforts.has(output.effort as string)) return fail("output_config.effort not allowed");
  const format = output.format;
  if (!isObject(format) || format.type !== "json_schema" || !isObject(format.schema)) {
    return fail("output_config.format must be a JSON schema");
  }

  const messages = body.messages;
  if (!Array.isArray(messages) || messages.length % 2 === 0 || messages.length > limit.messages) {
    return fail(limit.messages === 1 ? "exactly one message" : `an odd number of messages, at most ${limit.messages}`);
  }

  let images = 0;
  let textChars = 0;
  for (const [index, message] of messages.entries()) {
    // Even positions are the user's, so the first and the last message are too.
    const role = index % 2 === 0 ? "user" : "assistant";
    if (!isObject(message) || message.role !== role || !Array.isArray(message.content)) {
      return fail("messages must alternate, from the user first and last");
    }
    if (limit.strictContent && (!hasExactly(message, ["role", "content"]) || message.content.length === 0)) {
      return fail("a message is a role and some content");
    }
    const isLast = index === messages.length - 1;
    for (const block of message.content) {
      if (!isObject(block)) return fail("content blocks must be objects");
      if (limit.strictContent && !isStrictBlock(block)) return fail("a text block is non-blank text; an image, a JPEG");
      if (block.type === "text" && typeof block.text === "string") {
        textChars += block.text.length;
      } else if (block.type === "image" && role === "user" && isJPEG(block.source, limit.imageChars)) {
        if (!isLast) return fail("a photo only in the last message");
        images += 1;
      } else {
        return fail(role === "user" ? "content must be text or a base64 JPEG" : "the assistant's turns must be text");
      }
    }
  }
  if (images > limit.images) return fail(`too many images for ${feature}`);
  if (textChars > limit.textChars) return fail("text too long");

  return { ok: true, body };
}

function isJPEG(source: unknown, maxChars: number): boolean {
  return (
    isObject(source) &&
    source.type === "base64" &&
    source.media_type === "image/jpeg" &&
    typeof source.data === "string" &&
    source.data.length <= maxChars
  );
}

/** Base64 of a JPEG: its first bytes, FF D8 FF, encode as "/9j/". The data isn't decoded. */
const jpegBase64 = /^\/9j\/[A-Za-z0-9+/]*={0,2}$/;

function isStrictBlock(block: Record<string, unknown>): boolean {
  if (block.type === "text") {
    return hasExactly(block, ["type", "text"]) && typeof block.text === "string" && block.text.trim() !== "";
  }
  const source = block.source;
  return (
    hasExactly(block, ["type", "source"]) &&
    isObject(source) &&
    hasExactly(source, ["type", "media_type", "data"]) &&
    typeof source.data === "string" &&
    jpegBase64.test(source.data)
  );
}

function hasExactly(value: Record<string, unknown>, keys: string[]): boolean {
  const own = Object.keys(value);
  return own.length === keys.length && keys.every((key) => own.includes(key));
}

export function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function fail(reason: string): ValidationResult {
  return { ok: false, reason };
}
