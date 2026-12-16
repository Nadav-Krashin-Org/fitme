// What the try-on tests share: JPEG headers built by hand (no photo of anyone is in the repo), and a request as the
// app sends it.

/**
 * The start of a real baseline JPEG of `width` by `height`, in base64: SOI, a JFIF segment, `padding` bytes of comment
 * (standing in for whatever an encoder puts first), the frame header, and the start of a scan. Enough for anything
 * that reads the size; not a picture.
 */
export function jpeg(width: number, height: number, padding = 0): string {
  const bytes = [
    0xff, 0xd8,
    // APP0: JFIF 1.1, no thumbnail.
    0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
    ...comment(padding),
    // SOF0: 8 bits, height, width, three components.
    0xff, 0xc0, 0x00, 0x11, 0x08, height >> 8, height & 0xff, width >> 8, width & 0xff, 0x03,
    0x01, 0x22, 0x00, 0x02, 0x11, 0x01, 0x03, 0x11, 0x01,
    // SOS, and a few bytes of scan.
    0xff, 0xda, 0x00, 0x0c, 0x03, 0x01, 0x00, 0x02, 0x11, 0x03, 0x11, 0x00, 0x3f, 0x00, 0x12, 0x34,
  ];
  return toBase64(bytes);
}

/** COM segments holding `size` bytes in all (a segment holds at most 65,533). */
function comment(size: number): number[] {
  const bytes: number[] = [];
  for (let left = size; left > 0; left -= 65_533) {
    const length = Math.min(left, 65_533) + 2;
    bytes.push(0xff, 0xfe, length >> 8, length & 0xff, ...new Array<number>(length - 2).fill(0x20));
  }
  return bytes;
}

export function toBase64(bytes: number[]): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary);
}

/** A portrait photo as an iPhone takes it, 3:4. */
export const person = jpeg(1152, 1536);
/** Pieces' photos, as the app sends them: 768 pixels on the long side. Each a different shape, so each differs. */
export const tee = jpeg(768, 768);
export const jeans = jpeg(576, 768);
export const sneakers = jpeg(768, 576);
/** Says JPEG in its first bytes, with no frame header after them: its size can't be read. */
export const sizeless = "/9j/4AAQSkZJRgABAQAAAQABAAD" + "A".repeat(200);

export const attempt = "0E6A41C2-6D8B-4A55-9C1E-2B7D3F4A5B6C";

/** A try-on as the app asks for it. */
export const asked = {
  person,
  pieces: [
    { image: tee, role: "top" },
    { image: jeans, role: "bottom" },
    { image: sneakers, role: "shoes" },
  ],
  attempt,
  check: true,
};
