var TRAVEL_MONITOR_DESC = "Invalid Vendor Codename - RTK 0x2555 0x20231128";
var MAIN_WORKSPACES = 6;
var LAST_WORKSPACE = 10;

function asText(value) {
  return value === null || value === undefined ? "" : String(value);
}

function isPlainObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function validWorkspaceKey(key) {
  return key === "1" || key === "2" || key === "3" || key === "4" || key === "5" || key === "6" || key === "7" || key === "8" || key === "9" || key === "10";
}

function copyAssignments(assignments) {
  var result = {};
  if (!isPlainObject(assignments)) return result;
  for (var workspace = 1; workspace <= LAST_WORKSPACE; workspace++) {
    var key = String(workspace);
    if (typeof assignments[key] === "string" && assignments[key] !== "") result[key] = assignments[key];
  }
  return result;
}

function monitorRank(monitor) {
  var name = asText(monitor && monitor.name);
  if (name.indexOf("eDP") === 0) return 3;
  if (name.indexOf("DP") === 0) return 1;
  if (name.indexOf("HDMI") === 0) return 2;
  return 4;
}

function monitorId(monitor) {
  var id = Number(monitor && monitor.id);
  return isFinite(id) ? id : 0;
}

function sortedActiveMonitors(monitors) {
  var list = [];
  if (!Array.isArray(monitors)) return list;
  for (var i = 0; i < monitors.length; i++) {
    var monitor = monitors[i];
    if (!monitor || monitor.disabled === true) continue;
    list.push(monitor);
  }
  list.sort(function (a, b) {
    var rankDiff = monitorRank(a) - monitorRank(b);
    if (rankDiff !== 0) return rankDiff;
    var idDiff = monitorId(a) - monitorId(b);
    if (idDiff !== 0) return idDiff;
    var aName = asText(a.name);
    var bName = asText(b.name);
    if (aName < bName) return -1;
    if (aName > bName) return 1;
    return 0;
  });
  return list;
}

function isTravelMonitor(monitor) {
  return asText(monitor && monitor.description) === TRAVEL_MONITOR_DESC;
}

function selectMonitor(monitors, skipName, allowTravel) {
  for (var i = 0; i < monitors.length; i++) {
    var monitor = monitors[i];
    if (monitor.name === skipName) continue;
    if (allowTravel || !isTravelMonitor(monitor)) return monitor;
  }
  return null;
}

function heuristicAssignments(monitors) {
  var list = sortedActiveMonitors(monitors);
  var main = selectMonitor(list, "", false) || selectMonitor(list, "", true);
  if (!main) return {};
  var secondary = selectMonitor(list, main.name, false) || selectMonitor(list, main.name, true);
  var result = {};
  for (var workspace = 1; workspace <= LAST_WORKSPACE; workspace++) {
    if (secondary === null && workspace > MAIN_WORKSPACES) continue;
    var target = secondary !== null && workspace > MAIN_WORKSPACES ? secondary : main;
    result[String(workspace)] = target.name;
  }
  return result;
}

function parseAssignments(raw) {
  var text = asText(raw).trim();
  if (text === "") return { ok: false, error: "Workspace state is missing or malformed", assignments: {} };
  var parsed;
  try {
    parsed = JSON.parse(text);
  } catch (error) {
    return { ok: false, error: "Workspace state is malformed", assignments: {} };
  }
  if (!isPlainObject(parsed)) return { ok: false, error: "Workspace state is malformed", assignments: {} };
  var result = {};
  var keys = Object.keys(parsed);
  for (var i = 0; i < keys.length; i++) {
    var key = keys[i];
    if (!validWorkspaceKey(key)) return { ok: false, error: "Workspace state contains an invalid workspace", assignments: {} };
    if (typeof parsed[key] !== "string" || parsed[key] === "") return { ok: false, error: "Workspace state contains an invalid monitor", assignments: {} };
    result[key] = parsed[key];
  }
  return { ok: true, error: "", assignments: copyAssignments(result) };
}

function resolveAssignments(monitors, fileExists, rawText) {
  if (!fileExists) {
    return { assignments: heuristicAssignments(monitors), source: "heuristic", malformed: false, error: "" };
  }
  var parsed = parseAssignments(rawText);
  if (!parsed.ok) {
    return { assignments: heuristicAssignments(monitors), source: "heuristic", malformed: true, error: parsed.error };
  }
  return { assignments: parsed.assignments, source: "file", malformed: false, error: "" };
}

function toggleWorkspace(assignments, workspace, monitorName) {
  var next = copyAssignments(assignments);
  var key = String(workspace);
  if (!validWorkspaceKey(key) || typeof monitorName !== "string" || monitorName === "") return next;
  if (next[key] === monitorName) delete next[key];
  else next[key] = monitorName;
  return copyAssignments(next);
}

function serializeAssignments(assignments) {
  return JSON.stringify(copyAssignments(assignments)) + "\n";
}

function shouldPersistWorkspace(fileExists, malformed, dirty) {
  return dirty === true || malformed === true;
}

function workspaceMoves(oldAssignments, newAssignments, monitors) {
  var active = {};
  if (Array.isArray(monitors)) {
    for (var i = 0; i < monitors.length; i++) {
      var monitor = monitors[i];
      if (!monitor || monitor.disabled === true) continue;
      if (typeof monitor.name === "string" && monitor.name !== "") active[monitor.name] = true;
    }
  }
  var previous = copyAssignments(oldAssignments);
  var next = copyAssignments(newAssignments);
  var moves = [];
  for (var workspace = 1; workspace <= LAST_WORKSPACE; workspace++) {
    var key = String(workspace);
    if (previous[key] === next[key]) continue;
    var target = next[key];
    if (!target || active[target] !== true) continue;
    moves.push({ workspace: workspace, monitor: target });
  }
  return moves;
}

function luaString(value) {
  return '"' + asText(value).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
}

function buildMoveScript(moves) {
  if (!Array.isArray(moves) || moves.length === 0) return "";
  var lines = ["local targets = {"];
  for (var i = 0; i < moves.length; i++) {
    lines.push("  [" + moves[i].workspace + "] = " + luaString(moves[i].monitor) + ",");
  }
  lines.push("}");
  lines.push("for _, workspace in ipairs(hl.get_workspaces()) do");
  lines.push("  local target = targets[workspace.id]");
  lines.push("  if target ~= nil and workspace.monitor ~= nil and workspace.monitor.name ~= target then");
  lines.push("    hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(workspace.id), monitor = target }))");
  lines.push("  end");
  lines.push("end");
  return lines.join("\n");
}
