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
    "\nmodule.exports = { parseState, parseListing, parseSyncStatus, resolveWallpaper, splitSnapshot, parseSnapshot, parseImportResult, prettyName, supportedImage, imageStem };"
)(moduleShim);
const model = moduleShim.exports;

test("states require an id and mode", () => {
  assert.deepEqual(model.parseState("beach dark\n"), {
    ok: true,
    error: "",
    id: "beach",
    mode: "dark"
  });
  assert.deepEqual(model.parseState("Studio Ghibli Style dark\n"), {
    ok: true,
    error: "",
    id: "Studio Ghibli Style",
    mode: "dark"
  });
  assert.deepEqual(model.parseState("My Custom Wallpaper light"), {
    ok: true,
    error: "",
    id: "My Custom Wallpaper",
    mode: "light"
  });
  assert.equal(model.parseState("beach").ok, false);
  assert.equal(model.parseState("beach dark extra").ok, false);
  assert.equal(model.parseState("beach blue").ok, false);
  assert.equal(model.parseState("").ok, false);
});

test("listings accept only mode-prefixed files", () => {
  const listing = model.parseListing("dark/beach.png\nlight/ghibli.jpg\nother/x.png\nbad");
  assert.equal(listing["dark/beach.png"], true);
  assert.equal(listing["light/ghibli.jpg"], true);
  assert.equal(listing["other/x.png"], undefined);
  assert.equal(listing["bad"], undefined);
});

test("dark mode resolves independent images", () => {
  const result = model.resolveWallpaper(
    "ghibli dark",
    "dark/beach.png\ndark/ghibli.png\nlight/beach.png",
    "/runtime/wallpapers/",
    ""
  );
  assert.equal(result.ok, true);
  assert.equal(result.mode, "dark");
  assert.equal(result.currentId, "ghibli");
  assert.deepEqual(result.entries, [
    {
      id: "beach",
      name: "Beach",
      image: "beach.png",
      filename: "beach.png",
      path: "/runtime/wallpapers/dark/beach.png",
      isCurrent: false
    },
    {
      id: "ghibli",
      name: "Ghibli",
      image: "ghibli.png",
      filename: "ghibli.png",
      path: "/runtime/wallpapers/dark/ghibli.png",
      isCurrent: true
    }
  ]);
});

test("light mode shows only light directory images", () => {
  const result = model.resolveWallpaper(
    "sole light",
    "dark/only-dark.png\nlight/sole.jpeg\nlight/extra.jpg",
    "/root",
    ""
  );
  assert.equal(result.ok, true);
  assert.equal(result.mode, "light");
  assert.deepEqual(
    result.entries.map((entry) => entry.id),
    ["extra", "sole"]
  );
  assert.equal(result.entries[1].path, "/root/light/sole.jpeg");
  assert.equal(result.entries[1].isCurrent, true);
});

test("empty or missing mode directory resolves no entries", () => {
  const missing = model.resolveWallpaper("beach dark", "", "/root", "");
  assert.equal(missing.ok, true);
  assert.deepEqual(missing.entries, []);
  const emptyLight = model.resolveWallpaper("beach dark", "light/beach.png", "/root", "");
  assert.deepEqual(emptyLight.entries, []);
});

test("malformed state returns an error", () => {
  const result = model.resolveWallpaper("bad", "dark/beach.png", "/root", "");
  assert.equal(result.ok, false);
  assert.equal(result.error, "Theme state is missing or malformed");
  assert.deepEqual(result.entries, []);
});

test("sync status is parsed for pending imports", () => {
  assert.deepEqual(model.parseSyncStatus(""), { pending: false, mode: "", name: "", text: "" });
  assert.deepEqual(model.parseSyncStatus("dark beach.png\n"), {
    pending: true,
    mode: "dark",
    name: "beach.png",
    text: "dark beach.png"
  });
  const result = model.resolveWallpaper(
    "beach dark",
    "dark/beach.png",
    "/root",
    "dark new.png"
  );
  assert.equal(result.syncPending, true);
  assert.equal(result.sync.mode, "dark");
  assert.equal(result.sync.name, "new.png");
});

test("snapshots parse state, listing, and status markers", () => {
  const snapshot = model.splitSnapshot(
    "STATE\nbeach light\nFILES\nlight/beach.jpg\nlight/new.jpeg\nSTATUS\ndark pending.png\n"
  );
  assert.equal(snapshot.stateText, "beach light");
  assert.equal(snapshot.listingText, "light/beach.jpg\nlight/new.jpeg");
  assert.equal(snapshot.statusText, "dark pending.png");
  const parsed = model.parseSnapshot(
    "STATE\nbeach light\nFILES\nlight/beach.jpg\nlight/new.jpeg\nSTATUS\n",
    "/root"
  );
  assert.equal(parsed.ok, true);
  assert.deepEqual(
    parsed.entries.map((entry) => entry.filename),
    ["beach.jpg", "new.jpeg"]
  );
});

test("import results parse success, pending, retry, none, and errors", () => {
  assert.deepEqual(model.parseImportResult("OK\tdark/new.png\n"), {
    ok: true,
    status: "ok",
    pending: false,
    target: "dark/new.png",
    message: "Added dark/new.png"
  });
  assert.deepEqual(model.parseImportResult("PENDING\tlight/a.jpeg\tpush failed\n"), {
    ok: true,
    status: "pending",
    pending: true,
    target: "light/a.jpeg",
    message: "light/a.jpeg imported; push failed"
  });
  assert.deepEqual(model.parseImportResult("RETRIED\tdark/old.png\n"), {
    ok: true,
    status: "retried",
    pending: false,
    target: "dark/old.png",
    message: "Synced dark/old.png"
  });
  assert.deepEqual(model.parseImportResult("OK\tnone\n"), {
    ok: true,
    status: "none",
    pending: false,
    target: "",
    message: ""
  });
  assert.deepEqual(model.parseImportResult("ERROR: unsupported image extension\n"), {
    ok: false,
    status: "error",
    pending: false,
    target: "",
    message: "unsupported image extension"
  });
  assert.equal(model.parseImportResult("").ok, false);
});

test("invalid and duplicate filenames are handled safely", () => {
  const result = model.resolveWallpaper(
    "beach dark",
    "dark/../evil.png\ndark/beach.png\ndark/beach.jpg\ndark/.hidden.png",
    "/root",
    ""
  );
  assert.equal(result.ok, true);
  assert.deepEqual(
    result.entries.map((entry) => entry.id),
    ["beach"]
  );
});

test("extension and name helpers recognize supported images", () => {
  assert.equal(model.supportedImage("a.png"), true);
  assert.equal(model.supportedImage("a.JPG"), true);
  assert.equal(model.supportedImage("a.jpeg"), true);
  assert.equal(model.supportedImage("a.gif"), false);
  assert.equal(model.imageStem("a.jpeg"), "a");
  assert.equal(model.imageStem("my.wall.png"), "my.wall");
  assert.equal(model.prettyName("my_wall-test"), "My Wall Test");
});
