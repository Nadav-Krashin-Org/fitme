// Types for the proxy's test of usage.mjs (server/claude-proxy/test/usage.test.ts).
export const PRICES: Record<string, { input: number; output: number; cache_read: number; cache_write: number }>;
export const IMAGE_PRICE: number;
export const TRYON_IMAGE_PRICE: number;
export const TRYON_INPUT_PRICE: number;
export const TRYON_THOUGHT_PRICE: number;
export function report(snapshot: unknown, environment: string): string;
export function readSnapshot(environment: string, run?: (args: string[]) => string): unknown;
