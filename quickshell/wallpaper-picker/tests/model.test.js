const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const sourcePath = path.join(__dirname, "..", "WallpaperModel.js");
const source = fs.readFileSync(sourcePath, "utf8");
const moduleShim = { exports: {} };
new Function(
  "module",
  source +
    "\nmodule.exports = { parseState: parseState, parseManifest: parseManifest, parseListing: parseListing, resolveWallpaper: resolveWallpaper, splitSnapshot: splitSnapshot, parseSnapshot: parseSnapshot, prettyName: prettyName };"
)(moduleShim);
const model = moduleShim.exports;

const manifest = JSON.stringify({
  ghibli: { light: "ghibli-light.png", dark: "ghibli-dark.png" },
  beach: { light: "beach-light.png", dark: "beach-dark.png" }
});

const listing = [
  "light/beach-light.png",
  "dark/beach-dark.png",
  "light/ghibli-light.png",
  "dark/ghibli-dark.png"
].join("\n");

test("dark mode resolves dark wallpaper paths and current pair", () => {
  const result = model.resolveWallpaper("beach dark\n", manifest, listing, "/wallpapers");
  assert.equal(result.ok, true);
  assert.equal(result.mode, "dark");
  assert.equal(result.currentPair, "beach");
  assert.deepEqual(
    result.entries.map((entry) => entry.slug),
    ["beach", "ghibli"]
  );
  assert.equal(result.entries[0].path, "/wallpapers/dark/beach-dark.png");
  assert.equal(result.entries[0].isCurrent, true);
  assert.equal(result.entries[1].isCurrent, false);
  assert.equal(result.entries[0].name, "Beach");
});

test("light mode resolves light wallpaper paths", () => {
  const result = model.resolveWallpaper("ghibli light", manifest, listing, "/wallpapers/");
  assert.equal(result.ok, true);
  assert.equal(result.mode, "light");
  assert.equal(result.entries[0].path, "/wallpapers/light/beach-light.png");
  assert.equal(result.entries[1].path, "/wallpapers/light/ghibli-light.png");
  assert.equal(result.entries[1].isCurrent, true);
});

test("missing directory produces an empty picker", () => {
  const result = model.resolveWallpaper("beach dark", manifest, "", "/wallpapers");
  assert.equal(result.ok, true);
  assert.deepEqual(result.entries, []);
});

test("images missing from listing are omitted", () => {
  const result = model.resolveWallpaper("beach dark", manifest, "dark/beach-dark.png", "/wallpapers");
  assert.equal(result.ok, true);
  assert.equal(result.entries.length, 1);
  assert.equal(result.entries[0].slug, "beach");
});

test("malformed or missing manifest returns an empty picker", () => {
  const invalidJson = model.resolveWallpaper("beach dark", "{not json", listing, "/wallpapers");
  assert.equal(invalidJson.ok, false);
  assert.deepEqual(invalidJson.entries, []);
  const missing = model.resolveWallpaper("beach dark", "", listing, "/wallpapers");
  assert.equal(missing.ok, false);
  assert.deepEqual(missing.entries, []);
  const malformed = model.resolveWallpaper(
    "beach dark",
    JSON.stringify({ beach: { light: "beach-light.png" } }),
    listing,
    "/wallpapers"
  );
  assert.equal(malformed.ok, false);
  assert.deepEqual(malformed.entries, []);
});

test("malformed or missing state returns an empty picker", () => {
  for (const state of ["", "beach", "beach blue", "beach dark extra"]) {
    const result = model.resolveWallpaper(state, manifest, listing, "/wallpapers");
    assert.equal(result.ok, false);
    assert.deepEqual(result.entries, []);
  }
});

test("manifest rejects path traversal filenames", () => {
  const result = model.resolveWallpaper(
    "beach dark",
    JSON.stringify({ beach: { light: "../light.png", dark: "beach-dark.png" } }),
    listing,
    "/wallpapers"
  );
  assert.equal(result.ok, false);
  assert.deepEqual(result.entries, []);
});

test("snapshot parsing handles markers and multiline manifest", () => {
  const snapshot = [
    "STATE",
    "beach dark",
    "PAIRS",
    JSON.stringify(JSON.parse(manifest), null, 2),
    "FILES",
    listing
  ].join("\n");
  const parts = model.splitSnapshot(snapshot);
  assert.equal(parts.stateText, "beach dark");
  assert.ok(parts.manifestText.startsWith("{"));
  assert.equal(parts.listingText, listing);
  const result = model.parseSnapshot(snapshot, "/wallpapers");
  assert.equal(result.ok, true);
  assert.equal(result.entries.length, 2);
  assert.equal(result.entries[0].path, "/wallpapers/dark/beach-dark.png");
});

test("pretty names convert separators to title words", () => {
  assert.equal(model.prettyName("beach-sunset_01"), "Beach Sunset 01");
  assert.equal(model.prettyName(""), "");
});
