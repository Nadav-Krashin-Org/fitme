// Vite's `?raw` import: a file's text, for the test that reads wrangler.toml's settings.
declare module "*?raw" {
  const text: string;
  export default text;
}
