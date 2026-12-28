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
    value.charAt(0) !== "." &&
    value.indexOf("/") === -1 &&
    value.indexOf("\\") === -1
  );
}

function supportedImage(name) {
  var lower = asText(name).toLowerCase();
  return (
    lower.slice(-4) === ".png" ||
    lower.slice(-4) === ".jpg" ||
    lower.slice(-5) === ".jpeg"
  );
}

function imageStem(name) {
  var text = asText(name);
  var lower = text.toLowerCase();
  if (lower.slice(-5) === ".jpeg") return text.slice(0, -5);
  if (lower.slice(-4) === ".png" || lower.slice(-4) === ".jpg") return text.slice(0, -4);
  return text;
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
    return { ok: false, error: "Theme state is missing or malformed", id: "", mode: "" };
  }
  var parts = text.split(/\s+/);
  if (parts.length !== 2 || (parts[1] !== "light" && parts[1] !== "dark")) {
    return { ok: false, error: "Theme state is missing or malformed", id: "", mode: "" };
  }
  return { ok: true, error: "", id: parts[0], mode: parts[1] };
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

function parseSyncStatus(raw) {
  var text = asText(raw).trim();
  if (text === "") {
    return { pending: false, mode: "", name: "", text: "" };
  }
  var parts = text.split(/\s+/);
  return {
    pending: true,
    mode: parts[0] || "",
    name: parts.slice(1).join(" "),
    text: text
  };
}

function resolveWallpaper(stateText, listingText, wallpaperRoot, syncStatusText) {
  var state = parseState(stateText);
  var sync = parseSyncStatus(syncStatusText);
  if (!state.ok) {
    return {
      ok: false,
      error: state.error,
      mode: "",
      currentId: "",
      entries: [],
      syncPending: sync.pending,
      sync: sync
    };
  }
  var available = parseListing(listingText);
  var root = asText(wallpaperRoot).replace(/\/+$/, "");
  var prefix = state.mode + "/";
  var files = [];
  for (var key in available) {
    if (!hasOwn(available, key)) continue;
    if (key.indexOf(prefix) !== 0) continue;
    var filename = key.slice(prefix.length);
    if (supportedImage(filename)) files.push(filename);
  }
  files.sort();
  var seen = {};
  var entries = [];
  for (var i = 0; i < files.length; i++) {
    var file = files[i];
    var id = imageStem(file);
    if (id === "" || hasOwn(seen, id)) continue;
    seen[id] = true;
    entries.push({
      id: id,
      name: prettyName(id),
      image: file,
      filename: file,
      path: root + "/" + state.mode + "/" + file,
      isCurrent: id === state.id
    });
  }
  entries.sort(function (a, b) {
    if (a.id < b.id) return -1;
    if (a.id > b.id) return 1;
    return 0;
  });
  return {
    ok: true,
    error: "",
    mode: state.mode,
    currentId: state.id,
    entries: entries,
    syncPending: sync.pending,
    sync: sync
  };
}

function splitSnapshot(raw) {
  var lines = asText(raw).replace(/\r\n/g, "\n").split("\n");
  var section = "";
  var stateLines = [];
  var listingLines = [];
  var statusLines = [];
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    if (line === "STATE") {
      section = "state";
      continue;
    }
    if (line === "FILES") {
      section = "listing";
      continue;
    }
    if (line === "STATUS") {
      section = "status";
      continue;
    }
    if (section === "state") stateLines.push(line);
    else if (section === "listing") listingLines.push(line);
    else if (section === "status") statusLines.push(line);
  }
  return {
    stateText: stateLines.join("\n").trim(),
    listingText: listingLines.join("\n").trim(),
    statusText: statusLines.join("\n").trim()
  };
}

function parseSnapshot(raw, wallpaperRoot) {
  var parts = splitSnapshot(raw);
  return resolveWallpaper(parts.stateText, parts.listingText, wallpaperRoot, parts.statusText);
}

function parseImportResult(raw) {
  var lines = asText(raw).replace(/\r\n/g, "\n").split("\n");
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim();
    if (line === "") continue;
    if (line.indexOf("ERROR:") === 0) {
      return {
        ok: false,
        status: "error",
        pending: false,
        target: "",
        message: line.slice(6).trim() || "Unable to add wallpaper"
      };
    }
    var parts = line.split("\t");
    if (parts[0] === "PENDING" && parts.length >= 2) {
      var pendingTarget = parts[1] || "";
      var pendingMessage = parts.slice(2).join(" ").trim() || "sync pending";
      return {
        ok: true,
        status: "pending",
        pending: true,
        target: pendingTarget,
        message: pendingTarget + " imported; " + pendingMessage
      };
    }
    if (parts[0] === "OK" && parts.length >= 2) {
      var okTarget = parts[1] || "";
      return {
        ok: true,
        status: okTarget === "none" ? "none" : "ok",
        pending: false,
        target: okTarget === "none" ? "" : okTarget,
        message: okTarget === "none" ? "" : "Added " + okTarget
      };
    }
    if (parts[0] === "RETRIED" && parts.length >= 2) {
      var retriedTarget = parts[1] || "";
      return {
        ok: true,
        status: "retried",
        pending: false,
        target: retriedTarget,
        message: "Synced " + retriedTarget
      };
    }
  }
  return { ok: false, status: "error", pending: false, target: "", message: "Unable to add wallpaper" };
}
