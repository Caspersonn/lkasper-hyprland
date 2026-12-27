const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const sourcePath = path.join(__dirname, "..", "WorkspaceState.js");
const source = fs.readFileSync(sourcePath, "utf8");
const moduleShim = { exports: {} };
new Function(
  "module",
  source +
    "\nmodule.exports = { heuristicAssignments: heuristicAssignments, parseAssignments: parseAssignments, resolveAssignments: resolveAssignments, toggleWorkspace: toggleWorkspace, serializeAssignments: serializeAssignments, shouldPersistWorkspace: shouldPersistWorkspace, workspaceMoves: workspaceMoves, buildMoveScript: buildMoveScript };"
)(moduleShim);
const model = moduleShim.exports;

const monitors = [
  { name: "HDMI-A-1", description: "LG HDR 4K", id: 5, disabled: false },
  { name: "DP-1", description: "LG ULTRAGEAR", id: 7, disabled: false },
  { name: "eDP-1", description: "Laptop", id: 1, disabled: false },
  { name: "DP-2", description: "Disabled", id: 2, disabled: true }
];

test("heuristic assigns main and secondary by rank and id", () => {
  assert.deepEqual(model.heuristicAssignments(monitors), {
    "1": "DP-1",
    "2": "DP-1",
    "3": "DP-1",
    "4": "DP-1",
    "5": "DP-1",
    "6": "DP-1",
    "7": "HDMI-A-1",
    "8": "HDMI-A-1",
    "9": "HDMI-A-1",
    "10": "HDMI-A-1"
  });
});

test("heuristic skips the travel monitor when a non-travel monitor exists", () => {
  const travel = { name: "DP-3", description: "Invalid Vendor Codename - RTK 0x2555 0x20231128", id: 0, disabled: false };
  const result = model.heuristicAssignments([travel, { name: "eDP-1", description: "Laptop", id: 2, disabled: false }]);
  assert.equal(result["1"], "eDP-1");
  assert.equal(result["7"], "DP-3");
});

test("heuristic uses the travel monitor when it is the only monitor", () => {
  const travel = { name: "DP-3", description: "Invalid Vendor Codename - RTK 0x2555 0x20231128", id: 0, disabled: false };
  const result = model.heuristicAssignments([travel]);
  assert.deepEqual(Object.keys(result), ["1", "2", "3", "4", "5", "6"]);
  assert.equal(result["1"], "DP-3");
});

test("single monitor heuristic leaves workspaces 7-10 unassigned", () => {
  const result = model.heuristicAssignments([{ name: "eDP-1", description: "Laptop", id: 1, disabled: false }]);
  assert.deepEqual(Object.keys(result), ["1", "2", "3", "4", "5", "6"]);
});

test("absent workspace file uses heuristic without marking malformed", () => {
  const result = model.resolveAssignments(monitors, false, "");
  assert.equal(result.source, "heuristic");
  assert.equal(result.malformed, false);
  assert.equal(result.assignments["1"], "DP-1");
  assert.equal(model.shouldPersistWorkspace(false, result.malformed, false), false);
});

test("valid persisted map is authoritative and retains absent monitor mappings", () => {
  const raw = JSON.stringify({ "1": "DP-1", "3": "eDP-1", "7": "HDMI-A-9" });
  const result = model.resolveAssignments(monitors, true, raw);
  assert.equal(result.source, "file");
  assert.equal(result.malformed, false);
  assert.deepEqual(result.assignments, { "1": "DP-1", "3": "eDP-1", "7": "HDMI-A-9" });
  assert.equal(result.assignments["2"], undefined);
});

test("valid empty persisted map is authoritative", () => {
  const result = model.resolveAssignments(monitors, true, "{}");
  assert.equal(result.source, "file");
  assert.equal(result.malformed, false);
  assert.deepEqual(result.assignments, {});
});

test("malformed and out-of-range entries fall back to heuristic", () => {
  for (const raw of ["not json", "[]", JSON.stringify({ "11": "DP-1" }), JSON.stringify({ "0": "DP-1" }), JSON.stringify({ "01": "DP-1" }), JSON.stringify({ "3": "" }), JSON.stringify({ "3": 4 }), ""]) {
    const result = model.resolveAssignments(monitors, true, raw);
    assert.equal(result.source, "heuristic");
    assert.equal(result.malformed, true);
    assert.equal(result.assignments["1"], "DP-1");
    assert.equal(model.shouldPersistWorkspace(true, result.malformed, false), true);
  }
});

test("toggle assigns, moves ownership, and removes assignments", () => {
  const assigned = model.toggleWorkspace({}, 3, "DP-1");
  assert.deepEqual(assigned, { "3": "DP-1" });
  const moved = model.toggleWorkspace(assigned, 3, "eDP-1");
  assert.deepEqual(moved, { "3": "eDP-1" });
  const removed = model.toggleWorkspace(moved, 3, "eDP-1");
  assert.deepEqual(removed, {});
});

test("serialize is deterministic and round-trips", () => {
  const input = { "10": "HDMI-A-1", "2": "DP-1", "1": "DP-1" };
  const serialized = model.serializeAssignments(input);
  assert.equal(serialized, '{"1":"DP-1","2":"DP-1","10":"HDMI-A-1"}\n');
  const parsed = model.parseAssignments(serialized);
  assert.equal(parsed.ok, true);
  assert.deepEqual(parsed.assignments, { "1": "DP-1", "2": "DP-1", "10": "HDMI-A-1" });
});

test("moves include only changed active targets", () => {
  const oldMap = { "1": "DP-1", "3": "DP-1", "5": "DP-1", "7": "HDMI-A-1" };
  const newMap = { "1": "DP-1", "3": "eDP-1", "5": "DP-2", "7": "HDMI-A-1" };
  const moves = model.workspaceMoves(oldMap, newMap, monitors);
  assert.deepEqual(moves, [{ workspace: 3, monitor: "eDP-1" }]);
});

test("move script is empty without moves and escapes monitor names", () => {
  assert.equal(model.buildMoveScript([]), "");
  const script = model.buildMoveScript([{ workspace: 3, monitor: 'DP-"1' }]);
  assert.match(script, /\[3\] = "DP-\\"1"/);
  assert.match(script, /hl\.dsp\.workspace\.move/);
});
