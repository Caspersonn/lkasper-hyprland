function asText(value) {
  return value === null || value === undefined ? "" : String(value);
}

function hasOwn(object, key) {
  return Object.prototype.hasOwnProperty.call(object, key);
}

function isPlainObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function validFilename(value) {
  return (
    typeof value === "string" &&
    value !== "" &&
    value !== "." &&
    value !== ".." &&
    value.indexOf("/") === -1 &&
    value.indexOf("\\") === -1
  );
}

function prettyName(slug) {
  var text = asText(slug).replace(/[-_]/g, " ").trim();
  if (text === "") return "";
  return text.replace(/(^|\s)\S/g, function (ch) {
    return ch.toUpperCase();
  });
}

function parseState(raw) {
  var text = asText(raw).trim();
  if (text === "") {
    return { ok: false, error: "Theme state is missing or malformed", pair: "", mode: "" };
  }
  var parts = text.split(/\s+/);
  if (parts.length !== 2 || (parts[1] !== "light" && parts[1] !== "dark")) {
    return { ok: false, error: "Theme state is missing or malformed", pair: "", mode: "" };
  }
  return { ok: true, error: "", pair: parts[0], mode: parts[1] };
}

function parseManifest(raw) {
  var text = asText(raw).trim();
  if (text === "") {
    return { ok: false, error: "Wallpaper manifest is missing or malformed", pairs: [] };
  }
  var parsed;
  try {
    parsed = JSON.parse(text);
  } catch (error) {
    return { ok: false, error: "Wallpaper manifest is malformed", pairs: [] };
  }
  if (!isPlainObject(parsed)) {
    return { ok: false, error: "Wallpaper manifest is malformed", pairs: [] };
  }
  var names = Object.keys(parsed);
  var pairs = [];
  for (var i = 0; i < names.length; i++) {
    var slug = names[i];
    var entry = parsed[slug];
    if (
      slug === "" ||
      !isPlainObject(entry) ||
      !validFilename(entry.light) ||
      !validFilename(entry.dark)
    ) {
      return { ok: false, error: "Wallpaper manifest is malformed", pairs: [] };
    }
    pairs.push({ slug: slug, light: entry.light, dark: entry.dark });
  }
  pairs.sort(function (a, b) {
    if (a.slug < b.slug) return -1;
    if (a.slug > b.slug) return 1;
    return 0;
  });
  return { ok: true, error: "", pairs: pairs };
}

function parseListing(raw) {
  var lines = asText(raw).replace(/\r\n/g, "\n").split("\n");
  var result = {};
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim();
    if (line === "") continue;
    var slash = line.indexOf("/");
    if (slash <= 0 || slash !== line.lastIndexOf("/")) continue;
    var mode = line.slice(0, slash);
    var name = line.slice(slash + 1);
    if ((mode !== "light" && mode !== "dark") || !validFilename(name)) continue;
    result[line] = true;
  }
  return result;
}

function resolveWallpaper(stateText, manifestText, listingText, wallpaperRoot) {
  var state = parseState(stateText);
  if (!state.ok) {
    return { ok: false, error: state.error, mode: "", currentPair: "", entries: [] };
  }
  var manifest = parseManifest(manifestText);
  if (!manifest.ok) {
    return { ok: false, error: manifest.error, mode: state.mode, currentPair: state.pair, entries: [] };
  }
  var available = parseListing(listingText);
  var root = asText(wallpaperRoot).replace(/\/+$/, "");
  var entries = [];
  for (var i = 0; i < manifest.pairs.length; i++) {
    var pair = manifest.pairs[i];
    var image = state.mode === "light" ? pair.light : pair.dark;
    var key = state.mode + "/" + image;
    if (!hasOwn(available, key)) continue;
    entries.push({
      slug: pair.slug,
      name: prettyName(pair.slug),
      image: image,
      path: root + "/" + key,
      isCurrent: pair.slug === state.pair
    });
  }
  return {
    ok: true,
    error: "",
    mode: state.mode,
    currentPair: state.pair,
    entries: entries
  };
}

function splitSnapshot(raw) {
  var lines = asText(raw).replace(/\r\n/g, "\n").split("\n");
  var section = "";
  var stateLines = [];
  var manifestLines = [];
  var listingLines = [];
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    if (line === "STATE") {
      section = "state";
      continue;
    }
    if (line === "PAIRS") {
      section = "manifest";
      continue;
    }
    if (line === "FILES") {
      section = "listing";
      continue;
    }
    if (section === "state") stateLines.push(line);
    else if (section === "manifest") manifestLines.push(line);
    else if (section === "listing") listingLines.push(line);
  }
  return {
    stateText: stateLines.join("\n").trim(),
    manifestText: manifestLines.join("\n").trim(),
    listingText: listingLines.join("\n").trim()
  };
}

function parseSnapshot(raw, wallpaperRoot) {
  var parts = splitSnapshot(raw);
  return resolveWallpaper(parts.stateText, parts.manifestText, parts.listingText, wallpaperRoot);
}
